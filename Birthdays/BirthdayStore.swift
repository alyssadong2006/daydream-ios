import Foundation
import SwiftUI

@MainActor
final class BirthdayStore: ObservableObject {
    @Published var birthdays: [Birthday] = [] {
        didSet { if persistEnabled { save() } }
    }
    @Published var lastError: String?
    private(set) var busyCalendarIDs = Set<UUID>()

    func beginCalendarWork(id: UUID) -> Bool {
        guard !busyCalendarIDs.contains(id) else { return false }
        busyCalendarIDs.insert(id)
        return true
    }

    func endCalendarWork(id: UUID) { busyCalendarIDs.remove(id) }

    private let fileURL: URL
    private var persistEnabled = false

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
                ?? FileManager.default.temporaryDirectory
            self.fileURL = base.appendingPathComponent("birthdays.json")
        }
        load()
        persistEnabled = true
    }

    func add(_ birthday: Birthday) { birthdays.append(birthday) }

    func update(_ birthday: Birthday) {
        guard let i = birthdays.firstIndex(where: { $0.id == birthday.id }) else { return }
        birthdays[i] = birthday
    }

    func delete(id: UUID) { birthdays.removeAll { $0.id == id } }

    func delete(at offsets: IndexSet, in list: [Birthday]) {
        let ids = Set(offsets.map { list[$0].id })
        birthdays.removeAll { ids.contains($0.id) }
    }

    /// Sorted by soonest upcoming, ties by nickname.
    func sortedByUpcoming(from date: Date = Date(), calendar: Calendar = .current) -> [Birthday] {
        birthdays.sorted {
            let a = BirthdayMath.daysUntil(month: $0.month, day: $0.day, from: date, calendar: calendar) ?? Int.max
            let b = BirthdayMath.daysUntil(month: $1.month, day: $1.day, from: date, calendar: calendar) ?? Int.max
            return a != b ? a < b : $0.nickname.localizedCaseInsensitiveCompare($1.nickname) == .orderedAscending
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            birthdays = try JSONDecoder().decode([Birthday].self, from: Data(contentsOf: fileURL))
        } catch {
            lastError = "Could not load birthdays: \(error.localizedDescription)"
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(birthdays)
            try data.write(to: fileURL, options: .atomic)
            lastError = nil
        } catch {
            lastError = "Could not save birthdays: \(error.localizedDescription)"
        }
    }
}
