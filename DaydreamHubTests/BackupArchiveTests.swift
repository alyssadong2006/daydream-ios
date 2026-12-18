import XCTest
@testable import DaydreamHub

final class BackupArchiveTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("BackupArchiveTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func makeArchive(_ entries: [(String, Data)]) throws -> URL {
        let url = dir.appendingPathComponent("test.daydream")
        let writer = try BackupArchive.Writer(url: url)
        for (name, data) in entries { try writer.add(name, data: data) }
        try writer.finish()
        return url
    }

    func testRoundTripExtractsEntriesIncludingStreamedFiles() throws {
        let audio = dir.appendingPathComponent("song.m4a")
        let big = Data((0..<3_000_000).map { UInt8($0 % 251) })
        try big.write(to: audio)
        let id = UUID()
        let url = dir.appendingPathComponent("full.daydream")
        let writer = try BackupArchive.Writer(url: url)
        try writer.add("manifest.json", data: Data("{}".utf8))
        try writer.addFile("music/audio/\(id.uuidString).m4a", from: audio)
        try writer.finish()

        let out = dir.appendingPathComponent("out")
        let names = try BackupArchive.extract(url, into: out)
        XCTAssertEqual(names, ["manifest.json", "music/audio/\(id.uuidString).m4a"])
        XCTAssertEqual(try Data(contentsOf: out.appendingPathComponent(names[1])), big)
    }

    func testRejectsNonBackupFile() throws {
        let url = dir.appendingPathComponent("random.daydream")
        try Data("hello world, not a backup".utf8).write(to: url)
        XCTAssertThrowsError(try BackupArchive.extract(url, into: dir.appendingPathComponent("x"))) {
            XCTAssertEqual($0 as? BackupArchive.ArchiveError, .notABackup)
        }
    }

    func testRejectsTruncatedArchive() throws {
        let url = try makeArchive([("manifest.json", Data("{}".utf8)), ("birthdays.json", Data(repeating: 1, count: 500))])
        let data = try Data(contentsOf: url)
        try data.prefix(data.count - 100).write(to: url)
        XCTAssertThrowsError(try BackupArchive.extract(url, into: dir.appendingPathComponent("x"))) {
            XCTAssertEqual($0 as? BackupArchive.ArchiveError, .truncated)
        }
    }

    func testWriterRefusesUnknownOrTraversalNames() throws {
        let writer = try BackupArchive.Writer(url: dir.appendingPathComponent("w.daydream"))
        for bad in ["../evil.json", "music/audio/../../x", "music/audio/not-a-uuid.m4a", "themes/theme-pack-../x.jpg", "other.txt"] {
            XCTAssertThrowsError(try writer.add(bad, data: Data()), bad)
        }
    }

    func testReaderRejectsHandCraftedTraversalName() throws {
        // Build the bytes manually because the writer refuses bad names.
        var bytes = BackupArchive.magic
        bytes.append(contentsOf: [0, 0, 0, 1])
        let name = Data("../escape.json".utf8)
        bytes.append(contentsOf: [0, UInt8(name.count)]); bytes.append(name)
        bytes.append(contentsOf: [0, 0, 0, 0, 0, 0, 0, 2]); bytes.append(contentsOf: [123, 125])
        bytes.append(contentsOf: [0, 0])
        let url = dir.appendingPathComponent("evil.daydream")
        try bytes.write(to: url)
        XCTAssertThrowsError(try BackupArchive.extract(url, into: dir.appendingPathComponent("x")))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("escape.json").path))
    }

    func testRejectsDuplicateAndOversizedEntries() throws {
        var bytes = BackupArchive.magic
        bytes.append(contentsOf: [0, 0, 0, 1])
        let name = Data("manifest.json".utf8)
        bytes.append(contentsOf: [0, UInt8(name.count)]); bytes.append(name)
        bytes.append(contentsOf: [0, 0, 0, 0, 0x7F, 0, 0, 0])   // ~2 GB claimed manifest
        let url = dir.appendingPathComponent("big.daydream")
        try bytes.write(to: url)
        XCTAssertThrowsError(try BackupArchive.extract(url, into: dir.appendingPathComponent("x"))) {
            XCTAssertEqual($0 as? BackupArchive.ArchiveError, .tooLarge("manifest.json"))
        }
        let writer = try BackupArchive.Writer(url: dir.appendingPathComponent("dup.daydream"))
        try writer.add("manifest.json", data: Data())
        XCTAssertThrowsError(try writer.add("manifest.json", data: Data()))
    }

    func testRequiresManifestFirst() throws {
        let url = try makeArchive([("birthdays.json", Data("{}".utf8))])
        XCTAssertThrowsError(try BackupArchive.extract(url, into: dir.appendingPathComponent("x")))
    }

    func testAudioEntryNamesUseTrackIDAndSafeExtension() {
        let id = UUID()
        let track = MusicTrack(id: id, title: "A", artist: nil, fileName: "\(id.uuidString).MP3", duration: 1, addedAt: .now)
        XCTAssertEqual(BackupArchive.audioEntryName(for: track), "music/audio/\(id.uuidString).mp3")
        let odd = MusicTrack(id: id, title: "A", artist: nil, fileName: "weird.file.extension!!", duration: 1, addedAt: .now)
        XCTAssertEqual(BackupArchive.audioEntryName(for: odd), "music/audio/\(id.uuidString)")
        XCTAssertEqual(BackupArchive.audioTrackID(fromEntry: "music/audio/\(id.uuidString).m4a"), id)
    }

    func testSettingsSanitizersDropUnknownKeysAndBadValues() {
        let keyboard = DaydreamBackup.sanitizeKeyboard(BackupSettings(
            strings: ["keyboardBackgroundHex": "ff00aa", "keyboardKeyHex": "nothex", "keyboardBackdrop": "lava",
                      "keyboardFont": "pixel", "somethingElse": "x"],
            numbers: ["keyboardKeySize": 9]))
        XCTAssertEqual(keyboard.strings, ["keyboardBackgroundHex": "FF00AA", "keyboardFont": "pixel"])
        XCTAssertEqual(keyboard.numbers["keyboardKeySize"], 1.15)
        let widgets = DaydreamBackup.sanitizeWidgets(BackupSettings(strings: ["widgetInkHex": "123456", "widgetTileHex": "#12345"]))
        XCTAssertEqual(widgets.strings, ["widgetInkHex": "123456"])
    }

    @MainActor
    func testExportThenStageRoundTripsEverything() throws {
        let birthdayStore = BirthdayStore(fileURL: dir.appendingPathComponent("b.json"))
        birthdayStore.add(Birthday(id: UUID(), nickname: "Mochi", month: 3, day: 14, birthYear: nil))
        let audio = dir.appendingPathComponent("a.m4a")
        try Data(repeating: 7, count: 2048).write(to: audio)
        let track = MusicTrack(id: UUID(), title: "Song", artist: "Me", fileName: "a.m4a", duration: 3, addedAt: .now)
        var pack = ThemePack.starrySky
        pack.id = "custom-abc"; pack.builtIn = false; pack.name = "Night Walk"
        let input = DaydreamBackup.ExportInput(
            birthdaysJSON: try birthdayStore.exportBackupData(), birthdayCount: 1,
            tracks: [(track, audio)], includeAudio: true,
            playlists: [MusicPlaylist(name: "Faves", trackIDs: [track.id])],
            musicSettings: BackupMusicSettings(shuffle: true, repeatMode: .all),
            keyboard: BackupSettings(strings: ["keyboardFont": "serif"]),
            widgets: BackupSettings(strings: ["widgetInkHex": "112233"]),
            themes: BackupThemes(custom: [pack], activeID: pack.id),
            themePhotos: [], photos: BackupSettings(), keyboardPhoto: nil, keyboardFont: nil)
        let url = dir.appendingPathComponent("export.daydream")
        try DaydreamBackup.write(input, to: url)

        let staged = try DaydreamBackup.stage(url)
        defer { staged.discard() }
        XCTAssertEqual(staged.manifest.birthdays, 1)
        XCTAssertEqual(staged.tracks.map(\.id), [track.id])
        XCTAssertNotNil(staged.audioURL(for: track.id))
        XCTAssertEqual(staged.playlists.first?.trackIDs, [track.id])
        XCTAssertEqual(staged.musicSettings, BackupMusicSettings(shuffle: true, repeatMode: .all))
        XCTAssertEqual(staged.themes?.custom.map(\.name), ["Night Walk"])
        XCTAssertEqual(staged.keyboard?.strings["keyboardFont"], "serif")
        XCTAssertEqual(staged.widgets?.strings["widgetInkHex"], "112233")
    }

    /// Personal helper: packs a user-supplied picture into a restore file with one custom theme pack.
    /// Opt in with TEST_RUNNER_DAYDREAM_PACK_PHOTO=/path/to/image (and optional TEST_RUNNER_DAYDREAM_PACK_OUT).
    @MainActor
    func testMakePersonalThemeBackup() throws {
        let env = ProcessInfo.processInfo.environment
        guard let photoPath = env["DAYDREAM_PACK_PHOTO"] else { throw XCTSkip("set DAYDREAM_PACK_PHOTO") }
        let out = URL(fileURLWithPath: env["DAYDREAM_PACK_OUT"] ?? "/tmp/Daydream-MyTheme.daydream")
        let original = try Data(contentsOf: URL(fileURLWithPath: photoPath))
        var pack = ThemePack.danHeng
        pack.id = "custom-dan-heng-mine"; pack.builtIn = false
        pack.name = "Dan Heng · Jade Cloud (mine)"; pack.tagline = "With my picture"
        pack.illustration = .photo; pack.pixelate = false
        let input = DaydreamBackup.ExportInput(
            birthdaysJSON: try BirthdayBackup(birthdays: []).encoded(), birthdayCount: 0,
            tracks: [], includeAudio: false, playlists: [],
            musicSettings: BackupMusicSettings(shuffle: false, repeatMode: .off),
            keyboard: BackupSettings(strings: ["keyboardTheme": "pack-\(pack.id)"]), widgets: BackupSettings(),
            themes: BackupThemes(custom: [pack], activeID: pack.id),
            themePhotos: [(pack.id, try ThemePackManager.preparePhoto(original))],
            photos: BackupSettings(), keyboardPhoto: nil, keyboardFont: nil)
        try? FileManager.default.removeItem(at: out)
        try DaydreamBackup.write(input, to: out)
        let staged = try DaydreamBackup.stage(out)
        defer { staged.discard() }
        XCTAssertEqual(staged.themes?.custom.first?.id, pack.id)
        XCTAssertNotNil(staged.themePhoto(for: pack.id))
    }
}
