import Foundation

/// A user playlist. Holds only track IDs; removing an entry never touches audio files.
struct MusicPlaylist: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var trackIDs: [UUID] = []      // unique, ordered
    var createdAt: Date = Date()
}

/// Pure, persistent playlist collection (no AVFoundation) so it is unit-testable.
struct PlaylistStore: Equatable {
    private(set) var playlists: [MusicPlaylist] = []

    private struct File: Codable { var version: Int; var playlists: [MusicPlaylist] }
    static let currentVersion = 1

    static func cleanName(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Untitled Playlist" : t
    }

    func playlist(_ id: UUID) -> MusicPlaylist? { playlists.first { $0.id == id } }

    @discardableResult
    mutating func create(name: String, trackIDs: [UUID] = []) -> MusicPlaylist {
        let p = MusicPlaylist(name: Self.cleanName(name), trackIDs: Self.unique(trackIDs))
        playlists.append(p)
        return p
    }
    mutating func rename(_ id: UUID, to name: String) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].name = Self.cleanName(name)
    }
    mutating func delete(_ id: UUID) { playlists.removeAll { $0.id == id } }

    /// Adds tracks not already present, preserving order. Returns number added.
    @discardableResult
    mutating func add(_ ids: [UUID], to id: UUID) -> Int {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return 0 }
        let existing = Set(playlists[i].trackIDs)
        let new = Self.unique(ids).filter { !existing.contains($0) }
        playlists[i].trackIDs.append(contentsOf: new)
        return new.count
    }
    mutating func remove(at offsets: IndexSet, from id: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        for o in offsets.sorted(by: >) where playlists[i].trackIDs.indices.contains(o) {
            playlists[i].trackIDs.remove(at: o)
        }
    }
    mutating func remove(trackID: UUID, from id: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[i].trackIDs.removeAll { $0 == trackID }
    }
    /// Same semantics as SwiftUI `onMove`.
    mutating func move(in id: UUID, from source: IndexSet, to destination: Int) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        var arr = playlists[i].trackIDs
        let moving = source.sorted().filter { arr.indices.contains($0) }.map { arr[$0] }
        let before = source.filter { $0 < destination }.count
        for o in source.sorted(by: >) where arr.indices.contains(o) { arr.remove(at: o) }
        let at = max(0, min(arr.count, destination - before))
        arr.insert(contentsOf: moving, at: at)
        playlists[i].trackIDs = arr
    }
    /// Removes a track from every playlist (used only when a track is deleted from the library).
    mutating func purge(trackID: UUID) {
        for i in playlists.indices { playlists[i].trackIDs.removeAll { $0 == trackID } }
    }

    /// Backup restore: never deletes. Same ID → appends missing known tracks; new ID → added.
    /// Track IDs not in `knownTracks` are dropped. Returns (added, updated) playlist counts.
    @discardableResult
    mutating func merge(_ incoming: [MusicPlaylist], knownTracks: Set<UUID>, limit: Int = 1_000) -> (added: Int, updated: Int) {
        var added = 0, updated = 0
        for p in incoming {
            let ids = Self.unique(p.trackIDs).filter { knownTracks.contains($0) }
            if let i = playlists.firstIndex(where: { $0.id == p.id }) {
                let existing = Set(playlists[i].trackIDs)
                let new = ids.filter { !existing.contains($0) }
                if !new.isEmpty { playlists[i].trackIDs.append(contentsOf: new); updated += 1 }
            } else if playlists.count < limit {
                playlists.append(MusicPlaylist(id: p.id, name: String(Self.cleanName(p.name).prefix(200)),
                                               trackIDs: ids, createdAt: p.createdAt))
                added += 1
            }
        }
        return (added, updated)
    }

    private static func unique(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>(); return ids.filter { seen.insert($0).inserted }
    }

    // MARK: Persistence
    enum LoadResult { case ok(PlaylistStore), missing, corrupt }

    static func load(from url: URL, fm: FileManager = .default) -> LoadResult {
        guard fm.fileExists(atPath: url.path) else { return .missing }
        guard let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return .corrupt }
        var s = PlaylistStore(); s.playlists = f.playlists
        return .ok(s)
    }
    func save(to url: URL) throws {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        try enc.encode(File(version: Self.currentVersion, playlists: playlists)).write(to: url, options: .atomic)
    }
    /// Preserve an unreadable file instead of overwriting it.
    static func quarantine(_ url: URL, fm: FileManager = .default) {
        let dest = url.deletingLastPathComponent().appendingPathComponent("playlists.corrupt-\(Int(Date().timeIntervalSince1970)).json")
        try? fm.moveItem(at: url, to: dest)
    }
}

/// Pure playback-order engine (shuffle / repeat wrapping) shared by All Songs and playlists.
struct PlaybackQueue {
    private(set) var order: [UUID] = []
    private(set) var current: UUID?

    init() {}
    init(base: [UUID], shuffle: Bool, current: UUID?) { rebuild(base: base, shuffle: shuffle, current: current) }

    /// Rebuild order. Current track (if in base) is kept first when shuffling.
    mutating func rebuild(base: [UUID], shuffle: Bool, current: UUID?) {
        self.current = (current != nil && base.contains(current!)) ? current : nil
        if shuffle {
            var rest = base.filter { $0 != self.current }.shuffled()
            if let c = self.current { rest.insert(c, at: 0) }
            order = rest
        } else { order = base }
    }

    var index: Int? { current.flatMap { order.firstIndex(of: $0) } }
    var upcoming: [UUID] { index.map { Array(order[($0 + 1)...]) } ?? [] }

    mutating func select(_ id: UUID) { if order.contains(id) { current = id } }

    /// Moves forward. At end: wraps if `wrap` (reshuffling when `reshuffle`), else returns nil.
    mutating func advance(wrap: Bool, reshuffle: Bool) -> UUID? {
        guard !order.isEmpty else { return nil }
        guard let i = index else { current = order[0]; return current }
        if i + 1 < order.count { current = order[i + 1]; return current }
        guard wrap else { return nil }
        if reshuffle && order.count > 1 {
            var o = order.shuffled()
            if o[0] == order[i], let j = o.indices.dropFirst().randomElement() { o.swapAt(0, j) }
            order = o
        }
        current = order[0]; return current
    }

    mutating func back(wrap: Bool) -> UUID? {
        guard !order.isEmpty else { return nil }
        guard let i = index else { current = order[0]; return current }
        if i > 0 { current = order[i - 1]; return current }
        guard wrap else { return nil }
        current = order[order.count - 1]; return current
    }
}
