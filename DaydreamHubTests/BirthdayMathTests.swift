import XCTest
@testable import DaydreamHub

final class BirthdayMathTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: 15))!
    }

    func testLeapYears() {
        XCTAssertTrue(BirthdayMath.isLeap(2024))
        XCTAssertFalse(BirthdayMath.isLeap(1900))
        XCTAssertTrue(BirthdayMath.isLeap(2000))
    }

    func testValidation() {
        XCTAssertTrue(BirthdayMath.isValid(month: 2, day: 29))
        XCTAssertFalse(BirthdayMath.isValid(month: 2, day: 30))
        XCTAssertFalse(BirthdayMath.isValid(month: 4, day: 31))
        XCTAssertFalse(BirthdayMath.isValid(month: 2, day: 29, birthYear: 2001, currentYear: 2025))
        XCTAssertTrue(BirthdayMath.isValid(month: 2, day: 29, birthYear: 2000, currentYear: 2025))
    }

    func testToday() {
        XCTAssertEqual(BirthdayMath.daysUntil(month: 6, day: 10, from: date(2025, 6, 10), calendar: cal), 0)
    }

    func testRollsToNextYear() {
        XCTAssertEqual(BirthdayMath.daysUntil(month: 1, day: 1, from: date(2025, 12, 31), calendar: cal), 1)
    }

    func testFeb29NonLeapUsesFeb28() {
        XCTAssertEqual(BirthdayMath.daysUntil(month: 2, day: 29, from: date(2025, 2, 20), calendar: cal), 8)
    }

    func testFeb29LeapYear() {
        XCTAssertEqual(BirthdayMath.daysUntil(month: 2, day: 29, from: date(2024, 2, 20), calendar: cal), 9)
    }

    func testFeb29AfterFeb28InNonLeapGoesToNextLeapOrNext28() {
        // 2025-03-01 -> next is 2026-02-28 = 364 days
        XCTAssertEqual(BirthdayMath.daysUntil(month: 2, day: 29, from: date(2025, 3, 1), calendar: cal), 364)
    }

    func testTurningAge() {
        XCTAssertEqual(BirthdayMath.turningAge(month: 6, day: 10, birthYear: 2000, from: date(2025, 6, 10), calendar: cal), 25)
        XCTAssertEqual(BirthdayMath.turningAge(month: 6, day: 10, birthYear: 2000, from: date(2025, 6, 11), calendar: cal), 26)
        XCTAssertNil(BirthdayMath.turningAge(month: 6, day: 10, birthYear: nil, from: date(2025, 6, 10), calendar: cal))
    }

    func testCountdownText() {
        XCTAssertEqual(BirthdayMath.countdownText(days: 0), "Today!")
        XCTAssertEqual(BirthdayMath.countdownText(days: 1), "Tomorrow")
        XCTAssertEqual(BirthdayMath.countdownText(days: 5), "In 5 days")
    }
}
