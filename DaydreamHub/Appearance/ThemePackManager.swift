import Foundation
import ImageIO
import UIKit
import WidgetKit

/// App-side theme pack operations. Applying writes the existing Widget Studio and Keyboard keys,
/// so the keyboard extension and Music widget need no new settings to follow the pack.
@MainActor
final class ThemePackManager: ObservableObject {
    static let shared = ThemePackManager()

    @Published private(set) var custom: [ThemePack] = []
    @Published private(set) var activeID: String?
    @Published var lastError: String?

    var all: [ThemePack] { ThemePack.builtIns + custom }

    init() { reload() }

    func reload() {
        custom = ThemePackStore.loadCustom()
        activeID = ThemePackStore.defaults.string(forKey: ThemePackStore.activeIDKey)
            ?? UserDefaults.standard.string(forKey: "saved.\(ThemePackStore.activeIDKey)")
    }

    // MARK: Apply

    nonisolated static let widgetKeys = ["widgetBackgroundHex", "widgetTileHex", "widgetInkHex", "widgetBorderHex"]

    func apply(_ pack: ThemePack) {
        guard let pack = pack.sanitized() else { lastError = "This theme pack has an invalid color."; return }
        let shared = ThemePackStore.defaults
        let values: [(String, Any)] = [
            ("widgetBackgroundHex", pack.widgetBackground), ("widgetTileHex", pack.widgetTile),
            ("widgetInkHex", pack.widgetInk), ("widgetBorderHex", pack.widgetBorder)
        ]
        for (key, value) in values {
            shared.set(value, forKey: key)
            UserDefaults.standard.set(value, forKey: "savedWidget.\(key)")
        }
        let keyboard: [(String, Any)] = [
            ("keyboardTheme", "pack-\(pack.id)"), ("keyboardBackgroundHex", pack.keyboardBackground),
            ("keyboardKeyHex", pack.keyboardKey), ("keyboardInkHex", pack.keyboardInk),
            ("keyboardBackdrop", pack.keyboardBackdrop), ("keyboardFont", pack.keyboardFont)
        ]
        for (key, value) in keyboard {
            shared.set(value, forKey: key)
            UserDefaults.standard.set(value, forKey: "savedKeyboard.\(key)")
        }
        if let data = try? JSONEncoder().encode(pack) {
            shared.set(data, forKey: ThemePackStore.activeKey)
            UserDefaults.standard.set(data, forKey: "saved.\(ThemePackStore.activeKey)")
        }
        shared.set(pack.id, forKey: ThemePackStore.activeIDKey)
        UserDefaults.standard.set(pack.id, forKey: "saved.\(ThemePackStore.activeIDKey)")
        activeID = pack.id
        // Make sure the widget can still see the pack's photo after a container reset.
        if pack.illustration == .photo {
            restorePhotoToGroup(name: ThemePackStore.photoFileName(for: pack.id))
            restorePhotoToGroup(name: ThemePackStore.pixelFileName(for: pack.id))
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Custom packs

    static func newID() -> String { "custom-" + UUID().uuidString.lowercased() }

    /// Inserts or replaces a custom pack. Photo data (if given) is resized and stored locally.
    func save(_ pack: ThemePack, photo: Data? = nil) throws {
        guard var clean = pack.sanitized() else { throw ThemePackError.invalidColors }
        clean.builtIn = false
        if let photo { try storePhoto(photo, id: clean.id) }
        if clean.illustration == .photo, ThemePackStore.photoURL(for: clean.id) == nil {
            throw ThemePackError.photoMissing
        }
        if clean.illustration == .photo, clean.pixelate == true { try refreshPixel(for: clean) }
        var list = custom
        if let i = list.firstIndex(where: { $0.id == clean.id }) {
            list[i] = clean
        } else {
            guard list.count < ThemePackStore.maxCustomPacks else { throw ThemePackError.tooMany }
            list.append(clean)
        }
        persist(list)
        // Keep an applied pack's widgets in sync with its edits.
        if activeID == clean.id { apply(clean) }
    }

    func delete(_ pack: ThemePack) {
        guard !pack.builtIn else { return }
        persist(custom.filter { $0.id != pack.id })
        removePhoto(id: pack.id)
        if activeID == pack.id {
            ThemePackStore.defaults.removeObject(forKey: ThemePackStore.activeKey)
            ThemePackStore.defaults.removeObject(forKey: ThemePackStore.activeIDKey)
            UserDefaults.standard.removeObject(forKey: "saved.\(ThemePackStore.activeKey)")
            UserDefaults.standard.removeObject(forKey: "saved.\(ThemePackStore.activeIDKey)")
            activeID = nil
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Replaces the whole custom list (used by backup import after validation).
    func persist(_ list: [ThemePack]) {
        let data = try? JSONEncoder().encode(list)
        ThemePackStore.defaults.set(data, forKey: ThemePackStore.customKey)
        UserDefaults.standard.set(data, forKey: "saved.\(ThemePackStore.customKey)")
        custom = ThemePackStore.decodePacks(data)
    }

    // MARK: Photos

    enum ThemePackError: LocalizedError {
        case invalidColors, photoMissing, unreadablePhoto, tooMany, noStorage
        var errorDescription: String? {
            switch self {
            case .invalidColors: return "One of the colors isn't valid."
            case .photoMissing: return "Choose a photo for this pack, or pick a different illustration."
            case .unreadablePhoto: return "Choose a photo or image file that iOS can open."
            case .tooMany: return "You can keep up to \(ThemePackStore.maxCustomPacks) custom packs."
            case .noStorage: return "Couldn't access local storage for the photo."
            }
        }
    }

    /// Downsamples to 900 px and re-encodes as JPEG (strips metadata such as location).
    nonisolated static func preparePhoto(_ data: Data) throws -> Data {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: ThemePackStore.photoMaxPixels
              ] as CFDictionary),
              let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.8) else {
            throw ThemePackError.unreadablePhoto
        }
        return jpeg
    }

    func storePhoto(_ data: Data, id: String) throws {
        let jpeg = try Self.preparePhoto(data)
        guard let local = ThemePackStore.localDirectory else { throw ThemePackError.noStorage }
        try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
        let name = ThemePackStore.photoFileName(for: id)
        try jpeg.write(to: local.appendingPathComponent(name), options: .atomic)
        if let group = ThemePackStore.groupDirectory {
            try? jpeg.write(to: group.appendingPathComponent(name), options: .atomic)
        }
    }

    private func restorePhotoToGroup(name: String) {
        guard let group = ThemePackStore.groupDirectory?.appendingPathComponent(name),
              !FileManager.default.fileExists(atPath: group.path),
              let local = ThemePackStore.localDirectory?.appendingPathComponent(name),
              let data = try? Data(contentsOf: local) else { return }
        try? data.write(to: group, options: .atomic)
    }

    private func removePhoto(id: String) {
        for name in [ThemePackStore.photoFileName(for: id), ThemePackStore.pixelFileName(for: id)] {
            for dir in [ThemePackStore.groupDirectory, ThemePackStore.localDirectory].compactMap({ $0 }) {
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
            }
        }
    }

    /// Rebuilds the pixel-art version of a pack's photo from the saved original.
    func refreshPixel(for pack: ThemePack) throws {
        guard let original = photoData(id: pack.id) else { throw ThemePackError.photoMissing }
        let png = try ThemePixelizer.pixelate(original, pack: pack)
        guard let local = ThemePackStore.localDirectory else { throw ThemePackError.noStorage }
        try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
        let name = ThemePackStore.pixelFileName(for: pack.id)
        try png.write(to: local.appendingPathComponent(name), options: .atomic)
        if let group = ThemePackStore.groupDirectory {
            try? png.write(to: group.appendingPathComponent(name), options: .atomic)
        }
    }

    /// Photo bytes for backup export.
    func photoData(id: String) -> Data? {
        ThemePackStore.photoURL(for: id).flatMap { try? Data(contentsOf: $0) }
    }
}
