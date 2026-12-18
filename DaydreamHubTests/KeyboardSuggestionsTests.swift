import XCTest
@testable import DaydreamHub

final class KeyboardSuggestionsTests: XCTestCase {
    func testCurrentWord() {
        XCTAssertEqual(KeyboardSuggestions.currentWord(in: "hello wor"), "wor")
        XCTAssertEqual(KeyboardSuggestions.currentWord(in: "don't"), "don't")
        XCTAssertNil(KeyboardSuggestions.currentWord(in: "hello "))
        XCTAssertNil(KeyboardSuggestions.currentWord(in: ""))
        XCTAssertNil(KeyboardSuggestions.currentWord(in: "hi 123"))
        XCTAssertEqual(KeyboardSuggestions.currentWord(in: "say 'hey"), "hey")
    }

    func testNoSuggestionsWithoutWord() {
        XCTAssertTrue(KeyboardSuggestions.candidates(for: "done ", language: "en_US").isEmpty)
        XCTAssertNil(KeyboardSuggestions.correction(for: "done ", language: "en_US"))
    }

    func testNonEnglishDisabled() {
        XCTAssertTrue(KeyboardSuggestions.candidates(for: "teh", language: "fr_FR").isEmpty)
        XCTAssertNil(KeyboardSuggestions.correction(for: "teh", language: "fr_FR"))
    }

    func testSafeguards() {
        XCTAssertNil(KeyboardSuggestions.correction(for: "NASAA", language: "en_US"))
        XCTAssertNil(KeyboardSuggestions.correction(for: "iPhonee", language: "en_US"))
        XCTAssertNil(KeyboardSuggestions.correction(for: "ab", language: "en_US"))
        XCTAssertNil(KeyboardSuggestions.correction(for: "xqzvwkjhgfdsaqwertyuiopl", language: "en_US"))
        XCTAssertNil(KeyboardSuggestions.correction(for: "café", language: "en_US"))
    }

    func testCandidateLimit() {
        XCTAssertLessThanOrEqual(KeyboardSuggestions.candidates(for: "th", language: "en_US").count,
                                 KeyboardSuggestions.maxCandidates)
    }

    func testMatchCase() {
        XCTAssertEqual(KeyboardSuggestions.matchCase("the", to: "Teh"), "The")
        XCTAssertEqual(KeyboardSuggestions.matchCase("the", to: "TEH"), "THE")
        XCTAssertEqual(KeyboardSuggestions.matchCase("the", to: "teh"), "the")
    }

    func testEditDistance() {
        XCTAssertEqual(KeyboardSuggestions.editDistance("kitten", "sitting"), 3)
        XCTAssertEqual(KeyboardSuggestions.editDistance("", "abc"), 3)
        XCTAssertEqual(KeyboardSuggestions.editDistance("same", "same"), 0)
    }

    func testSupportsAndEligibility() {
        XCTAssertTrue(KeyboardSuggestions.supports("en-CA"))
        XCTAssertFalse(KeyboardSuggestions.supports("es"))
        XCTAssertFalse(KeyboardSuggestions.isEligible(String(repeating: "a", count: 40)))
    }
}
