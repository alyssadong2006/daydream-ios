import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Versioned JSON backup of birthdays. Contains only birthday fields and linked
/// Google event/calendar IDs. No tokens or credentials are ever included.
struct BirthdayBackup: Codable, Equatable {
    static let currentVersion = 1
    static let maxBytes = 5_000_000
    static let maxRecords = 10_000

    var version: Int
    var exportedAt: Date
    var birthdays: [Birthday]

    init(birthdays: [Birthday], exportedAt: Date = Date()) {
        self.version = Self.currentVersion
        self.exportedAt = exportedAt
        self.birthdays = birthdays
    }

    enum BackupError: LocalizedError, Equatable {
        case tooLarge
        case unreadable
        case unsupportedVersion(Int)
        case tooManyRecords
        case invalidRecord(index: Int, reason: String)
        case duplicateID(UUID)
        case duplicateGoogleEvent(String)

        var errorDescription: String? {
            switch self {
            case .tooLarge: return "The backup file is too large."
            case .unreadable: return "This file is not a valid Daydream birthdays backup."
            case .unsupportedVersion(let v): return "Unsupported backup version \(v)."
            case .tooManyRecords: return "The backup contains too many records."
            case .invalidRecord(let i, let r): return "Record \(i + 1) is invalid: \(r)."
            case .duplicateID(let id): return "The backup contains a duplicate ID (\(id.uuidString))."
            case .duplicateGoogleEvent(let e): return "The backup links the same Google event twice (\(e))."
            }
        }
    }

    func encoded() throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try enc.encode(self)
    }

    /// Decodes and fully validates. Any problem rejects the whole file (nothing is partially applied).
    static func decode(_ data: Data, currentYear: Int = Calendar.current.component(.year, from: Date())) throws -> BirthdayBackup {
        guard data.count <= maxBytes else { throw BackupError.tooLarge }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let backup: BirthdayBackup
        do { backup = try dec.decode(BirthdayBackup.self, from: data) } catch { throw BackupError.unreadable }
        guard backup.version == currentVersion else { throw BackupError.unsupportedVersion(backup.version) }
        guard backup.birthdays.count <= maxRecords else { throw BackupError.tooManyRecords }

        var ids = Set<UUID>()
        var events = Set<String>()
        for (i, b) in backup.birthdays.enumerated() {
            let name = b.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty { throw BackupError.invalidRecord(index: i, reason: "empty nickname") }
            if b.nickname.count > 200 { throw BackupError.invalidRecord(index: i, reason: "nickname too long") }
            if !BirthdayMath.isValid(month: b.month, day: b.day, birthYear: b.birthYear, currentYear: currentYear) {
                throw BackupError.invalidRecord(index: i, reason: "invalid date")
            }
            for g in [b.googleEventID, b.googleCalendarID] {
                if let g, g.isEmpty || g.count > 1024 { throw BackupError.invalidRecord(index: i, reason: "invalid Google ID") }
            }
            if (b.googleEventID == nil) != (b.googleCalendarID == nil) {
                throw BackupError.invalidRecord(index: i, reason: "Google event and calendar IDs must be set together")
            }
            guard ids.insert(b.id).inserted else { throw BackupError.duplicateID(b.id) }
            if let e = b.googleEventID, let c = b.googleCalendarID {
                guard events.insert("\(c)\u{0}\(e)").inserted else { throw BackupError.duplicateGoogleEvent(e) }
            }
        }
        return backup
    }
}

struct BirthdayImportSummary: Equatable {
    var added = 0
    var linked = 0      // existing records that gained missing Google links
    var skipped = 0     // existing records left untouched

    var message: String {
        "Imported \(added) new, linked \(linked) to Google events, left \(skipped) existing unchanged."
    }
}

extension BirthdayStore {
    /// Pure merge: never removes or overwrites existing records.
    /// - Same UUID: existing kept; only fills missing Google links from the backup.
    /// - New UUID whose Google event is already linked to another local record: skipped (avoids duplicate events).
    nonisolated static func merge(existing: [Birthday], incoming: [Birthday]) -> (result: [Birthday], summary: BirthdayImportSummary) {
        var result = existing
        var summary = BirthdayImportSummary()
        var indexByID = [UUID: Int]()
        for (i, b) in existing.enumerated() where indexByID[b.id] == nil { indexByID[b.id] = i }
        func key(_ b: Birthday) -> String? {
            guard let e = b.googleEventID, let c = b.googleCalendarID else { return nil }
            return "\(c)\u{0}\(e)"
        }
        var events = Set(existing.compactMap(key))
        for b in incoming {
            if let i = indexByID[b.id] {
                if result[i].googleEventID == nil, result[i].googleCalendarID == nil,
                   let k = key(b), !events.contains(k) {
                    result[i].googleEventID = b.googleEventID
                    result[i].googleCalendarID = b.googleCalendarID
                    events.insert(k)
                    summary.linked += 1
                } else { summary.skipped += 1 }
            } else if let k = key(b), events.contains(k) {
                summary.skipped += 1
            } else {
                if let k = key(b) { events.insert(k) }
                indexByID[b.id] = result.count
                result.append(b)
                summary.added += 1
            }
        }
        return (result, summary)
    }

    /// Validates then merges. On any error the store is untouched.
    func importBackup(_ data: Data) throws -> BirthdayImportSummary {
        let backup = try BirthdayBackup.decode(data)
        let (merged, summary) = Self.merge(existing: birthdays, incoming: backup.birthdays)
        if merged != birthdays { birthdays = merged }
        return summary
    }

    func exportBackupData() throws -> Data {
        try BirthdayBackup(birthdays: birthdays).encoded()
    }
}

/// Transferable for ShareLink; produces a .json file.
struct BirthdayBackupFile: Transferable {
    let data: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { item in
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("BirthdayBackup", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(item.filename)
            try item.data.write(to: url, options: [.atomic, .completeFileProtection])
            return SentTransferredFile(url, allowAccessingOriginalFile: false)
        }
    }
}
