import Foundation
import YouTubeKit

/// Uses only on-device stream extraction. No third-party extraction server is contacted.
/// `YouTubeImportQueue` runs these downloads one after another in the background.
enum YouTubeAudioImporter {
    enum ImportError: LocalizedError {
        case invalidURL
        case noAudio
        case invalidDownload

        var errorDescription: String? {
            switch self {
            case .invalidURL: "Enter a YouTube video link (youtube.com or youtu.be)."
            case .noAudio: "No locally playable M4A audio stream was available for this video."
            case .invalidDownload: "The audio download was empty or could not be read."
            }
        }
    }

    enum Phase { case found(String), progress(Double) }

    static func validatedVideoURL(_ link: String) throws -> URL {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              (host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com")),
              url.user == nil, url.password == nil else { throw ImportError.invalidURL }
        return url
    }

    /// Downloads the best playable M4A audio and removes any long silent ending.
    /// Returns a temporary file the caller must delete, plus the video title.
    static func download(_ link: String, phase: @escaping @Sendable (Phase) -> Void) async throws -> (file: URL, title: String) {
        let url = try validatedVideoURL(link)
        // Never enable the library's optional remote-server fallback.
        let video = YouTube(url: url, methods: [.local])
        let streams = try await video.streams
        guard let stream = streams.filterAudioOnly()
            .filter({ $0.fileExtension == .m4a && $0.isNativelyPlayable })
            .highestAudioBitrateStream() else { throw ImportError.noAudio }
        try Task.checkCancellation()
        let metadata = try? await video.metadata
        let suggested = metadata?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = suggested.isEmpty ? "YouTube audio" : suggested
        phase(.found(title))
        try await stream.waitUntilAvailable()
        try Task.checkCancellation()

        let reporter = ProgressReporter(phase)
        let (temporaryURL, response) = try await URLSession.shared.download(from: stream.url, delegate: reporter)
        reporter.stop()
        defer { try? FileManager.default.removeItem(at: temporaryURL) }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let size = try? temporaryURL.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size <= 500_000_000 else { throw ImportError.invalidDownload }
        try Task.checkCancellation()
        // URLSession's temporary download name has no audio extension. Preserve the real
        // container type so AVFoundation can identify it before MusicLibrary copies it.
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("daydream-audio-\(UUID().uuidString).m4a")
        try FileManager.default.moveItem(at: temporaryURL, to: audioURL)
        // YouTube audio can report minutes more than its real sound; cut the silent tail.
        if let trimmed = try? await AudioTrimmer.trimSilentEnding(audioURL) {
            try? FileManager.default.removeItem(at: audioURL)
            return (trimmed.url, title)
        }
        return (audioURL, title)
    }
}

/// Reports download progress from the URLSession task.
private final class ProgressReporter: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let phase: @Sendable (YouTubeAudioImporter.Phase) -> Void
    private var observation: NSKeyValueObservation?

    init(_ phase: @escaping @Sendable (YouTubeAudioImporter.Phase) -> Void) { self.phase = phase }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        observation = task.progress.observe(\.fractionCompleted, options: [.new]) { [phase] progress, _ in
            phase(.progress(progress.fractionCompleted))
        }
    }

    func stop() { observation?.invalidate(); observation = nil }
}
