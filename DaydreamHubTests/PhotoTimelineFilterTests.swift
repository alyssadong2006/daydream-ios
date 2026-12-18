import XCTest
@testable import DaydreamHub

final class PhotoTimelineFilterTests: XCTestCase {
    func testIncludesChosenDayAndUsesNextLocalMidnightAcrossDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        let cutoff = try XCTUnwrap(PhotoTimelineFilter.endExclusive(for: day, calendar: calendar))
        XCTAssertEqual(calendar.component(.day, from: cutoff), 9)
        XCTAssertEqual(cutoff.timeIntervalSince(calendar.startOfDay(for: day)), 23 * 3600)
    }
}
