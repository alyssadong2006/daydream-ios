import Foundation

/// Pure date calculations. Feb 29 policy: in non-leap years the birthday is observed on Feb 28.
enum BirthdayMath {
    static func isLeap(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    /// Max day for a month. Feb allows 29 (leap day) when no year context.
    static func maxDay(month: Int) -> Int {
        switch month {
        case 2: return 29
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    static func isValid(month: Int, day: Int, birthYear: Int? = nil, currentYear: Int = Calendar.current.component(.year, from: Date())) -> Bool {
        guard (1...12).contains(month), day >= 1, day <= maxDay(month: month) else { return false }
        if let y = birthYear {
            guard y >= 1 && y <= currentYear else { return false }
            if month == 2 && day == 29 && !isLeap(y) { return false }
        }
        return true
    }

    /// Month/day as observed in `year` (Feb 29 -> Feb 28 in non-leap years).
    static func observedDay(month: Int, day: Int, year: Int) -> Int {
        (month == 2 && day == 29 && !isLeap(year)) ? 28 : day
    }

    /// Start of day of the next occurrence on or after `date`'s day.
    static func nextOccurrence(month: Int, day: Int, from date: Date, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: date)
        let year = calendar.component(.year, from: today)
        for y in year...(year + 8) {
            var c = DateComponents()
            c.year = y; c.month = month; c.day = observedDay(month: month, day: day, year: y)
            if let d = calendar.date(from: c), calendar.component(.month, from: d) == month, d >= today {
                return d
            }
        }
        return nil
    }

    static func daysUntil(month: Int, day: Int, from date: Date, calendar: Calendar = .current) -> Int? {
        guard let next = nextOccurrence(month: month, day: day, from: date, calendar: calendar) else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: next).day
    }

    /// Age the person turns on the next occurrence; nil without birth year or if invalid.
    static func turningAge(month: Int, day: Int, birthYear: Int?, from date: Date, calendar: Calendar = .current) -> Int? {
        guard let by = birthYear, let next = nextOccurrence(month: month, day: day, from: date, calendar: calendar) else { return nil }
        let age = calendar.component(.year, from: next) - by
        return age >= 0 ? age : nil
    }

    static func countdownText(days: Int) -> String {
        switch days {
        case 0: return "Today!"
        case 1: return "Tomorrow"
        default: return "In \(days) days"
        }
    }
}
