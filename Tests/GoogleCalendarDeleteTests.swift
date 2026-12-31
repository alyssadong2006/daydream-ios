import XCTest
@testable import DaydreamHub

@MainActor
final class GoogleCalendarDeleteTests: XCTestCase {
    func testUsesCurrentGoogleETagForConditionalWrites() throws {
        let version = try GoogleCalendarService.eventETag(["etag": "\"revision-12\""])
        XCTAssertEqual(version, "\"revision-12\"")
    }

    func testDeleteRequestSendsFreshVersionToGoogle() throws {
        let version = try GoogleCalendarService.eventETag(["etag": "\"revision-12\""])
        let url = try XCTUnwrap(URL(string: "https://www.googleapis.com/calendar/v3/calendars/primary/events/test"))
        let request = try GoogleCalendarService.request("DELETE", url: url, token: "test-token", body: nil, ifMatch: version)
        XCTAssertEqual(request.httpMethod, "DELETE")
        XCTAssertEqual(request.value(forHTTPHeaderField: "If-Match"), "\"revision-12\"")
        XCTAssertNil(request.httpBody)
    }

    func testGetEventBypassesCachedVersion() throws {
        let url = try XCTUnwrap(URL(string: "https://www.googleapis.com/calendar/v3/calendars/primary/events/test"))
        let request = try GoogleCalendarService.request("GET", url: url, token: "test-token", body: nil, ifMatch: nil)
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertNil(request.value(forHTTPHeaderField: "If-Match"))
    }

    func testExplicitFallbackRequestDoesNotCarryStaleIfMatch() throws {
        let url = try XCTUnwrap(URL(string: "https://www.googleapis.com/calendar/v3/calendars/primary/events/test"))
        let request = try GoogleCalendarService.request("DELETE", url: url, token: "test-token", body: nil, ifMatch: nil)
        XCTAssertNil(request.value(forHTTPHeaderField: "If-Match"))
    }

    func testFallbackOnlyAcceptsUneditedAppOwnedFutureSeries() {
        let id = UUID()
        let birthday = Birthday(id: id, nickname: "test", month: 12, day: 18, googleEventID: "event-1")
        let event: [String: Any] = [
            "id": "event-1", "summary": "🎂 test's birthday",
            "start": ["date": "2026-12-18"], "end": ["date": "2026-12-19"],
            "recurrence": ["RRULE:FREQ=YEARLY"],
            "extendedProperties": ["private": ["daydreamHubBirthdayID": id.uuidString, "app": "DaydreamHub"]]
        ]
        let now = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(secondsFromGMT: 0),
                                 year: 2026, month: 12, day: 18, hour: 12).date!
        let utc = TimeZone(secondsFromGMT: 0)!
        XCTAssertTrue(GoogleCalendarDeleteSafety.mayRemoveEntireSeries(event, birthday: birthday, now: now, timeZone: utc))
        var edited = event
        edited["summary"] = "A different appointment"
        XCTAssertFalse(GoogleCalendarDeleteSafety.mayRemoveEntireSeries(edited, birthday: birthday, now: now, timeZone: utc))
        edited = event
        edited["attendees"] = [["email": "someone@example.com"]]
        XCTAssertFalse(GoogleCalendarDeleteSafety.mayRemoveEntireSeries(edited, birthday: birthday, now: now, timeZone: utc))
        edited = event
        edited["extendedProperties"] = ["private": ["daydreamHubBirthdayID": UUID().uuidString, "app": "DaydreamHub"]]
        XCTAssertFalse(GoogleCalendarDeleteSafety.mayRemoveEntireSeries(edited, birthday: birthday, now: now, timeZone: utc))
        edited = event
        edited["id"] = "someone-elses-event"
        XCTAssertFalse(GoogleCalendarDeleteSafety.mayRemoveEntireSeries(edited, birthday: birthday, now: now, timeZone: utc))
        edited = event
        edited["recurrence"] = ["RRULE:FREQ=MONTHLY"]
        XCTAssertFalse(GoogleCalendarDeleteSafety.mayRemoveEntireSeries(edited, birthday: birthday, now: now, timeZone: utc))
        edited = event
        edited["status"] = "cancelled"
        XCTAssertFalse(GoogleCalendarDeleteSafety.mayRemoveEntireSeries(edited, birthday: birthday, now: now, timeZone: utc))
        let tomorrow = now.addingTimeInterval(86_400)
        XCTAssertFalse(GoogleCalendarDeleteSafety.mayRemoveEntireSeries(event, birthday: birthday, now: tomorrow, timeZone: utc))
    }

    func testSecondSyncIsBlockedUntilFirstFinishes() {
        let store = BirthdayStore(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let id = UUID()
        XCTAssertTrue(store.beginCalendarWork(id: id))
        XCTAssertFalse(store.beginCalendarWork(id: id))
        store.endCalendarWork(id: id)
        XCTAssertTrue(store.beginCalendarWork(id: id))
        store.endCalendarWork(id: id)
    }

    func testRefusesMutationWithoutAnEventVersion() {
        XCTAssertThrowsError(try GoogleCalendarService.eventETag([:]))
        XCTAssertThrowsError(try GoogleCalendarService.eventETag(["etag": "*"]))
    }

    func testConflictErrorDoesNotExposeRawServerResponse() {
        let error = GoogleCalendarError.http(412, "{\"error\":\"private event details\"}")
        XCTAssertTrue(error.localizedDescription.contains("changed"))
        XCTAssertFalse(error.localizedDescription.contains("private event details"))
    }
}
