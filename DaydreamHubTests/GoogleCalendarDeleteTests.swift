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
