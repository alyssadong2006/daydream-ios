import Foundation

/// Illustrations drawn in code (see ThemeArt.swift), or the pack's own photo.
enum ThemeIllustration: String, Codable, CaseIterable, Identifiable {
    // Raw value kept so packs saved by earlier builds still decode.
    case jadeCloud = "jadeGuardian"
    case starrySky, flowerGarden, photo, none
    var id: String { rawValue }
    var label: String {
        switch self {
        case .jadeCloud: return "Jade Cloud Emblem"
        case .starrySky: return "Sleepy Moon"
        case .flowerGarden: return "Flower Basket"
        case .photo: return "My own photo"
        case .none: return "No illustration"
        }
    }
}

/// Widget background motif for a theme pack.
enum ThemeMotif: String, Codable, CaseIterable, Identifiable {
    case jadeClouds, starfield, petals, stars, checker, confetti, plain
    var id: String { rawValue }
    var label: String {
        switch self {
        case .jadeClouds: return "Jade Clouds"
        case .starfield: return "Starfield"
        case .petals: return "Falling Petals"
        case .stars: return "Stars & Clouds"
        case .checker: return "Pixel Checks"
        case .confetti: return "Confetti"
        case .plain: return "Plain"
        }
    }
}

/// A coordinated look for widgets and the keyboard. Colors are 6-digit RGB hex without "#".
struct ThemePack: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var tagline: String = ""
    var builtIn: Bool = false

    var widgetBackground: String
    var widgetTile: String
    var widgetInk: String
    var widgetBorder: String
    var widgetMotif: ThemeMotif
    var illustration: ThemeIllustration
    /// When the illustration is the user's photo, show it converted to pixel art.
    var pixelate: Bool? = nil

    var keyboardBackground: String
    var keyboardKey: String
    var keyboardInk: String
    /// solid, dots, checker, stars, petals, clouds (photo is chosen separately in Keyboard).
    var keyboardBackdrop: String
    var keyboardFont: String

    static let keyboardBackdrops = ["solid", "dots", "checker", "stars", "petals", "clouds"]
    static let keyboardFonts = ["rounded", "serif", "monospaced", "pixel", "handwritten", "typewriter"]
    static let maxNameLength = 40

    static func isHex(_ s: String) -> Bool {
        s.count == 6 && s.allSatisfy { $0.isHexDigit }
    }

    /// Normalizes untrusted values (imports, older saves). Returns nil if a color is unusable.
    func sanitized() -> ThemePack? {
        let colors = [widgetBackground, widgetTile, widgetInk, widgetBorder, keyboardBackground, keyboardKey, keyboardInk]
        guard colors.allSatisfy(Self.isHex), !id.isEmpty, id.count <= 64,
              id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { return nil }
        var copy = self
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.name = trimmed.isEmpty ? "My Theme" : String(trimmed.prefix(Self.maxNameLength))
        copy.tagline = String(tagline.prefix(80))
        if !Self.keyboardBackdrops.contains(copy.keyboardBackdrop) { copy.keyboardBackdrop = "solid" }
        if !Self.keyboardFonts.contains(copy.keyboardFont) { copy.keyboardFont = "rounded" }
        copy.widgetBackground = widgetBackground.uppercased()
        copy.widgetTile = widgetTile.uppercased()
        copy.widgetInk = widgetInk.uppercased()
        copy.widgetBorder = widgetBorder.uppercased()
        copy.keyboardBackground = keyboardBackground.uppercased()
        copy.keyboardKey = keyboardKey.uppercased()
        copy.keyboardInk = keyboardInk.uppercased()
        return copy
    }

    // MARK: Built-in packs

    /// Unofficial fan color theme. It ships with an original emblem; users can add their own picture.
    static let danHeng = ThemePack(
        id: "dan-heng", name: "Dan Heng · Jade Cloud",
        tagline: "Fan theme in jade and teal. Add your own picture to make it his.",
        builtIn: true,
        widgetBackground: "DCEFEA", widgetTile: "A9D8CC", widgetInk: "173F45", widgetBorder: "2F6F6A",
        widgetMotif: .jadeClouds, illustration: .jadeCloud,
        keyboardBackground: "1E3F44", keyboardKey: "2E5C5E", keyboardInk: "E9FBF5",
        keyboardBackdrop: "clouds", keyboardFont: "serif")

    static let starrySky = ThemePack(
        id: "starry-sky", name: "Starry Sky",
        tagline: "A sleepy moon, twinkling stars and a shooting star",
        builtIn: true,
        widgetBackground: "1D2149", widgetTile: "323A78", widgetInk: "FFF4D2", widgetBorder: "F4C96B",
        widgetMotif: .starfield, illustration: .starrySky,
        keyboardBackground: "171A3A", keyboardKey: "2C3368", keyboardInk: "FFF4D2",
        keyboardBackdrop: "stars", keyboardFont: "pixel")

    static let flowery = ThemePack(
        id: "flowery", name: "Flower Garden",
        tagline: "Tulips, daisies and petals drifting by",
        builtIn: true,
        widgetBackground: "FFF1F4", widgetTile: "FFD3DF", widgetInk: "5B3550", widgetBorder: "DB7F9C",
        widgetMotif: .petals, illustration: .flowerGarden,
        keyboardBackground: "FFE6EE", keyboardKey: "FFFFFF", keyboardInk: "6E3A55",
        keyboardBackdrop: "petals", keyboardFont: "handwritten")

    static let builtIns = [danHeng, starrySky, flowery]
}

/// Shared storage. The app writes; widgets and the keyboard only read the App Group copy.
enum ThemePackStore {
    static let customKey = "themePacksCustom"
    static let activeKey = "themePackActive"       // JSON snapshot of the applied pack
    static let activeIDKey = "themePackActiveID"
    static let maxCustomPacks = 50
    static let photoMaxPixels: CGFloat = 900

    static var defaults: UserDefaults { UserDefaults(suiteName: DaydreamAppGroup.identifier) ?? .standard }

    static func photoFileName(for id: String) -> String { "theme-pack-\(id).jpg" }
    static func pixelFileName(for id: String) -> String { "theme-pack-\(id)-pixel.png" }

    static var groupDirectory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: DaydreamAppGroup.identifier)
    }

    /// App-private mirror so photos survive a replaced App Group container.
    static var localDirectory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ThemePacks", isDirectory: true)
    }

    static func photoURL(for id: String, pixel: Bool = false) -> URL? {
        let name = pixel ? pixelFileName(for: id) : photoFileName(for: id)
        if let group = groupDirectory?.appendingPathComponent(name),
           FileManager.default.fileExists(atPath: group.path) { return group }
        if let local = localDirectory?.appendingPathComponent(name),
           FileManager.default.fileExists(atPath: local.path) { return local }
        return nil
    }

    static func decodePacks(_ data: Data?) -> [ThemePack] {
        guard let data, let packs = try? JSONDecoder().decode([ThemePack].self, from: data) else { return [] }
        var seen = Set<String>()
        return packs.compactMap { $0.sanitized() }
            .filter { !$0.builtIn && seen.insert($0.id).inserted }
            .prefix(maxCustomPacks).map { $0 }
    }

    static func loadCustom() -> [ThemePack] {
        decodePacks(defaults.data(forKey: customKey) ?? UserDefaults.standard.data(forKey: "saved.\(customKey)"))
    }

    static func active() -> ThemePack? {
        guard let data = defaults.data(forKey: activeKey) ?? UserDefaults.standard.data(forKey: "saved.\(activeKey)"),
              let pack = try? JSONDecoder().decode(ThemePack.self, from: data) else { return nil }
        return pack.sanitized()
    }
}
