import Foundation
import WidgetKit

/// Contents of `manifest.json`.
struct BackupManifest: Codable, Equatable {
    var format = "daydream-backup"
    var version = 1
    var exportedAt: Date
    var appVersion: String
    var birthdays: Int
    var tracks: Int
    var includesAudio: Bool
    var playlists: Int
    var themePacks: Int
}

/// Plain key/value settings. Only allow-listed keys are exported or restored.
struct BackupSettings: Codable, Equatable {
    var strings: [String: String] = [:]
    var numbers: [String: Double] = [:]
}

struct BackupMusicSettings: Codable, Equatable {
    var shuffle: Bool
    var repeatMode: RepeatMode
}

struct BackupThemes: Codable, Equatable {
    var custom: [ThemePack]
    var activeID: String?
}

private struct PlaylistFile: Codable { var version: Int; var playlists: [MusicPlaylist] }

enum DaydreamBackup {
    enum BackupError: LocalizedError {
        case invalid(String), noSpace
        var errorDescription: String? {
            switch self {
            case .invalid(let what): return "The backup's \(what) couldn't be read."
            case .noSpace: return "There isn't enough free space on this iPhone for that."
            }
        }
    }

    // MARK: Allow-lists

    static let keyboardStringKeys = ["keyboardTheme", "keyboardBackgroundHex", "keyboardKeyHex", "keyboardInkHex",
                                     "keyboardBackdrop", "keyboardFont"]
    static let keyboardNumberKeys = ["keyboardKeySize"]
    static let widgetKeys = ThemePackManager.widgetKeys
    static let keyboardBackdrops = ["solid", "dots", "checker", "stars", "petals", "clouds", "photo"]
    static let keyboardFonts = ThemePack.keyboardFonts + ["custom"]

    /// Keeps only known keys with sane values.
    static func sanitizeKeyboard(_ s: BackupSettings) -> BackupSettings {
        var out = BackupSettings()
        for (key, value) in s.strings where keyboardStringKeys.contains(key) {
            switch key {
            case "keyboardBackgroundHex", "keyboardKeyHex", "keyboardInkHex":
                if ThemePack.isHex(value) { out.strings[key] = value.uppercased() }
            case "keyboardBackdrop": if keyboardBackdrops.contains(value) { out.strings[key] = value }
            case "keyboardFont": if keyboardFonts.contains(value) { out.strings[key] = value }
            default: if value.count <= 80 { out.strings[key] = value }
            }
        }
        if let size = s.numbers["keyboardKeySize"], size.isFinite { out.numbers["keyboardKeySize"] = min(max(size, 0.9), 1.15) }
        return out
    }

    static func sanitizeWidgets(_ s: BackupSettings) -> BackupSettings {
        var out = BackupSettings()
        for (key, value) in s.strings where widgetKeys.contains(key) && ThemePack.isHex(value) {
            out.strings[key] = value.uppercased()
        }
        return out
    }

    static func sanitizePhotos(_ s: BackupSettings) -> BackupSettings {
        var out = BackupSettings()
        if let id = s.strings["photoCleanupStartAssetID"], !id.isEmpty, id.count <= 300 { out.strings["photoCleanupStartAssetID"] = id }
        for key in ["photoCleanupStartDate", "photoCleanupStartAssetDate"] {
            if let t = s.numbers[key], t.isFinite, abs(t) < 10_000_000_000 { out.numbers[key] = t }
        }
        return out
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601; return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }()

    // MARK: Export

    struct ExportInput {
        var birthdaysJSON: Data
        var birthdayCount: Int
        var tracks: [(MusicTrack, URL)]
        var includeAudio: Bool
        var playlists: [MusicPlaylist]
        var musicSettings: BackupMusicSettings
        var keyboard: BackupSettings
        var widgets: BackupSettings
        var themes: BackupThemes
        var themePhotos: [(id: String, data: Data)]
        var photos: BackupSettings
        var keyboardPhoto: URL?
        var keyboardFont: URL?
    }

    @MainActor
    static func gatherInput(birthdays: BirthdayStore, music: MusicLibrary, themes: ThemePackManager,
                            includeAudio: Bool) throws -> ExportInput {
        let shared = UserDefaults(suiteName: DaydreamAppGroup.identifier) ?? .standard
        func string(_ key: String, mirror: String) -> String? {
            shared.string(forKey: key) ?? UserDefaults.standard.string(forKey: "\(mirror).\(key)")
        }
        var keyboard = BackupSettings()
        for key in keyboardStringKeys { keyboard.strings[key] = string(key, mirror: "savedKeyboard") }
        let size = shared.double(forKey: "keyboardKeySize")
        if size > 0 { keyboard.numbers["keyboardKeySize"] = size }
        var widgets = BackupSettings()
        for key in widgetKeys { widgets.strings[key] = string(key, mirror: "savedWidget") }

        var photos = BackupSettings()
        let std = UserDefaults.standard
        photos.strings["photoCleanupStartAssetID"] = std.string(forKey: "photoCleanupStartAssetID")
        for key in ["photoCleanupStartDate", "photoCleanupStartAssetDate"] {
            if let d = std.object(forKey: key) as? Date { photos.numbers[key] = d.timeIntervalSince1970 }
        }

        let snapshot = music.backupSnapshot()
        let photoPacks = themes.custom.filter { $0.illustration == .photo }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        func firstExisting(_ urls: [URL?]) -> URL? {
            urls.compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0.path) }
        }
        let fontFile = shared.string(forKey: KeyboardFontStore.fileKey).flatMap { KeyboardFontStore.allowedFiles.contains($0) ? $0 : nil }
        return ExportInput(
            birthdaysJSON: try birthdays.exportBackupData(), birthdayCount: birthdays.birthdays.count,
            tracks: snapshot.tracks, includeAudio: includeAudio, playlists: snapshot.playlists,
            musicSettings: BackupMusicSettings(shuffle: snapshot.shuffle, repeatMode: snapshot.repeatMode),
            keyboard: sanitizeKeyboard(keyboard), widgets: sanitizeWidgets(widgets),
            themes: BackupThemes(custom: themes.custom, activeID: themes.activeID),
            themePhotos: photoPacks.compactMap { p in themes.photoData(id: p.id).map { (p.id, $0) } },
            photos: sanitizePhotos(photos),
            keyboardPhoto: firstExisting([support?.appendingPathComponent(KeyboardPhotoStore.fileName), KeyboardPhotoStore.url]),
            keyboardFont: fontFile.flatMap { firstExisting([KeyboardFontStore.groupDirectory?.appendingPathComponent($0),
                                                           support?.appendingPathComponent($0)]) })
    }

    /// Writes the archive to a temporary file. Run off the main thread; large audio is streamed.
    static func write(_ input: ExportInput, to url: URL, now: Date = Date()) throws {
        let audio = input.includeAudio ? input.tracks : []
        let manifest = BackupManifest(
            exportedAt: now,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?",
            birthdays: input.birthdayCount, tracks: audio.count, includesAudio: input.includeAudio,
            playlists: input.playlists.count, themePacks: input.themes.custom.count)
        let writer = try BackupArchive.Writer(url: url)
        try writer.add("manifest.json", data: encoder.encode(manifest))
        try writer.add("birthdays.json", data: input.birthdaysJSON)
        try writer.add("music/library.json", data: encoder.encode(audio.map(\.0)))
        try writer.add("music/playlists.json", data: encoder.encode(PlaylistFile(version: 1, playlists: input.playlists)))
        try writer.add("music/settings.json", data: encoder.encode(input.musicSettings))
        try writer.add("settings/keyboard.json", data: encoder.encode(input.keyboard))
        try writer.add("settings/widgets.json", data: encoder.encode(input.widgets))
        try writer.add("settings/themes.json", data: encoder.encode(input.themes))
        try writer.add("settings/photos.json", data: encoder.encode(input.photos))
        for (id, data) in input.themePhotos where BackupArchive.limit(for: "themes/theme-pack-\(id).jpg") != nil {
            try writer.add("themes/theme-pack-\(id).jpg", data: data)
        }
        if let photo = input.keyboardPhoto { try writer.addFile("files/keyboard-background.jpg", from: photo) }
        if let font = input.keyboardFont {
            try writer.addFile("files/keyboard-custom.\(font.pathExtension.lowercased() == "otf" ? "otf" : "ttf")", from: font)
        }
        for (track, file) in audio {
            try autoreleasepool { try writer.addFile(BackupArchive.audioEntryName(for: track), from: file) }
        }
        try writer.finish()
    }

    static func exportFileName(_ date: Date = Date()) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        return "Daydream-Backup-\(f.string(from: date)).\(BackupArchive.fileExtension)"
    }

    // MARK: Import

    /// A validated, extracted backup waiting for the user's confirmation.
    struct Staged {
        let directory: URL
        let manifest: BackupManifest
        let birthdaysJSON: Data?
        let tracks: [MusicTrack]
        let playlists: [MusicPlaylist]
        let musicSettings: BackupMusicSettings?
        let keyboard: BackupSettings?
        let widgets: BackupSettings?
        let themes: BackupThemes?
        let photos: BackupSettings?
        let hasKeyboardPhoto: Bool
        let keyboardFontFile: URL?

        var content: URL { directory.appendingPathComponent("content", isDirectory: true) }

        func audioURL(for id: UUID) -> URL? {
            let dir = content.appendingPathComponent("music/audio")
            let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
            return files.first { BackupArchive.audioTrackID(fromEntry: "music/audio/\($0)") == id }
                .map { dir.appendingPathComponent($0) }
        }

        func themePhoto(for id: String) -> URL? {
            let url = content.appendingPathComponent("themes/theme-pack-\(id).jpg")
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }

        func discard() { try? FileManager.default.removeItem(at: directory) }
    }

    static func stagingRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("DaydreamRestore", isDirectory: true)
    }

    /// Copies, validates and extracts the chosen file. Nothing in the app changes here.
    static func stage(_ source: URL) throws -> Staged {
        let fm = FileManager.default
        let dir = stagingRoot().appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            if let size = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize),
               let free = try? URL(fileURLWithPath: NSTemporaryDirectory())
                .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
               Int64(size) > free {
                throw BackupError.noSpace
            }
            try BackupArchive.extract(source, into: dir.appendingPathComponent("content", isDirectory: true))
            return try load(dir)
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
    }

    private static func load(_ root: URL) throws -> Staged {
        let dir = root.appendingPathComponent("content", isDirectory: true)
        func data(_ name: String) -> Data? { try? Data(contentsOf: dir.appendingPathComponent(name)) }
        func decode<T: Decodable>(_ type: T.Type, _ name: String, _ what: String) throws -> T? {
            guard let d = data(name) else { return nil }
            do { return try decoder.decode(T.self, from: d) } catch { throw BackupError.invalid(what) }
        }
        guard let manifest = try decode(BackupManifest.self, "manifest.json", "summary"),
              manifest.format == "daydream-backup" else { throw BackupArchive.ArchiveError.notABackup }
        guard manifest.version == 1 else { throw BackupArchive.ArchiveError.unsupportedVersion(UInt32(clamping: manifest.version)) }
        let birthdays = data("birthdays.json")
        if let birthdays { _ = try BirthdayBackup.decode(birthdays) }  // reject bad birthdays before any change
        let tracks = try decode([MusicTrack].self, "music/library.json", "song list") ?? []
        var ids = Set<UUID>()
        guard tracks.count <= 50_000, tracks.allSatisfy({ ids.insert($0.id).inserted }) else { throw BackupError.invalid("song list") }
        let playlists = try decode(PlaylistFile.self, "music/playlists.json", "playlists")?.playlists ?? []
        guard playlists.count <= 1_000 else { throw BackupError.invalid("playlists") }
        var themes = try decode(BackupThemes.self, "settings/themes.json", "theme packs")
        if let t = themes {
            var seen = Set<String>()
            let custom = t.custom.compactMap { $0.sanitized() }.filter { !$0.builtIn && seen.insert($0.id).inserted }
            themes = BackupThemes(custom: Array(custom.prefix(ThemePackStore.maxCustomPacks)), activeID: t.activeID)
        }
        let fontName = ["files/keyboard-custom.ttf", "files/keyboard-custom.otf"].first { data($0) != nil }
        return Staged(
            directory: root, manifest: manifest, birthdaysJSON: birthdays, tracks: tracks, playlists: playlists,
            musicSettings: try decode(BackupMusicSettings.self, "music/settings.json", "music settings"),
            keyboard: try decode(BackupSettings.self, "settings/keyboard.json", "keyboard settings").map(sanitizeKeyboard),
            widgets: try decode(BackupSettings.self, "settings/widgets.json", "widget colors").map(sanitizeWidgets),
            themes: themes,
            photos: try decode(BackupSettings.self, "settings/photos.json", "photo settings").map(sanitizePhotos),
            hasKeyboardPhoto: FileManager.default.fileExists(atPath: dir.appendingPathComponent("files/keyboard-background.jpg").path),
            keyboardFontFile: fontName.map { dir.appendingPathComponent($0) })
    }

    struct RestoreReport {
        var lines: [String] = []
        var problems: [String] = []
    }

    /// Merges a staged backup into this iPhone. Additive for birthdays, music and theme packs;
    /// replaces keyboard, widget and photo starting-point settings. Always removes the staging folder.
    @MainActor
    static func restore(_ staged: Staged, birthdays: BirthdayStore, music: MusicLibrary,
                        themes: ThemePackManager) async -> RestoreReport {
        defer { staged.discard() }
        var report = RestoreReport()
        let content = staged.content
        let shared = UserDefaults(suiteName: DaydreamAppGroup.identifier) ?? .standard

        if let data = staged.birthdaysJSON {
            do { report.lines.append("Birthdays: " + (try birthdays.importBackup(data)).message) }
            catch { report.problems.append("Birthdays: \(error.localizedDescription)") }
        }

        let m = await music.restore(tracks: staged.tracks, audioFile: staged.audioURL(for:), playlists: staged.playlists,
                                    shuffle: staged.musicSettings?.shuffle, repeatMode: staged.musicSettings?.repeatMode)
        report.lines.append("Music: added \(m.tracksAdded) songs (\(m.tracksSkipped) already here or unavailable), \(m.playlistsAdded) new playlists, \(m.playlistsUpdated) playlists updated.")

        if let themesBackup = staged.themes {
            var list = themes.custom
            var restored = 0
            for pack in themesBackup.custom {
                if let photo = staged.themePhoto(for: pack.id), let data = try? Data(contentsOf: photo) {
                    do { try themes.storePhoto(data, id: pack.id) } catch { report.problems.append("Photo for \(pack.name) couldn't be restored.") }
                }
                if let i = list.firstIndex(where: { $0.id == pack.id }) { list[i] = pack; restored += 1 }
                else if list.count < ThemePackStore.maxCustomPacks { list.append(pack); restored += 1 }
            }
            themes.persist(list)
            for pack in themes.custom where pack.illustration == .photo && pack.pixelate == true {
                try? themes.refreshPixel(for: pack)
            }
            report.lines.append("Theme packs: restored \(restored).")
        }

        // Font first: importing it sets keyboardFont to custom; the saved choice below wins afterwards.
        if let font = staged.keyboardFontFile {
            do { _ = try KeyboardFontStore.importFont(from: font) }
            catch { report.problems.append("Keyboard font: \(error.localizedDescription)") }
        }
        if staged.hasKeyboardPhoto, let data = try? Data(contentsOf: content.appendingPathComponent("files/keyboard-background.jpg")) {
            do { _ = try KeyboardPhotoStore.save(data) }
            catch { report.problems.append("Keyboard photo: \(error.localizedDescription)") }
        }
        if let keyboard = staged.keyboard {
            for (key, value) in keyboard.strings {
                shared.set(value, forKey: key); UserDefaults.standard.set(value, forKey: "savedKeyboard.\(key)")
            }
            for (key, value) in keyboard.numbers {
                shared.set(value, forKey: key); UserDefaults.standard.set(value, forKey: "savedKeyboard.\(key)")
            }
            report.lines.append("Keyboard look restored.")
        }
        if let widgets = staged.widgets, !widgets.strings.isEmpty {
            for (key, value) in widgets.strings {
                shared.set(value, forKey: key); UserDefaults.standard.set(value, forKey: "savedWidget.\(key)")
            }
            report.lines.append("Widget Studio colors restored.")
        }
        // Re-apply the backed-up active pack last so it doesn't overwrite a newer theme silently
        // unless it was what the backup used.
        if let activeID = staged.themes?.activeID,
           let pack = (ThemePack.builtIns + themes.custom).first(where: { $0.id == activeID }),
           staged.keyboard == nil || staged.keyboard?.strings["keyboardTheme"] == "pack-\(activeID)" {
            themes.apply(pack)
            report.lines.append("Applied theme pack: \(pack.name).")
        }
        if let photos = staged.photos, !photos.strings.isEmpty || !photos.numbers.isEmpty {
            let std = UserDefaults.standard
            std.set(photos.strings["photoCleanupStartAssetID"], forKey: "photoCleanupStartAssetID")
            for key in ["photoCleanupStartDate", "photoCleanupStartAssetDate"] {
                std.set(photos.numbers[key].map { Date(timeIntervalSince1970: $0) }, forKey: key)
            }
            report.lines.append("Photos starting point restored.")
        }
        WidgetCenter.shared.reloadAllTimelines()
        return report
    }
}
