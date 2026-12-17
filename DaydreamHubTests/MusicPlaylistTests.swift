import XCTest
@testable import DaydreamHub

final class MusicPlaylistTests: XCTestCase {
    private let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    func testCreateRenameDeleteAddRemoveNoDuplicates() {
        var s = PlaylistStore()
        let p = s.create(name: "  Mix ", trackIDs: [a, a, b])
        XCTAssertEqual(s.playlist(p.id)?.name, "Mix")
        XCTAssertEqual(s.playlist(p.id)?.trackIDs, [a, b])
        XCTAssertEqual(s.add([b, c], to: p.id), 1)
        s.rename(p.id, to: "  ")
        XCTAssertEqual(s.playlist(p.id)?.name, "Untitled Playlist")
        s.remove(at: IndexSet(integer: 0), from: p.id)
        XCTAssertEqual(s.playlist(p.id)?.trackIDs, [b, c])
        s.delete(p.id)
        XCTAssertTrue(s.playlists.isEmpty)
    }

    func testMove() {
        var s = PlaylistStore()
        let p = s.create(name: "m", trackIDs: [a, b, c, d])
        s.move(in: p.id, from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(s.playlist(p.id)?.trackIDs, [b, c, a, d])
        s.move(in: p.id, from: IndexSet(integer: 3), to: 0)
        XCTAssertEqual(s.playlist(p.id)?.trackIDs, [d, b, c, a])
    }

    func testPersistenceRoundTripAndCorrupt() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("playlists.json")
        if case .missing = PlaylistStore.load(from: url) {} else { XCTFail() }
        var s = PlaylistStore(); s.create(name: "X", trackIDs: [a, b])
        try s.save(to: url)
        guard case .ok(let loaded) = PlaylistStore.load(from: url) else { return XCTFail() }
        XCTAssertEqual(loaded, s)
        try Data("garbage".utf8).write(to: url)
        if case .corrupt = PlaylistStore.load(from: url) {} else { XCTFail() }
        PlaylistStore.quarantine(url)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).count, 1)
    }

    func testPurgeTrack() {
        var s = PlaylistStore()
        let p = s.create(name: "p", trackIDs: [a, b]); let q = s.create(name: "q", trackIDs: [b])
        s.purge(trackID: b)
        XCTAssertEqual(s.playlist(p.id)?.trackIDs, [a]); XCTAssertEqual(s.playlist(q.id)?.trackIDs, [])
    }

    func testSequentialQueueRepeatWrap() {
        var q = PlaybackQueue(base: [a, b, c], shuffle: false, current: a)
        XCTAssertEqual(q.upcoming, [b, c])
        XCTAssertEqual(q.advance(wrap: false, reshuffle: false), b)
        XCTAssertEqual(q.advance(wrap: false, reshuffle: false), c)
        XCTAssertNil(q.advance(wrap: false, reshuffle: false))   // repeat off stops
        XCTAssertEqual(q.advance(wrap: true, reshuffle: false), a) // repeat all wraps
        XCTAssertEqual(q.back(wrap: true), c)
        XCTAssertEqual(q.back(wrap: false), b)
    }

    func testShuffleVisitsEachOnceCurrentFirstAndRewrapNoImmediateRepeat() {
        let base = [a, b, c, d]
        for _ in 0..<50 {
            var q = PlaybackQueue(base: base, shuffle: true, current: c)
            XCTAssertEqual(q.order.first, c)
            XCTAssertEqual(Set(q.order), Set(base)); XCTAssertEqual(q.order.count, 4)
            var seen = [c]
            while let n = q.advance(wrap: false, reshuffle: true) { seen.append(n) }
            XCTAssertEqual(Set(seen), Set(base)); XCTAssertEqual(seen.count, 4)
            let last = q.current
            let wrapped = q.advance(wrap: true, reshuffle: true)
            XCTAssertNotEqual(wrapped, last)
            XCTAssertEqual(Set(q.order), Set(base))
        }
    }

    func testRebuildDropsMissingCurrent() {
        var q = PlaybackQueue(base: [a, b], shuffle: false, current: a)
        q.rebuild(base: [b, c], shuffle: false, current: a)
        XCTAssertNil(q.current)
        XCTAssertEqual(q.advance(wrap: false, reshuffle: false), b)
    }
}
