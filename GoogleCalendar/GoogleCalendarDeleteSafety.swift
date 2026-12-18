import Foundation

/// Conservative eligibility check for the explicit fallback after Google rejects If-Match.
/// Never use it to remove a series with historical occurrences or an event edited in Calendar.
enum GoogleCalendarDeleteSafety {
    static func mayRemoveEntireSeries(_ event: [String: Any], birthday: Birthday,
                                      now: Date = Date(), timeZone: TimeZone = .current) -> Bool {
        guard event["id"] as? String == birthday.googleEventID,
              event["status"] as? String != "cancelled",
              event["summary"] as? String == "🎂 \(birthday.nickname)'s birthday",
              (event["attendees"] as? [Any] ?? []).isEmpty else { return false }
        let priv = (event["extendedProperties"] as? [String: Any])?["private"] as? [String: String]
        guard priv?["daydreamHubBirthdayID"] == birthday.id.uuidString,
              priv?["app"] == "DaydreamHub" else { return false }
        let expectedRule = birthday.month == 2 && birthday.day == 29
            ? "RRULE:FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=28,29;BYSETPOS=-1"
            : "RRULE:FREQ=YEARLY"
        guard event["recurrence"] as? [String] == [expectedRule] else { return false }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        guard let startString = (event["start"] as? [String: Any])?["date"] as? String,
              let endString = (event["end"] as? [String: Any])?["date"] as? String,
              let start = formatter.date(from: startString),
              let nextDay = calendar.date(byAdding: .day, value: 1, to: start),
              formatter.string(from: nextDay) == endString,
              start >= calendar.startOfDay(for: now) else { return false }
        let year = calendar.component(.year, from: start)
        let expectedDay = birthday.month == 2 && birthday.day == 29 && !BirthdayMath.isLeap(year)
            ? 28 : birthday.day
        return calendar.component(.month, from: start) == birthday.month
            && calendar.component(.day, from: start) == expectedDay
            && (birthday.birthYear == nil || birthday.birthYear == year)
    }
}
