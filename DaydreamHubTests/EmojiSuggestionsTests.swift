import XCTest
@testable import DaydreamHub

final class EmojiSuggestionsTests: XCTestCase {
    private func e(_ emoji: String, _ name: String) -> EmojiCatalog.Entry {
        EmojiCatalog.Entry(emoji: emoji, name: name, category: "Test")
    }

    private var bases: [EmojiCatalog.Entry] {
        [e("😔", "pensive face"), e("🎉", "party popper"), e("🥳", "partying face"),
         e("💃", "woman dancing"), e("🕺", "man dancing"), e("🎂", "birthday cake")]
    }

    private func emoji(_ text: String, limit: Int = 2, _ list: [EmojiCatalog.Entry]? = nil) -> [String] {
        EmojiSuggestions.suggestions(for: text, in: list ?? bases, limit: limit).map { $0.emoji }
    }

    func testPensivePartyDance() {
        XCTAssertEqual(emoji("feeling pensive"), ["😔"])
        XCTAssertEqual(emoji("let's party"), ["🎉", "🥳"])
        XCTAssertEqual(emoji("dance"), ["💃", "🕺"])
        XCTAssertEqual(emoji("dancing"), ["💃", "🕺"])
    }

    func testTrailingPunctuationOrSpaceMeansWordIsFinished() {
        XCTAssertEqual(emoji("party"), ["🎉", "🥳"])
        XCTAssertTrue(emoji("party ").isEmpty)
        XCTAssertTrue(emoji("party!").isEmpty)
        XCTAssertTrue(emoji("party.").isEmpty)
    }

    func testShortOrEmptyInputGivesNothing() {
        XCTAssertTrue(emoji("").isEmpty)
        XCTAssertTrue(emoji("pa").isEmpty)
        XCTAssertTrue(emoji("   ").isEmpty)
    }

    func testLimitDedupeAndOSFiltering() {
        XCTAssertEqual(emoji("party", limit: 1), ["🎉"])
        XCTAssertTrue(emoji("party", limit: 0).isEmpty)
        // 🥳 absent (unsupported on this OS) -> not suggested.
        XCTAssertEqual(emoji("party", bases.filter { $0.emoji != "🥳" }), ["🎉"])
        XCTAssertEqual(Set(emoji("party", limit: 10)).count, emoji("party", limit: 10).count)
    }

    func testTwoWordContextAndPrefix() {
        XCTAssertEqual(emoji("happy birthday"), ["🎂", "🥳"])
        XCTAssertEqual(emoji("pensi"), ["😔"])
    }

    func testRealCatalogIsDeterministicAndCapped() {
        let a = EmojiSuggestions.forText("dance")
        XCTAssertEqual(a, EmojiSuggestions.forText("dance"))
        XCTAssertLessThanOrEqual(a.count, 2)
        XCTAssertTrue(EmojiSuggestions.forText("dance!").isEmpty)
    }
}
