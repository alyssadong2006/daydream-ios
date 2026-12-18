import XCTest
@testable import DaydreamHub

final class WidgetActionTests: XCTestCase {
    func testMusicControlIntentsCarryTheRequestedAction() {
        XCTAssertEqual(MusicWidgetControlIntent(action: .previous).action, .previous)
        XCTAssertEqual(MusicWidgetControlIntent(action: .toggle).action, .toggle)
        XCTAssertEqual(MusicWidgetControlIntent(action: .next).action, .next)
    }

    func testMusicWidgetReloadUsesItsRegisteredKind() {
        XCTAssertEqual(MusicWidgetState.widgetKind, "DaydreamMusic")
    }
}
