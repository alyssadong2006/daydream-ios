import XCTest
import AVFoundation
@testable import DaydreamHub

final class AudioTrimmerTests: XCTestCase {
    /// Writes `sound` seconds of a tone followed by `silence` seconds of digital silence.
    private func makeAudio(sound: Double, silence: Double) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("trim-\(UUID().uuidString).m4a")
        let rate = 44_100.0
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                                                               AVSampleRateKey: rate, AVNumberOfChannelsKey: 1])
        let frames = AVAudioFrameCount(rate * (sound + silence))
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        let data = buffer.floatChannelData![0]
        for i in 0..<Int(rate * sound) { data[i] = 0.4 * sin(Float(i) * 2 * .pi * 440 / Float(rate)) }
        try file.write(from: buffer)
        return url
    }

    func testTrimPointRules() {
        XCTAssertNil(AudioTrimmer.trimPoint(duration: 200, lastAudible: 199))     // under 2 s of silence
        XCTAssertNil(AudioTrimmer.trimPoint(duration: 200, lastAudible: nil))     // all silent: leave alone
        XCTAssertEqual(AudioTrimmer.trimPoint(duration: 300, lastAudible: 180), 180.5)
    }

    func testCutsLongSilentEndingAndKeepsTheSound() async throws {
        let url = try makeAudio(sound: 3, silence: 12)
        defer { try? FileManager.default.removeItem(at: url) }
        let last = try await AudioTrimmer.lastAudibleTime(of: url)
        XCTAssertEqual(try XCTUnwrap(last), 3, accuracy: 0.2)
        let result = try await AudioTrimmer.trimSilentEnding(url)
        let trimmed = try XCTUnwrap(result)
        defer { try? FileManager.default.removeItem(at: trimmed.url) }
        XCTAssertEqual(trimmed.duration, 3.5, accuracy: 0.4)
        let lastAfter = try await AudioTrimmer.lastAudibleTime(of: trimmed.url)
        XCTAssertEqual(try XCTUnwrap(lastAfter), 3, accuracy: 0.3)
    }

    func testLeavesSongsWithoutLongSilenceAlone() async throws {
        let url = try makeAudio(sound: 4, silence: 0.5)
        defer { try? FileManager.default.removeItem(at: url) }
        let result = try await AudioTrimmer.trimSilentEnding(url)
        XCTAssertNil(result)
    }

    @MainActor
    func testQueueRejectsBadAndDuplicateLinks() {
        let queue = YouTubeImportQueue()
        XCTAssertEqual(queue.add("https://example.com/watch?v=abc"), .invalid)
        XCTAssertEqual(queue.add("not a link"), .invalid)
        // Without an attached library nothing downloads, so the item stays waiting.
        XCTAssertEqual(queue.add("https://youtu.be/dQw4w9WgXcQ"), .added)
        XCTAssertEqual(queue.add(" https://youtu.be/dQw4w9WgXcQ "), .duplicate)
        XCTAssertEqual(queue.pendingCount, 1)
        queue.cancel(queue.items[0].id)
        XCTAssertEqual(queue.pendingCount, 0)
        queue.clearFinished()
        XCTAssertTrue(queue.items.isEmpty)
    }
}
