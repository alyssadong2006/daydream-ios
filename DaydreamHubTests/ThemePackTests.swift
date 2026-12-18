import XCTest
import SwiftUI
@testable import DaydreamHub

final class ThemePackTests: XCTestCase {
    func testBuiltInPacksAreValidAndUnique() {
        XCTAssertEqual(Set(ThemePack.builtIns.map(\.id)).count, 3)
        for pack in ThemePack.builtIns {
            XCTAssertEqual(pack.sanitized(), pack, pack.id)
            XCTAssertTrue(ThemePack.keyboardBackdrops.contains(pack.keyboardBackdrop))
            XCTAssertNotNil(ThemeArt.sprite(pack.illustration), pack.id)
        }
    }

    func testSanitizeRejectsBadColorsAndIDs() {
        var pack = ThemePack.flowery
        pack.widgetInk = "GGGGGG"
        XCTAssertNil(pack.sanitized())
        pack = ThemePack.flowery
        pack.id = "../escape"
        XCTAssertNil(pack.sanitized())
    }

    func testSanitizeFixesNameBackdropAndFont() throws {
        var pack = ThemePack.danHeng
        pack.name = "   "
        pack.keyboardBackdrop = "lava"
        pack.keyboardFont = "comic"
        pack.widgetTile = "abcdef"
        let clean = try XCTUnwrap(pack.sanitized())
        XCTAssertEqual(clean.name, "My Theme")
        XCTAssertEqual(clean.keyboardBackdrop, "solid")
        XCTAssertEqual(clean.keyboardFont, "rounded")
        XCTAssertEqual(clean.widgetTile, "ABCDEF")
    }

    func testDecodeDropsBuiltInsDuplicatesAndInvalidPacks() throws {
        var a = ThemePack.starrySky; a.id = "custom-a"; a.builtIn = false
        var bad = a; bad.id = "custom-b"; bad.widgetBorder = "zzz"
        let builtIn = ThemePack.flowery
        let data = try JSONEncoder().encode([a, a, bad, builtIn])
        XCTAssertEqual(ThemePackStore.decodePacks(data).map(\.id), ["custom-a"])
        XCTAssertEqual(ThemePackStore.decodePacks(Data("junk".utf8)), [])
    }

    func testIllustrationsHaveRectangularRowsAndOnlyKnownColors() {
        for illustration in [ThemeIllustration.jadeGuardian, .starrySky, .flowerGarden] {
            let sprite = ThemeArt.sprite(illustration)!
            let width = sprite.rows.first!.count
            XCTAssertTrue(sprite.rows.allSatisfy { $0.count == width }, "\(illustration)")
            let used = Set(sprite.rows.joined()).subtracting(["."])
            XCTAssertTrue(used.isSubset(of: Set(sprite.palette.keys)), "\(illustration) uses \(used.subtracting(Set(sprite.palette.keys)))")
            // At least a quarter of the canvas should be painted so it reads as a picture.
            let painted = sprite.rows.joined().filter { $0 != "." }.count
            XCTAssertGreaterThan(painted * 4, width * sprite.rows.count, "\(illustration)")
        }
    }

    func testPlaylistMergeIsAdditiveAndDropsUnknownTracks() {
        let a = UUID(), b = UUID(), c = UUID(), unknown = UUID()
        var store = PlaylistStore()
        let existing = store.create(name: "Faves", trackIDs: [a])
        let incoming = [MusicPlaylist(id: existing.id, name: "Renamed", trackIDs: [a, b, unknown]),
                        MusicPlaylist(name: "New", trackIDs: [c, c, unknown])]
        let result = store.merge(incoming, knownTracks: [a, b, c])
        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.updated, 1)
        XCTAssertEqual(store.playlist(existing.id)?.name, "Faves")
        XCTAssertEqual(store.playlist(existing.id)?.trackIDs, [a, b])
        XCTAssertEqual(store.playlists.last?.trackIDs, [c])
        // Re-merging the same backup changes nothing.
        XCTAssertEqual(store.merge(incoming, knownTracks: [a, b, c]).added, 0)
        XCTAssertEqual(store.playlists.count, 2)
    }

    /// Writes the illustrations to PNGs for visual review. Opt in with
    /// TEST_RUNNER_DAYDREAM_RENDER_ART=1 (xcodebuild passes it to the test process).
    @MainActor
    func testRenderIllustrationsForReview() throws {
        guard ProcessInfo.processInfo.environment["DAYDREAM_RENDER_ART"] == "1" else { throw XCTSkip("set DAYDREAM_RENDER_ART") }
        let out = URL(fileURLWithPath: "/tmp/daydream-art")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for pack in ThemePack.builtIns {
            let art = ImageRenderer(content: ThemeArt.sprite(pack.illustration)!.frame(width: 352, height: 368).background(Color(themeHex: pack.widgetTile)))
            art.scale = 1
            try XCTUnwrap(art.uiImage?.pngData()).write(to: out.appendingPathComponent("\(pack.id)-art.png"))
            let preview = ImageRenderer(content: ThemePackPreview(pack: pack).frame(width: 360).padding(10).background(.white))
            preview.scale = 2
            try XCTUnwrap(preview.uiImage?.pngData()).write(to: out.appendingPathComponent("\(pack.id)-preview.png"))
        }
        for (name, view) in [("screen-themes", AnyView(ThemePacksView())),
                             ("screen-backup", AnyView(BackupView(birthdays: BirthdayStore(fileURL: out.appendingPathComponent("b.json")), music: MusicLibrary.shared)))] {
            let r = ImageRenderer(content: view.frame(width: 393, height: 2400))
            r.scale = 1
            try XCTUnwrap(r.uiImage?.pngData()).write(to: out.appendingPathComponent("\(name).png"))
        }
        for (name, sprite) in [("palette", PixelArt.palette()), ("chest", PixelArt.chest())] {
            let r = ImageRenderer(content: sprite.frame(width: 208, height: 176).background(.white)); r.scale = 1
            try XCTUnwrap(r.uiImage?.pngData()).write(to: out.appendingPathComponent("\(name).png"))
        }
    }
}
