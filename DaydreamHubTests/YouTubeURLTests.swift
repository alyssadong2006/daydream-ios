import XCTest
@testable import DaydreamHub

@MainActor
final class YouTubeURLTests: XCTestCase {
    func testRecognizesVideoLinks() throws {
        XCTAssertEqual(try YouTubeAudioImporter.validatedVideoURL(" https://youtu.be/abc123 ").host, "youtu.be")
        XCTAssertEqual(try YouTubeAudioImporter.validatedVideoURL("https://music.youtube.com/watch?v=abc123").host, "music.youtube.com")
        XCTAssertEqual(try YouTubeAudioImporter.validatedVideoURL("https://www.youtube.com/shorts/abc123").host, "www.youtube.com")
    }

    func testRejectsNonYouTubeOrInsecureLinks() {
        for link in ["https://example.com/watch?v=x", "https://youtube.com.evil.test/watch?v=x",
                     "http://youtube.com/watch?v=x", "https://someone@youtube.com/watch?v=x", "not a URL"] {
            XCTAssertThrowsError(try YouTubeAudioImporter.validatedVideoURL(link), link)
        }
    }
}
