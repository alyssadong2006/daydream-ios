import Foundation
import AVFoundation
import MediaPlayer
import Combine
import WidgetKit

@MainActor
final class MusicLibrary: ObservableObject {
    static let shared = MusicLibrary()
    @Published private(set) var tracks: [MusicTrack] = []
    @Published private(set) var currentTrackID: UUID?
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published var shuffleEnabled = false { didSet { if oldValue != shuffleEnabled { rebuildOrder() ; persistSettings() } } }
    @Published var repeatMode: RepeatMode = .off { didSet { persistSettings() } }
    @Published var errorMessage: String?

    @Published private(set) var playlists: [MusicPlaylist] = []
    /// nil = All Songs; otherwise the playlist the current queue was started from.
    @Published private(set) var activePlaylistID: UUID?
    private var store = PlaylistStore()
    private var playlistsLoadedSafely = true
    private var playQueue = PlaybackQueue()  // playback order
    private let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var remoteConfigured = false
    private var lastWidgetHeartbeat = Date.distantPast
    private let fm = FileManager.default

    var currentTrack: MusicTrack? { tracks.first { $0.id == currentTrackID } }
    /// Upcoming tracks in play order.
    var queue: [MusicTrack] {
        playQueue.upcoming.compactMap { tid in tracks.first { $0.id == tid } }
    }

    // MARK: Paths
    private var musicDir: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Music", isDirectory: true)
    }
    private var supportDir: URL {
        fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Music", isDirectory: true)
    }
    private var libraryURL: URL { supportDir.appendingPathComponent("library.json") }
    private var playlistsURL: URL { supportDir.appendingPathComponent("playlists.json") }
    private var settingsURL: URL { supportDir.appendingPathComponent("settings.json") }

    func fileURL(for track: MusicTrack) -> URL { musicDir.appendingPathComponent(track.fileName) }

    // MARK: Init
    init() {
        try? fm.createDirectory(at: musicDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: supportDir, withIntermediateDirectories: true)
        load()
        loadPlaylists()
        rebuildOrder()
        player.actionAtItemEnd = .pause
        setupRemoteCommands()
        observeSession()
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] t in
            Task { @MainActor in
                guard let self else { return }
                self.currentTime = t.seconds.isFinite ? t.seconds : 0
                self.updateNowPlayingProgress()
                if self.isPlaying && Date().timeIntervalSince(self.lastWidgetHeartbeat) > 30 * 60 {
                    self.publishWidgetState()
                }
            }
        }
        publishWidgetState()
    }

    private func publishWidgetState() {
        lastWidgetHeartbeat = Date()
        MusicWidgetState(title: currentTrack?.title ?? "Nothing playing",
                         artist: currentTrack?.artist,
                         isPlaying: isPlaying,
                         hasTracks: !tracks.isEmpty,
                         savedAt: Date()).save()
        WidgetCenter.shared.reloadTimelines(ofKind: MusicWidgetState.widgetKind)
    }

    func controlFromWidget(_ action: MusicWidgetAction) {
        switch action {
        case .toggle: togglePlayPause()
        case .next: next()
        case .previous: previous()
        }
    }

    // MARK: Persistence
    private struct Settings: Codable { var shuffle: Bool; var repeatMode: RepeatMode }

    private func load() {
        if let data = try? Data(contentsOf: libraryURL),
           let decoded = try? JSONDecoder().decode([MusicTrack].self, from: data) {
            // drop entries whose files vanished
            tracks = decoded.filter { fm.fileExists(atPath: fileURL(for: $0).path) }
        }
        if let data = try? Data(contentsOf: settingsURL), let s = try? JSONDecoder().decode(Settings.self, from: data) {
            shuffleEnabled = s.shuffle; repeatMode = s.repeatMode
        }
    }
    private func loadPlaylists() {
        switch PlaylistStore.load(from: playlistsURL) {
        case .ok(let s): store = s
        case .missing: break
        case .corrupt:
            PlaylistStore.quarantine(playlistsURL)
            errorMessage = "Playlists file was unreadable; it was kept aside and playlists were reset."
        }
        playlists = store.playlists
    }
    private func commitPlaylists() {
        playlists = store.playlists
        do { try store.save(to: playlistsURL) }
        catch { errorMessage = "Couldn't save playlists: \(error.localizedDescription)" }
        rebuildOrder()
    }
    private func persist() {
        do { try JSONEncoder().encode(tracks).write(to: libraryURL, options: .atomic) }
        catch { errorMessage = "Couldn't save library: \(error.localizedDescription)" }
    }
    private func persistSettings() {
        try? JSONEncoder().encode(Settings(shuffle: shuffleEnabled, repeatMode: repeatMode)).write(to: settingsURL, options: .atomic)
    }

    // MARK: Import
    func importFiles(_ result: Result<[URL], Error>) async {
        switch result {
        case .failure(let e): errorMessage = "Import failed: \(e.localizedDescription)"
        case .success(let urls):
            var failures: [String] = []
            for url in urls {
                do { try await importOne(url) }
                catch { failures.append("\(url.lastPathComponent): \(error.localizedDescription)") }
            }
            if !failures.isEmpty { errorMessage = "Could not import:\n" + failures.joined(separator: "\n") }
        }
    }

    /// Imports an already-downloaded local audio file (e.g. produced by the YouTube import service)
    /// through the same copy + playability validation pipeline as Files imports.
    /// `title` (e.g. from YouTube metadata) overrides embedded/filename titles when non-empty.
    /// The caller owns `source` and is responsible for cleaning up its temp file; this method never
    /// deletes or modifies it. No networking happens here.
    func importDownloadedAudio(from source: URL, title: String) async throws {
        try await importOne(source, titleOverride: title)
    }

    private func importOne(_ source: URL, titleOverride: String? = nil) async throws {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }

        let id = UUID()
        let ext = source.pathExtension
        let stored = ext.isEmpty ? id.uuidString : "\(id.uuidString).\(ext)"
        let dest = musicDir.appendingPathComponent(stored)
        try fm.createDirectory(at: musicDir, withIntermediateDirectories: true)

        // Copy via coordinator to a temp name, then move atomically.
        var coordErr: NSError?
        var copyErr: Error?
        let tmp = musicDir.appendingPathComponent(".\(id.uuidString).part")
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordErr) { readURL in
            do { try self.fm.copyItem(at: readURL, to: tmp) } catch { copyErr = error }
        }
        if let e = coordErr ?? copyErr { try? fm.removeItem(at: tmp); throw e }
        do { try fm.moveItem(at: tmp, to: dest) } catch { try? fm.removeItem(at: tmp); throw error }

        // Validate it's playable audio.
        let asset = AVURLAsset(url: dest)
        let playable = (try? await asset.load(.isPlayable)) ?? false
        let secs = (try? await asset.load(.duration).seconds) ?? 0
        let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        guard playable, !audioTracks.isEmpty else {
            try? fm.removeItem(at: dest)
            throw NSError(domain: "Music", code: 1, userInfo: [NSLocalizedDescriptionKey: "Not a playable audio file"])
        }
        var title = source.deletingPathExtension().lastPathComponent
        var artist: String?
        if let items = try? await asset.load(.commonMetadata) {
            for item in items {
                if item.commonKey == .commonKeyTitle, let v = try? await item.load(.stringValue), !v.isEmpty { title = v }
                if item.commonKey == .commonKeyArtist, let v = try? await item.load(.stringValue), !v.isEmpty { artist = v }
            }
        }
        let trimmed = titleOverride?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty { title = trimmed }
        tracks.append(MusicTrack(id: id, title: title, artist: artist, fileName: stored,
                                 duration: secs.isFinite ? secs : 0, addedAt: Date()))
        persist()
        rebuildOrder()
        publishWidgetState()
    }

    /// Renames a saved song. Blank names are ignored; the audio file is untouched.
    func rename(_ id: UUID, to title: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let i = tracks.firstIndex(where: { $0.id == id }) else { return }
        tracks[i].title = String(clean.prefix(300))
        persist()
        if currentTrackID == id { updateNowPlaying(); updateNowPlayingProgress() }
        publishWidgetState()
    }

    /// Cuts a long silent ending off a saved song. Returns the seconds removed (0 if none).
    @discardableResult
    func removeSilentEnding(_ id: UUID) async throws -> Double {
        guard let track = tracks.first(where: { $0.id == id }) else { return 0 }
        let url = fileURL(for: track)
        guard let trimmed = try await AudioTrimmer.trimSilentEnding(url) else { return 0 }
        let wasCurrent = currentTrackID == id
        if wasCurrent { stop() }
        // Keep the original until the shorter copy is in place.
        let stored = "\(track.id.uuidString).m4a"
        let dest = musicDir.appendingPathComponent(stored)
        let backup = musicDir.appendingPathComponent(".\(track.id.uuidString).original")
        try? fm.removeItem(at: backup)
        try fm.moveItem(at: url, to: backup)
        do {
            try fm.moveItem(at: trimmed.url, to: dest)
        } catch {
            try? fm.moveItem(at: backup, to: url)
            try? fm.removeItem(at: trimmed.url)
            throw error
        }
        try? fm.removeItem(at: backup)
        let removed = track.duration - trimmed.duration
        guard let i = tracks.firstIndex(where: { $0.id == id }) else { return removed }
        tracks[i].fileName = stored
        tracks[i].duration = trimmed.duration
        persist()
        publishWidgetState()
        return max(0, removed)
    }

    /// Checks every song; returns how many were shortened.
    func removeSilentEndingsFromAll() async -> (fixed: Int, failed: Int) {
        var fixed = 0, failed = 0
        for track in tracks {
            do { if try await removeSilentEnding(track.id) > 0 { fixed += 1 } }
            catch { failed += 1 }
        }
        return (fixed, failed)
    }

    func delete(_ track: MusicTrack) {
        if currentTrackID == track.id { stop() }
        let url = fileURL(for: track)
        if fm.fileExists(atPath: url.path) {
            do { try fm.removeItem(at: url) }
            catch {
                errorMessage = "Couldn't remove \(track.title) from device storage: \(error.localizedDescription). The song remains in Songs so you can try again."
                return
            }
        }
        tracks.removeAll { $0.id == track.id }
        store.purge(trackID: track.id)
        commitPlaylists()
        persist()
        rebuildOrder()
        if UserDefaults.standard.string(forKey: "daydreamLastTrackID") == track.id.uuidString {
            UserDefaults.standard.removeObject(forKey: "daydreamLastTrackID")
        }
        publishWidgetState()
    }

    // MARK: Backup

    struct RestoreSummary: Equatable { var tracksAdded = 0; var tracksSkipped = 0; var playlistsAdded = 0; var playlistsUpdated = 0 }

    /// Adds backed-up songs that aren't already in the library, then merges playlists. Never deletes.
    /// `audioFile` returns the staged audio for a track ID; each file is checked for playability and moved in.
    func restore(tracks incoming: [MusicTrack], audioFile: (UUID) -> URL?, playlists incomingPlaylists: [MusicPlaylist],
                 shuffle: Bool?, repeatMode restoredRepeat: RepeatMode?) async -> RestoreSummary {
        var summary = RestoreSummary()
        let existing = Set(tracks.map(\.id))
        try? fm.createDirectory(at: musicDir, withIntermediateDirectories: true)
        for track in incoming {
            guard !existing.contains(track.id), !tracks.contains(where: { $0.id == track.id }),
                  let source = audioFile(track.id) else { summary.tracksSkipped += 1; continue }
            let ext = source.pathExtension
            let stored = ext.isEmpty ? track.id.uuidString : "\(track.id.uuidString).\(ext)"
            let dest = musicDir.appendingPathComponent(stored)
            guard !fm.fileExists(atPath: dest.path) else { summary.tracksSkipped += 1; continue }
            do { try fm.moveItem(at: source, to: dest) } catch { summary.tracksSkipped += 1; continue }
            let asset = AVURLAsset(url: dest)
            let playable = (try? await asset.load(.isPlayable)) ?? false
            let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
            guard playable, !audioTracks.isEmpty else {
                try? fm.removeItem(at: dest); summary.tracksSkipped += 1; continue
            }
            let title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
            tracks.append(MusicTrack(id: track.id, title: title.isEmpty ? "Untitled" : String(title.prefix(300)),
                                     artist: track.artist.map { String($0.prefix(300)) }, fileName: stored,
                                     duration: track.duration.isFinite && track.duration >= 0 ? track.duration : 0,
                                     addedAt: track.addedAt))
            summary.tracksAdded += 1
        }
        if summary.tracksAdded > 0 { persist() }
        let merged = store.merge(incomingPlaylists, knownTracks: Set(tracks.map(\.id)))
        summary.playlistsAdded = merged.added
        summary.playlistsUpdated = merged.updated
        if merged.added + merged.updated > 0 { commitPlaylists() }
        if let shuffle { shuffleEnabled = shuffle }
        if let restoredRepeat { repeatMode = restoredRepeat }
        rebuildOrder()
        publishWidgetState()
        return summary
    }

    /// Snapshot for backup export: tracks with an existing audio file, their files, playlists and settings.
    func backupSnapshot() -> (tracks: [(MusicTrack, URL)], playlists: [MusicPlaylist], shuffle: Bool, repeatMode: RepeatMode) {
        let files = tracks.compactMap { t -> (MusicTrack, URL)? in
            let url = fileURL(for: t)
            return fm.fileExists(atPath: url.path) ? (t, url) : nil
        }
        return (files, store.playlists, shuffleEnabled, repeatMode)
    }

    // MARK: Queue
    /// IDs of the active source (All Songs or a playlist), limited to tracks that exist.
    private var sourceIDs: [UUID] {
        let existing = Set(tracks.map(\.id))
        if let pid = activePlaylistID, let p = store.playlist(pid) { return p.trackIDs.filter { existing.contains($0) } }
        return tracks.map(\.id)
    }
    private func rebuildOrder() {
        if let pid = activePlaylistID, store.playlist(pid) == nil { activePlaylistID = nil }
        playQueue.rebuild(base: sourceIDs, shuffle: shuffleEnabled, current: currentTrackID)
    }

    // MARK: Playlists
    func tracks(in playlist: MusicPlaylist) -> [MusicTrack] {
        let byID = Dictionary(tracks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return playlist.trackIDs.compactMap { byID[$0] }
    }
    @discardableResult
    func createPlaylist(name: String, trackIDs: [UUID] = []) -> UUID {
        let p = store.create(name: name, trackIDs: trackIDs); commitPlaylists(); return p.id
    }
    func renamePlaylist(_ id: UUID, to name: String) { store.rename(id, to: name); commitPlaylists() }
    /// Deletes only the playlist; audio files and library tracks are untouched.
    func deletePlaylist(_ id: UUID) {
        store.delete(id)
        if activePlaylistID == id { activePlaylistID = nil }
        commitPlaylists()
    }
    func addTracks(_ ids: [UUID], to playlistID: UUID) { store.add(ids, to: playlistID); commitPlaylists() }
    func removeTracks(at offsets: IndexSet, from playlistID: UUID) { store.remove(at: offsets, from: playlistID); commitPlaylists() }
    func moveTracks(in playlistID: UUID, from: IndexSet, to: Int) { store.move(in: playlistID, from: from, to: to); commitPlaylists() }

    /// Start a playlist queue (honours shuffle). Optionally begin at a specific track.
    func play(playlist id: UUID, startingAt start: MusicTrack? = nil) {
        guard let p = store.playlist(id) else { return }
        let playable = Set(tracks(in: p).map(\.id))
        guard !playable.isEmpty else { errorMessage = "This playlist has no playable tracks."; return }
        activePlaylistID = id
        let startID = start.flatMap { playable.contains($0.id) ? $0.id : nil }
        let base = p.trackIDs.filter { playable.contains($0) }
        let first = startID ?? (shuffleEnabled ? base.randomElement()! : base[0])
        playQueue.rebuild(base: base, shuffle: shuffleEnabled, current: first)
        if let t = tracks.first(where: { $0.id == first }) { play(t, resetQueue: false) }
    }

    // MARK: Playback
    func play(_ track: MusicTrack, resetQueue: Bool = true) {
        let url = fileURL(for: track)
        guard fm.fileExists(atPath: url.path) else { errorMessage = "File for “\(track.title)” is missing."; return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { errorMessage = "Audio session error: \(error.localizedDescription)"; return }

        if let o = endObserver { NotificationCenter.default.removeObserver(o) }
        let item = AVPlayerItem(url: url)
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.trackEnded() }
        }
        currentTrackID = track.id
        UserDefaults.standard.set(track.id.uuidString, forKey: "daydreamLastTrackID")
        if resetQueue {
            // Direct tap on a track from All Songs.
            activePlaylistID = nil
            rebuildOrder()
        } else { playQueue.select(track.id) }
        currentTime = 0
        duration = track.duration
        player.replaceCurrentItem(with: item)
        player.play()
        isPlaying = true
        updateNowPlaying()
        publishWidgetState()
    }

    func playAll() {
        currentTrackID = nil
        activePlaylistID = nil
        rebuildOrder()
        guard let firstID = playQueue.order.first, let first = tracks.first(where: { $0.id == firstID }) else { return }
        play(first, resetQueue: false)
    }

    func togglePlayPause() {
        if currentTrackID == nil {
            if let saved = UserDefaults.standard.string(forKey: "daydreamLastTrackID"),
               let id = UUID(uuidString: saved), let track = tracks.first(where: { $0.id == id }) {
                play(track)
            } else { playAll() }
            return
        }
        isPlaying ? pause() : resume()
    }
    func resume() {
        guard currentTrackID != nil else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play(); isPlaying = true; updateNowPlayingProgress(); publishWidgetState()
    }
    func pause() { player.pause(); isPlaying = false; updateNowPlayingProgress(); publishWidgetState() }
    func stop() {
        player.pause(); player.replaceCurrentItem(with: nil)
        isPlaying = false; currentTrackID = nil; currentTime = 0; duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        publishWidgetState()
    }

    func seek(to seconds: Double) {
        // Show the new position right away instead of waiting for the seek to finish.
        currentTime = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.currentTime = seconds; self?.updateNowPlayingProgress() }
        }
    }

    func next() { advance(by: 1, wrap: true) }

    func previous() {
        if currentTime > 3 { seek(to: 0); return }
        advance(by: -1, wrap: true)
    }

    private func advance(by delta: Int, wrap: Bool) {
        let id = delta >= 0
            ? playQueue.advance(wrap: wrap, reshuffle: shuffleEnabled)
            : playQueue.back(wrap: wrap)
        if let id, let t = tracks.first(where: { $0.id == id }) { play(t, resetQueue: false) }
    }

    private func trackEnded() {
        guard let track = currentTrack else { return }
        switch repeatMode {
        case .one: play(track, resetQueue: false)
        case .all: advance(by: 1, wrap: true)
        case .off:
            if let i = playQueue.index, i + 1 < playQueue.order.count { advance(by: 1, wrap: false) }
            else { pause(); seek(to: 0) }
        }
    }

    // MARK: Now Playing / Remote
    private func updateNowPlaying() {
        guard let t = currentTrack else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyPlaybackDuration: t.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: 0,
            MPNowPlayingInfoPropertyPlaybackRate: 1.0
        ]
        if let a = t.artist { info[MPMediaItemPropertyArtist] = a }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
    private func updateNowPlayingProgress() {
        guard var info = MPNowPlayingInfoCenter.default().nowPlayingInfo else { return }
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func setupRemoteCommands() {
        guard !remoteConfigured else { return }
        remoteConfigured = true
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.currentTrackID == nil ? self?.playAll() : self?.resume() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.togglePlayPause() }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next() }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.previous() }; return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let p = e.positionTime
            Task { @MainActor in self?.seek(to: p) }
            return .success
        }
        c.changeShuffleModeCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangeShuffleModeCommandEvent else { return .commandFailed }
            let on = e.shuffleType != .off
            Task { @MainActor in self?.shuffleEnabled = on }
            return .success
        }
        c.changeRepeatModeCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangeRepeatModeCommandEvent else { return .commandFailed }
            let t = e.repeatType
            Task { @MainActor in self?.repeatMode = (t == .one ? .one : t == .all ? .all : .off) }
            return .success
        }
    }

    private func observeSession() {
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let opts = (n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map(AVAudioSession.InterruptionOptions.init(rawValue:))
            Task { @MainActor in
                if type == .began { self?.pause() }
                else if opts?.contains(.shouldResume) == true { self?.resume() }
            }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            guard let raw = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            Task { @MainActor in self?.pause() }   // headphones unplugged
        }
    }
}
