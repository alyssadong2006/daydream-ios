import XCTest
@testable import DaydreamHub

@MainActor
final class BirthdayBackupTests: XCTestCase {
    private func store() -> BirthdayStore {
        BirthdayStore(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("bb-\(UUID().uuidString).json"))
    }

    func testRoundTripPreservesGoogleIDs() throws {
        let b = Birthday(nickname: "A", month: 3, day: 4, birthYear: 1990, googleEventID: "e1", googleCalendarID: "c1")
        let s = store(); s.add(b)
        let data = try s.exportBackupData()
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("e1"))
        XCTAssertFalse(text.lowercased().contains("token"))
        let t = store()
        let summary = try t.importBackup(data)
        XCTAssertEqual(summary.added, 1)
        XCTAssertEqual(t.birthdays, [b])
    }

    func testMergeDoesNotOverwriteOrDelete() throws {
        let id = UUID()
        let local = Birthday(id: id, nickname: "Local", month: 1, day: 1)
        let other = Birthday(nickname: "Other", month: 2, day: 2)
        let s = store(); s.add(local); s.add(other)
        let incoming = BirthdayBackup(birthdays: [Birthday(id: id, nickname: "Changed", month: 5, day: 5,
                                                           googleEventID: "e", googleCalendarID: "c")])
        let summary = try s.importBackup(incoming.encoded())
        XCTAssertEqual(summary.linked, 1)
        XCTAssertEqual(s.birthdays.count, 2)
        let merged = s.birthdays.first { $0.id == id }!
        XCTAssertEqual(merged.nickname, "Local")
        XCTAssertEqual(merged.month, 1)
        XCTAssertEqual(merged.googleEventID, "e")
    }

    func testExistingGoogleLinkNotOverwrittenAndNoDuplicateEventRecord() throws {
        let id = UUID()
        let local = Birthday(id: id, nickname: "L", month: 1, day: 1, googleEventID: "old", googleCalendarID: "c")
        let (r, sum) = BirthdayStore.merge(existing: [local], incoming: [
            Birthday(id: id, nickname: "L", month: 1, day: 1, googleEventID: "new", googleCalendarID: "c"),
            Birthday(nickname: "Dup", month: 1, day: 1, googleEventID: "old", googleCalendarID: "c")])
        XCTAssertEqual(r, [local])
        XCTAssertEqual(sum.skipped, 2)
    }

    func testRejectsInvalidAndDuplicatesWithoutChangingStore() throws {
        let s = store(); s.add(Birthday(nickname: "Keep", month: 1, day: 1))
        let before = s.birthdays
        let id = UUID()
        let bad: [[Birthday]] = [
            [Birthday(nickname: " ", month: 1, day: 1)],
            [Birthday(nickname: "x", month: 13, day: 1)],
            [Birthday(nickname: "x", month: 2, day: 29, birthYear: 2001)],
            [Birthday(id: id, nickname: "x", month: 1, day: 1), Birthday(id: id, nickname: "y", month: 1, day: 2)],
            [Birthday(nickname: "x", month: 1, day: 1, googleEventID: "e", googleCalendarID: nil)],
            [Birthday(nickname: "x", month: 1, day: 1, googleEventID: "e", googleCalendarID: "c"),
             Birthday(nickname: "y", month: 1, day: 2, googleEventID: "e", googleCalendarID: "c")],
        ]
        for list in bad {
            XCTAssertThrowsError(try s.importBackup(BirthdayBackup(birthdays: list).encoded()))
            XCTAssertEqual(s.birthdays, before)
        }
        XCTAssertThrowsError(try s.importBackup(Data("nope".utf8)))
        var v = BirthdayBackup(birthdays: [])
        v.version = 99
        XCTAssertThrowsError(try s.importBackup(v.encoded()))
        XCTAssertEqual(s.birthdays, before)
    }

    func testImportIdempotent() throws {
        let s = store(); s.add(Birthday(nickname: "A", month: 3, day: 4))
        let data = try s.exportBackupData()
        let sum = try s.importBackup(data)
        XCTAssertEqual(sum.added, 0)
        XCTAssertEqual(s.birthdays.count, 1)
    }
}
