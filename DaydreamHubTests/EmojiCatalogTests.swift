import XCTest
@testable import DaydreamHub

final class EmojiCatalogTests: XCTestCase {
    func testUnicodeEmojiCatalogIncludesVariantsAndCategories() throws {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: "emoji-catalog", withExtension: "tsv"))
        let entries = EmojiCatalog.parse(try String(contentsOf: url, encoding: .utf8))
        XCTAssertGreaterThan(entries.count, 3_900)
        XCTAssertTrue(entries.contains { $0.emoji == "😀" && $0.category == "Smileys & Emotion" })
        XCTAssertTrue(entries.contains { $0.name.contains("flag:") && $0.category == "Flags" })
        XCTAssertTrue(entries.contains { $0.name.contains("medium skin tone") && $0.category == "People & Body" })
    }

    func testEmojiCatalogFiltersNewGlyphsBySupportedOSGeneration() {
        XCTAssertEqual(EmojiCatalog.maximumEmojiVersion(for: OperatingSystemVersion(majorVersion: 17, minorVersion: 0, patchVersion: 0)), 15.0)
        XCTAssertEqual(EmojiCatalog.maximumEmojiVersion(for: OperatingSystemVersion(majorVersion: 18, minorVersion: 4, patchVersion: 0)), 16.0)
        XCTAssertEqual(EmojiCatalog.maximumEmojiVersion(for: OperatingSystemVersion(majorVersion: 26, minorVersion: 4, patchVersion: 0)), 17.0)
        XCTAssertEqual(EmojiCatalog.maximumEmojiVersion(for: OperatingSystemVersion(majorVersion: 27, minorVersion: 2, patchVersion: 0)), 17.0)
    }

    func testParserSkipsInvalidRowsAndHeaders() {
        let result = EmojiCatalog.parse("# Unicode catalog\n😀\tgrinning face\tSmileys & Emotion\nnot a row\n")
        XCTAssertEqual(result, [EmojiCatalog.Entry(emoji: "😀", name: "grinning face", category: "Smileys & Emotion")])
    }

    private func e(_ emoji: String, _ name: String) -> EmojiCatalog.Entry {
        EmojiCatalog.Entry(emoji: emoji, name: name, category: "People & Body")
    }

    func testGroupsWavingHandSkinTones() {
        let input = [e("👋🏻", "waving hand: light skin tone"), e("👋", "waving hand"),
                     e("👋🏿", "waving hand: dark skin tone")]
        let groups = EmojiCatalog.groups(from: input)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].base.emoji, "👋")
        XCTAssertEqual(groups[0].variants.map(\.emoji), ["👋🏻", "👋🏿"])
    }

    func testGroupsHealthWorkerGendersAndTones() {
        let input = [e("🧑‍⚕️", "health worker"), e("🧑🏻‍⚕️", "health worker: light skin tone"),
                     e("👨‍⚕️", "man health worker"), e("👨🏽‍⚕️", "man health worker: medium skin tone"),
                     e("👩‍⚕️", "woman health worker"), e("👨", "man"), e("🧑", "person")]
        let groups = EmojiCatalog.groups(from: input)
        XCTAssertEqual(groups.count, 3)
        XCTAssertEqual(groups[0].base.name, "health worker")
        XCTAssertEqual(groups[0].variants.count, 4)
        XCTAssertEqual(groups[1].base.emoji, "👨")
    }

    func testGroupsCoupleWithHeartVariants() {
        let input = [e("💑", "couple with heart"), e("👩‍❤️‍👨", "couple with heart: woman, man"),
                     e("👨‍❤️‍👨", "couple with heart: man, man"),
                     e("💑🏻", "couple with heart: light skin tone"),
                     e("🧑🏻‍❤️‍🧑🏼", "couple with heart: person, person, light skin tone, medium-light skin tone"),
                     e("👩🏻‍❤️‍👨🏼", "couple with heart: woman, man, light skin tone, medium-light skin tone")]
        let groups = EmojiCatalog.groups(from: input)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].base.emoji, "💑")
        XCTAssertEqual(groups[0].variants.count, 5)
    }

    func testDistinctFlagsAndSymbolsStaySeparate() {
        let input = [e("🇨🇦", "flag: Canada"), e("🇺🇸", "flag: United States"),
                     e("🏳️", "white flag"), e("❤️", "red heart"), e("👪", "family")]
        let groups = EmojiCatalog.groups(from: input)
        XCTAssertEqual(groups.count, input.count)
        XCTAssertTrue(groups.allSatisfy { $0.variants.isEmpty })
    }

    func testGroupsPreserveEveryEntryOnce() {
        let input = [e("👋", "waving hand"), e("👋🏽", "waving hand: medium skin tone"),
                     e("🧑🏽‍⚕️", "health worker: medium skin tone"), e("🇨🇦", "flag: Canada")]
        let flat = EmojiCatalog.groups(from: input).flatMap(\.all)
        XCTAssertEqual(flat.count, input.count)
        XCTAssertEqual(Set(flat.map(\.emoji)), Set(input.map(\.emoji)))
    }
}
