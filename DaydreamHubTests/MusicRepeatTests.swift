import XCTest
import AVFoundation
@testable import DaydreamHub

@MainActor
final class MusicRepeatTests: XCTestCase {
    /// Writes a short silent AAC file so the real AVPlayer pipeline can be exercised.
    private func makeAudio(seconds: Double) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("repeat-\(UUID().uuidString).m4a")
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                                                               AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1])
        let frames = AVAudioFrameCount(44_100 * seconds)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        try file.write(from: buffer)
        return url
    }

    func testSingleSongRepeatsWithRepeatAllAndRepeatOne() async throws {
        let library = MusicLibrary.shared
        for t in library.tracks { library.delete(t) }
        let source = try makeAudio(seconds: 1.0)
        try await library.importDownloadedAudio(from: source, title: "Loop test")
        let track = try XCTUnwrap(library.tracks.first { $0.title == "Loop test" })
        defer { library.delete(track) }
        for mode in [RepeatMode.all, .one] {
            library.repeatMode = mode
            library.play(track)
            // Wait past the end of the 1 s song; with repeat it should be playing again.
            try await Task.sleep(for: .seconds(2.2))
            XCTAssertEqual(library.currentTrackID, track.id, "\(mode)")
            XCTAssertTrue(library.isPlaying, "should still be playing after the song ended (\(mode))")
            library.pause()
        }
        library.repeatMode = .off
    }

    func testTimeKeepsAdvancingAfterSeeking() async throws {
        let library = MusicLibrary.shared
        for t in library.tracks { library.delete(t) }
        let source = try makeAudio(seconds: 10)
        try await library.importDownloadedAudio(from: source, title: "Seek test")
        let track = try XCTUnwrap(library.tracks.first { $0.title == "Seek test" })
        defer { library.delete(track) }
        library.repeatMode = .off
        library.play(track)
        try await Task.sleep(for: .seconds(0.6))
        library.seek(to: 6)
        try await Task.sleep(for: .seconds(0.4))
        let afterSeek = library.currentTime
        try await Task.sleep(for: .seconds(1.6))
        XCTAssertGreaterThan(afterSeek, 5.5, "time should jump to the seek point")
        XCTAssertGreaterThan(library.currentTime, afterSeek + 1.0, "time should keep counting after a seek")
        library.pause()
    }
}
