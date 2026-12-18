import XCTest
@testable import DaydreamHub

final class WidgetRouteTests: XCTestCase {
    func testEachWidgetDestinationOpensAnAppRoute() {
        for destination in ["birthdays", "music", "photos", "appearance", "keyboard"] {
            let url = URL(string: "daydreamhub://\(destination)")!
            XCTAssertEqual(url.scheme, "daydreamhub")
            XCTAssertNotNil(HubRoute(rawValue: url.host ?? ""), destination)
        }
    }

    func testOldAppearanceShortcutOpensWidgetStudioInsteadOfRemovedIcons() {
        XCTAssertEqual(HubRoute(rawValue: "appearance"), .widgetStudio)
    }

    func testUnknownShortcutIsIgnored() {
        XCTAssertNil(HubRoute(rawValue: "settings"))
    }
}
