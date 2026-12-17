import XCTest
@testable import DaydreamHub

final class KeyboardFontTests: XCTestCase {
    func testRejectsEmptyAndUnsupportedFonts() {
        XCTAssertThrowsError(try KeyboardFontStore.validate(Data()))
        XCTAssertThrowsError(try KeyboardFontStore.validate(Data("wOFFnot a font".utf8)))
        XCTAssertThrowsError(try KeyboardFontStore.validate(Data("OTTO".utf8)))
    }

    func testRejectsOversizedFontBeforeParsing() {
        let tooLarge = Data(repeating: 0, count: KeyboardFontStore.maxBytes + 1)
        XCTAssertThrowsError(try KeyboardFontStore.validate(tooLarge))
    }
}
