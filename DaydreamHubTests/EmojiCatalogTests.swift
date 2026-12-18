import XCTest
@testable import DaydreamHub

final class EmojiCatalogTests: XCTestCase {
    func testUnicodeEmojiCatalogIncludesVariantsAndCategories() throws {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: "emoji-catalog", withExtension: "tsv"))
        let entries = EmojiCatalog.parse(try String(contentsOf: url, encoding: .utf8))
        XCTAssertGreaterThan(entries.count, 3_900)
        XCTAssertTrue(entries.contains { $0.emoji == "😀" && $0.category == "Smileys & Emotion" })
        XCTAssertTrue(entries.contains { $0.name.contains("flag:") && $0.category == "Flags" })
        XCTAssertTrue(entries.contains { $0.name.contains("medium skin tone") && $0.category == "People & Body" })
    }

    func testParserSkipsInvalidRowsAndHeaders() {
        let result = EmojiCatalog.parse("# Unicode catalog\n😀\tgrinning face\tSmileys & Emotion\nnot a row\n")
        XCTAssertEqual(result, [EmojiCatalog.Entry(emoji: "😀", name: "grinning face", category: "Smileys & Emotion")])
    }
}
