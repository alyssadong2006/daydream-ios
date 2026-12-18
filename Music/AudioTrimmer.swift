import AVFoundation

/// Finds and removes long silent endings. YouTube audio files can report a longer duration
/// than their actual sound, so players keep "playing" silence after the song ends.
enum AudioTrimmer {
    /// Anything quieter than this (about -54 dBFS) counts as silence.
    static let threshold: Float = 0.002
    /// Only trim when at least this much silence trails the last sound.
    static let minimumSilence: Double = 2.0
    /// Keep a short natural fade after the last audible sound.
    static let keepTail: Double = 0.5

    enum TrimError: LocalizedError {
        case unreadable, exportFailed(String)
        var errorDescription: String? {
            switch self {
            case .unreadable: return "Couldn't read this song's audio."
            case .exportFailed(let m): return "Couldn't shorten the song: \(m)"
            }
        }
    }

    /// Time (seconds) just after the last audible sample, or nil if the file is entirely silent.
    static func lastAudibleTime(of url: URL) async throws -> Double? {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw TrimError.unreadable }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMIsFloatKey: true, AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw TrimError.unreadable }
        reader.add(output)
        guard reader.startReading() else { throw TrimError.unreadable }
        var last: Double?
        while let buffer = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(buffer),
                  let format = CMSampleBufferGetFormatDescription(buffer),
                  let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee else { continue }
            let start = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
            let channels = max(1, Int(asbd.mChannelsPerFrame))
            var length = 0
            var pointer: UnsafeMutablePointer<CChar>?
            guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length,
                                              dataPointerOut: &pointer) == kCMBlockBufferNoErr, let pointer else { continue }
            let count = length / MemoryLayout<Float>.size
            pointer.withMemoryRebound(to: Float.self, capacity: count) { samples in
                var i = count - 1
                while i >= 0 {
                    if abs(samples[i]) > threshold {
                        let frame = i / channels
                        last = start + Double(frame + 1) / asbd.mSampleRate
                        break
                    }
                    i -= 1
                }
            }
        }
        guard reader.status == .completed else { throw TrimError.unreadable }
        return last
    }

    /// The end time to cut at, or nil when the ending isn't silent enough to bother.
    static func trimPoint(duration: Double, lastAudible: Double?) -> Double? {
        guard let lastAudible, duration.isFinite, duration - lastAudible >= minimumSilence else { return nil }
        return min(duration, lastAudible + keepTail)
    }

    /// Writes a shortened copy next to `url` and returns it, or nil if no trimming was needed.
    static func trimSilentEnding(_ url: URL) async throws -> (url: URL, duration: Double)? {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard let end = trimPoint(duration: duration, lastAudible: try await lastAudibleTime(of: url)) else { return nil }
        let out = url.deletingLastPathComponent().appendingPathComponent(".trim-\(UUID().uuidString).m4a")
        let range = CMTimeRange(start: .zero, end: CMTime(seconds: end, preferredTimescale: 44_100))
        // Passthrough keeps the original audio untouched; re-encode only if the container needs it.
        for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetAppleM4A] {
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
            session.timeRange = range
            do {
                try await session.export(to: out, as: .m4a)
                let newDuration = try await AVURLAsset(url: out).load(.duration).seconds
                if newDuration > 0 && newDuration < duration - 1 { return (out, newDuration) }
            } catch {
                try? FileManager.default.removeItem(at: out)
            }
            try? FileManager.default.removeItem(at: out)
        }
        throw TrimError.exportFailed("iOS couldn't write the shorter file")
    }
}
