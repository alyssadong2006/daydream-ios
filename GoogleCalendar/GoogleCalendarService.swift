import Foundation
import SwiftUI
import UIKit
import GoogleSignIn

// NOTE: Birthday is defined by the Birthdays module:
// struct Birthday: Identifiable, Codable, Equatable { var id: UUID; var nickname: String; var month: Int; var day: Int; var birthYear: Int?; var googleEventID: String?; var googleCalendarID: String? }
//
// Setup (developer-owned): Info.plist needs `GIDClientID` and a URL scheme equal to the
// reversed client ID. The app must forward URLs to `GIDSignIn.sharedInstance.handle(_:)`.
// Sync is manual only (invoked by callers); there is no background sync.

enum GoogleCalendarError: LocalizedError {
    case missingClientID
    case notSignedIn
    case noPresenter
    case invalidBirthday
    case http(Int, String)
    case unsafeToDelete(String)
    case versionConflictForNewEvent

    var errorDescription: String? {
        switch self {
        case .missingClientID: return "Google Calendar needs setup for this build. Add an iOS OAuth client ID and its URL scheme in project.yml, regenerate the project, then reinstall the app."
        case .notSignedIn: return "Not signed in to Google."
        case .noPresenter: return "No view controller available to present Google sign-in."
        case .invalidBirthday: return "Birthday has an invalid month/day."
        case .http(let c, let m):
            if c == 412 {
                return "Google Calendar's event version changed (412). Check the event in Google Calendar and try again; Daydream kept the local birthday."
            }
            if c == 0 { return "Google Calendar error: \(m)" }
            return "Google Calendar API error \(c). The birthday was kept; check your Calendar connection and try again later."
        case .unsafeToDelete(let why): return "Refusing to modify event safely: \(why)"
        case .versionConflictForNewEvent:
            return "Google rejected the version check for this Daydream-created event. It was not deleted. You may keep it, or explicitly approve removing the whole event after Daydream checks its ownership again."
        }
    }
}

@MainActor
final class GoogleCalendarService: ObservableObject {
    @Published var isConnected: Bool = false
    @Published var status: String = "Not connected"

    static let scope = "https://www.googleapis.com/auth/calendar.events"
    private let defaultCalendarID = "primary"
    private let base = "https://www.googleapis.com/calendar/v3"
    private let markerKey = "daydreamHubBirthdayID"

    var isConfigured: Bool {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String,
              id.hasSuffix(".apps.googleusercontent.com"), !id.hasPrefix("REPLACE_") else { return false }
        let prefix = String(id.dropLast(".apps.googleusercontent.com".count))
        let expectedScheme = "com.googleusercontent.apps.\(prefix)"
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        return types.contains { ($0["CFBundleURLSchemes"] as? [String] ?? []).contains(expectedScheme) }
    }

    init() {
        guard isConfigured,
              let clientID = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String else {
            status = "Google Calendar setup needed"
            return
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.restorePreviousSignIn { [weak self] user, _ in
            Task { @MainActor in
                guard let self else { return }
                if let user, user.grantedScopes?.contains(Self.scope) == true {
                    self.isConnected = true
                    self.status = "Connected"
                }
            }
        }
    }

    // MARK: Auth

    func signIn() async throws {
        guard isConfigured,
              let clientID = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String else {
            status = GoogleCalendarError.missingClientID.localizedDescription
            throw GoogleCalendarError.missingClientID
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        guard let presenter = Self.topViewController() else { throw GoogleCalendarError.noPresenter }
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(
                withPresenting: presenter, hint: nil, additionalScopes: [Self.scope])
            guard result.user.grantedScopes?.contains(Self.scope) == true else {
                isConnected = false
                status = "Calendar permission not granted"
                throw GoogleCalendarError.notSignedIn
            }
            isConnected = true
            status = "Connected"
        } catch {
            isConnected = false
            status = "Sign-in failed: \(error.localizedDescription)"
            throw error
        }
    }

    func signOut() {
        GIDSignIn.sharedInstance.signOut()
        isConnected = false
        status = "Signed out"
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var vc = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let next = vc?.presentedViewController { vc = next }
        return vc
    }

    private func accessToken() async throws -> String {
        guard let user = GIDSignIn.sharedInstance.currentUser else {
            isConnected = false
            throw GoogleCalendarError.notSignedIn
        }
        let refreshed: GIDGoogleUser = try await withCheckedThrowingContinuation { cont in
            user.refreshTokensIfNeeded { u, err in
                if let u { cont.resume(returning: u) }
                else { cont.resume(throwing: err ?? GoogleCalendarError.notSignedIn) }
            }
        }
        return refreshed.accessToken.tokenString
    }

    // MARK: Dates

    private var cal: Calendar { Calendar(identifier: .gregorian) }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private func dateString(_ d: Date) -> String { Self.dayFormatter.string(from: d) }
    private func compactString(_ d: Date) -> String { dateString(d).replacingOccurrences(of: "-", with: "") }

    private func validDate(year: Int, month: Int, day: Int) -> Date? {
        var c = DateComponents(); c.year = year; c.month = month; c.day = day
        guard let d = cal.date(from: c),
              cal.component(.month, from: d) == month, cal.component(.day, from: d) == day else { return nil }
        return d
    }

    /// Feb 29 is observed on Feb 28 in non-leap years, matching the local countdown.
    private func observedDay(year: Int, month: Int, day: Int) -> Int {
        month == 2 && day == 29 && !BirthdayMath.isLeap(year) ? 28 : day
    }

    private func nextOccurrence(month: Int, day: Int, from now: Date = Date()) -> Date? {
        let today = cal.startOfDay(for: now)
        let y = cal.component(.year, from: today)
        for year in y...(y + 8) {
            if let d = validDate(year: year, month: month, day: observedDay(year: year, month: month, day: day)), d >= today { return d }
        }
        return nil
    }

    private func seriesStart(_ b: Birthday) -> Date? {
        let year = b.birthYear ?? cal.component(.year, from: Date())
        return validDate(year: year, month: b.month, day: observedDay(year: year, month: b.month, day: b.day))
    }

    // MARK: Public API

    func upsert(_ birthday: Birthday) async throws -> (eventID: String, calendarID: String) {
        guard (1...12).contains(birthday.month), (1...31).contains(birthday.day),
              let start = seriesStart(birthday),
              let end = cal.date(byAdding: .day, value: 1, to: start) else {
            throw GoogleCalendarError.invalidBirthday
        }
        let calendarID = birthday.googleCalendarID ?? defaultCalendarID
        let summary = "🎂 \(birthday.nickname)'s birthday"
        var body: [String: Any] = [
            "summary": summary,
            "start": ["date": dateString(start)],
            "end": ["date": dateString(end)],
            "recurrence": [birthday.month == 2 && birthday.day == 29
                ? "RRULE:FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=28,29;BYSETPOS=-1"
                : "RRULE:FREQ=YEARLY"],
            "transparency": "transparent",
            "extendedProperties": ["private": [markerKey: birthday.id.uuidString, "app": "DaydreamHub"]]
        ]

        if let eventID = birthday.googleEventID {
            // Existing event: only update fields that don't rewrite history unless needed.
            // We keep the original start (preserves past occurrences) and update the title.
            // Month/day edits require the user to recreate the entry; we patch summary only
            // when the existing series already matches month/day.
            let existing = try await getEvent(calendarID: calendarID, eventID: eventID)
            if let existing, (existing["status"] as? String) != "cancelled" {
                let marker = (existing["extendedProperties"] as? [String: Any])?["private"] as? [String: String]
                guard marker?[markerKey] == birthday.id.uuidString else {
                    throw GoogleCalendarError.unsafeToDelete("this event is no longer marked as belonging to the birthday")
                }
                guard let s = (existing["start"] as? [String: Any])?["date"] as? String,
                      let sd = Self.dayFormatter.date(from: s),
                      cal.component(.month, from: sd) == birthday.month,
                      cal.component(.day, from: sd) == observedDay(year: cal.component(.year, from: sd), month: birthday.month, day: birthday.day) else {
                    throw GoogleCalendarError.unsafeToDelete("birthday date changed; edit the Google event manually before syncing so historical occurrences are not rewritten")
                }
                let patch: [String: Any] = ["summary": summary,
                                            "extendedProperties": body["extendedProperties"]!]
                _ = try await send("PATCH", path: "/calendars/\(enc(calendarID))/events/\(enc(eventID))", body: patch,
                                   ifMatch: try Self.eventETag(existing))
                status = "Updated \(birthday.nickname)"
                return (eventID, calendarID)
            }
            // Event gone: fall through and create a new one.
        }
        body["id"] = nil
        let data = try await send("POST", path: "/calendars/\(enc(calendarID))/events", body: body)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = obj["id"] as? String else {
            throw GoogleCalendarError.http(0, "Missing event id in response")
        }
        status = "Synced \(birthday.nickname)"
        return (id, calendarID)
    }

    /// Removes only future occurrences. Throws if it cannot prove past history is preserved.
    /// Caveat: modified/cancelled individual instances (exceptions) are not inspected; past
    /// exceptions remain because the series is truncated, not deleted.
    func deleteFuture(_ birthday: Birthday) async throws {
        guard let eventID = birthday.googleEventID else { return }
        let calendarID = birthday.googleCalendarID ?? defaultCalendarID
        guard let event = try await getEvent(calendarID: calendarID, eventID: eventID) else {
            status = "Event already removed"; return
        }
        if (event["status"] as? String) == "cancelled" { status = "Event already removed"; return }

        // Only touch events created by this app for this birthday.
        let priv = (event["extendedProperties"] as? [String: Any])?["private"] as? [String: String]
        guard priv?[markerKey] == birthday.id.uuidString else {
            throw GoogleCalendarError.unsafeToDelete("event is not marked as created for this birthday")
        }
        guard let startStr = (event["start"] as? [String: Any])?["date"] as? String,
              let start = Self.dayFormatter.date(from: startStr) else {
            throw GoogleCalendarError.unsafeToDelete("event start is not an all-day date")
        }
        guard cal.component(.month, from: start) == birthday.month,
              cal.component(.day, from: start) == observedDay(year: cal.component(.year, from: start), month: birthday.month, day: birthday.day) else {
            throw GoogleCalendarError.unsafeToDelete("the local birthday date no longer matches the Google series; restore the old date before deleting")
        }
        guard let next = nextOccurrence(month: birthday.month, day: birthday.day) else {
            throw GoogleCalendarError.invalidBirthday
        }
        let path = "/calendars/\(enc(calendarID))/events/\(enc(eventID))"
        let version = try Self.eventETag(event)

        if start >= next {
            // No past occurrence exists: try the conditional delete first. Google can reject
            // it with 412 even immediately after a fresh GET; never bypass that silently.
            do {
                _ = try await send("DELETE", path: path, body: nil, ifMatch: version)
            } catch GoogleCalendarError.http(let code, _) where code == 412 {
                throw GoogleCalendarError.versionConflictForNewEvent
            }
            status = "Deleted \(birthday.nickname)"
            return
        }
        // Past occurrences exist: truncate recurrence.
        let rec = event["recurrence"] as? [String] ?? []
        let rules = rec.filter { $0.uppercased().hasPrefix("RRULE:") }
        guard rules.count == 1, rules[0].uppercased().contains("FREQ=YEARLY") else {
            throw GoogleCalendarError.unsafeToDelete("unexpected recurrence rule")
        }
        guard let lastKept = cal.date(byAdding: .day, value: -1, to: next) else {
            throw GoogleCalendarError.invalidBirthday
        }
        // Drop existing UNTIL/COUNT, then set UNTIL (date) strictly before next occurrence.
        let parts = rules[0].dropFirst("RRULE:".count).split(separator: ";").map(String.init)
            .filter { !$0.uppercased().hasPrefix("UNTIL=") && !$0.uppercased().hasPrefix("COUNT=") }
        let newRule = "RRULE:" + (parts + ["UNTIL=\(compactString(lastKept))"]).joined(separator: ";")
        let others = rec.filter { !$0.uppercased().hasPrefix("RRULE:") }
        _ = try await send("PATCH", path: path, body: ["recurrence": [newRule] + others], ifMatch: version)
        // Verify rather than claim success if Google retains a modified future instance.
        // A remaining exception requires attention; keep the local birthday so its event ID is not lost.
        let cutoff = ISO8601DateFormatter().string(from: next)
        let query = "?timeMin=\(encQuery(cutoff))&maxResults=2500"
        let remaining = try await send("GET", path: path + "/instances" + query, body: nil)
        let response = try JSONSerialization.jsonObject(with: remaining) as? [String: Any]
        guard response?["nextPageToken"] == nil,
              (response?["items"] as? [[String: Any]] ?? []).filter({ ($0["status"] as? String) != "cancelled" }).isEmpty else {
            throw GoogleCalendarError.unsafeToDelete("Google still reports future occurrences; inspect and remove any edited exceptions in Google Calendar")
        }
        status = "Removed future events for \(birthday.nickname)"
    }

    /// Explicitly approved fallback for an app-owned event with no historical occurrences.
    /// Re-fetch and check exact ownership/content before an unconditional delete, then verify
    /// Google reports it gone. Never use this for a series that has past birthdays.
    func deleteNewEventAfterConflict(_ birthday: Birthday) async throws {
        guard let eventID = birthday.googleEventID else {
            throw GoogleCalendarError.unsafeToDelete("the birthday is not linked to a Google event")
        }
        let calendarID = birthday.googleCalendarID ?? defaultCalendarID
        guard let event = try await getEvent(calendarID: calendarID, eventID: eventID) else {
            status = "Event already removed"
            return
        }
        guard GoogleCalendarDeleteSafety.mayRemoveEntireSeries(event, birthday: birthday) else {
            throw GoogleCalendarError.unsafeToDelete("Google's event no longer matches this new Daydream birthday, has guests, or has past occurrences")
        }
        let path = "/calendars/\(enc(calendarID))/events/\(enc(eventID))"
        _ = try await send("DELETE", path: path, body: nil)
        if let remaining = try await getEvent(calendarID: calendarID, eventID: eventID),
           (remaining["status"] as? String) != "cancelled" {
            throw GoogleCalendarError.unsafeToDelete("Google still returns the event after deletion; keep the local birthday and check Calendar")
        }
        status = "Deleted \(birthday.nickname)"
    }

    // MARK: HTTP

    /// Use the version from the event just read, never a wildcard or an old cached copy.
    /// A concurrent edit makes Google reject the mutation instead of overwriting it.
    static func eventETag(_ event: [String: Any]) throws -> String {
        guard let etag = event["etag"] as? String, !etag.isEmpty, etag != "*" else {
            throw GoogleCalendarError.unsafeToDelete("Google did not return an event version; no changes were made")
        }
        return etag
    }

    private func encQuery(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=?+"))) ?? s
    }

    private func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/@+"))) ?? s
    }

    private func getEvent(calendarID: String, eventID: String) async throws -> [String: Any]? {
        do {
            let data = try await send("GET", path: "/calendars/\(enc(calendarID))/events/\(enc(eventID))", body: nil)
            return try JSONSerialization.jsonObject(with: data) as? [String: Any]
        } catch GoogleCalendarError.http(let code, _) where code == 404 || code == 410 {
            return nil
        }
    }

    static func request(_ method: String, url: URL, token: String, body: [String: Any]?, ifMatch: String?) throws -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        // The delete path validates a freshly fetched event version; do not trust a cached GET.
        if method == "GET" { req.cachePolicy = .reloadIgnoringLocalCacheData }
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let ifMatch { req.setValue(ifMatch, forHTTPHeaderField: "If-Match") }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return req
    }

    private func send(_ method: String, path: String, body: [String: Any]?, ifMatch: String? = nil) async throws -> Data {
        let token = try await accessToken()
        guard let url = URL(string: base + path) else { throw GoogleCalendarError.http(0, "Bad URL") }
        let req = try Self.request(method, url: url, token: token, body: body, ifMatch: ifMatch)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let msg = String(data: data, encoding: .utf8) ?? ""
            status = "Google API error \(code)"
            throw GoogleCalendarError.http(code, msg)
        }
        return data
    }
}
