import SwiftUI
import UIKit
import CoreText
import CoreGraphics
import UniformTypeIdentifiers

/// Custom keyboard font storage shared with the keyboard extension through the App Group.
/// Local only: no network access. Files come solely from the user's fileImporter selection.
enum KeyboardFontStore {
    static let suiteName = "group.com.alyssa.DaydreamHub"
    static let fontKey = "keyboardFont"
    static let fileKey = "keyboardCustomFontFile"
    static let nameKey = "keyboardCustomFontName"
    static let maxBytes = 5 * 1024 * 1024
    static let allowedFiles = ["keyboard-custom.ttf", "keyboard-custom.otf"]

    /// Built-in choices: id, label, PostScript name of an iOS system font (nil = system design).
    static let builtIn: [(id: String, label: String)] = [
        ("rounded", "Round"), ("serif", "Serif"), ("monospaced", "Mono"), ("pixel", "Pixel"),
        ("handwritten", "Handwritten"), ("typewriter", "Typewriter")
    ]
    static let handwrittenName = "Noteworthy-Light"
    static let typewriterName = "AmericanTypewriter"

    enum FontError: LocalizedError {
        case noContainer, tooLarge, empty, notOTFTTF, invalidFont, registrationFailed(String)
        case writeFailed(String), missingFile, corruptFile
        var errorDescription: String? {
            switch self {
            case .noContainer:
                return "The shared App Group container isn't available, so the keyboard can't see a custom font. Install a build signed with the App Group capability (group.com.alyssa.DaydreamHub), then try again. Your keyboard font was not changed."
            case .tooLarge: return "That font file is larger than 5 MB. Choose a smaller .ttf or .otf file."
            case .empty: return "That file is empty."
            case .notOTFTTF: return "Only .ttf and .otf font files are supported (not .ttc, .woff or other formats)."
            case .invalidFont: return "iOS couldn't read a usable font with a name from that file."
            case .registrationFailed(let m): return "iOS couldn't load that font: \(m)"
            case .writeFailed(let m): return "Couldn't save the font to the shared container: \(m)"
            case .missingFile: return "The custom font file is missing from the shared container and no local backup was found. Choose the font again or reset to a built-in font."
            case .corruptFile: return "The saved custom font file is damaged and no valid backup was found. Choose the font again or reset to a built-in font."
            }
        }
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: suiteName) ?? .standard }

    static var groupDirectory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: suiteName)
    }

    private static var backupDirectory: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return base
    }

    private static var registeredURL: URL?
    private static var registeredName: String?

    // MARK: Validation

    private static func extensionFor(magic data: Data) -> String? {
        guard data.count >= 4 else { return nil }
        let b = [UInt8](data.prefix(4))
        if b == [0x00, 0x01, 0x00, 0x00] || b == [0x74, 0x72, 0x75, 0x65] { return "ttf" } // 1.0 or 'true'
        if b == [0x4F, 0x54, 0x54, 0x4F] { return "otf" } // 'OTTO'
        return nil
    }

    /// Returns (extension, PostScript name) for valid OTF/TTF data.
    static func validate(_ data: Data) throws -> (ext: String, name: String) {
        guard !data.isEmpty else { throw FontError.empty }
        guard data.count <= maxBytes else { throw FontError.tooLarge }
        guard let ext = extensionFor(magic: data) else { throw FontError.notOTFTTF }
        guard let provider = CGDataProvider(data: data as CFData),
              let cg = CGFont(provider),
              let ps = cg.postScriptName as String?, !ps.isEmpty else { throw FontError.invalidFont }
        return (ext, ps)
    }

    /// Validates that a file on disk would parse as a font, without registering it.
    private static func descriptorsOK(_ url: URL) -> Bool {
        let d = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
        return !(d ?? []).isEmpty
    }

    // MARK: Registration

    /// Registers the file for this process (idempotent) and confirms UIFont(name:) resolves.
    @discardableResult
    static func register(_ url: URL, expectedName: String) throws -> String {
        if registeredURL == url, registeredName == expectedName, UIFont(name: expectedName, size: 12) != nil {
            return expectedName
        }
        if let old = registeredURL {
            CTFontManagerUnregisterFontsForURL(old as CFURL, .process, nil)
            registeredURL = nil; registeredName = nil
        }
        var error: Unmanaged<CFError>?
        let ok = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
        if !ok {
            let cfError = error?.takeRetainedValue()
            // 105 = kCTFontManagerErrorAlreadyRegistered: fine if it resolves.
            let code = cfError.map { CFErrorGetCode($0) } ?? 0
            if code != 105 {
                throw FontError.registrationFailed(cfError.map { CFErrorCopyDescription($0) as String } ?? "unknown error")
            }
        }
        guard UIFont(name: expectedName, size: 12) != nil else {
            CTFontManagerUnregisterFontsForURL(url as CFURL, .process, nil)
            throw FontError.registrationFailed("font name \(expectedName) did not resolve")
        }
        registeredURL = url; registeredName = expectedName
        return expectedName
    }

    // MARK: Import / recover / reset

    /// Validates, copies atomically to the App Group and local backup, registers, then records keys.
    /// Sets keyboardFont = custom only after everything succeeded.
    static func importFont(from url: URL) throws -> String {
        guard let dir = groupDirectory else { throw FontError.noContainer }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > maxBytes { throw FontError.tooLarge }
        let data = try Data(contentsOf: url)
        let (ext, name) = try validate(data)
        let fileName = "keyboard-custom.\(ext)"
        let dest = dir.appendingPathComponent(fileName)

        // Stage and check it parses before touching the existing font.
        let staging = dir.appendingPathComponent(".staging-\(UUID().uuidString).\(ext)")
        defer { try? FileManager.default.removeItem(at: staging) }
        do { try data.write(to: staging, options: .atomic) } catch { throw FontError.writeFailed(error.localizedDescription) }
        guard descriptorsOK(staging) else { throw FontError.invalidFont }

        let previous = currentFileName().flatMap { try? Data(contentsOf: dir.appendingPathComponent($0)) }
        let previousFile = currentFileName()
        if let old = registeredURL {
            CTFontManagerUnregisterFontsForURL(old as CFURL, .process, nil)
            registeredURL = nil; registeredName = nil
        }
        do {
            for other in allowedFiles where other != fileName {
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(other))
            }
            do { try data.write(to: dest, options: .atomic) } catch { throw FontError.writeFailed(error.localizedDescription) }
            try register(dest, expectedName: name)
        } catch {
            // Roll back to the previous font if there was one.
            try? FileManager.default.removeItem(at: dest)
            if let previous, let previousFile, let pn = defaults.string(forKey: nameKey) {
                let prevURL = dir.appendingPathComponent(previousFile)
                try? previous.write(to: prevURL, options: .atomic)
                _ = try? register(prevURL, expectedName: pn)
            }
            throw error
        }
        if let backupDir = backupDirectory {
            try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
            for other in allowedFiles { try? FileManager.default.removeItem(at: backupDir.appendingPathComponent(other)) }
            try? data.write(to: backupDir.appendingPathComponent(fileName), options: .atomic)
        }
        let d = defaults
        d.set(fileName, forKey: fileKey)
        d.set(name, forKey: nameKey)
        d.set("custom", forKey: fontKey)
        return name
    }

    private static func currentFileName() -> String? {
        guard let f = defaults.string(forKey: fileKey), allowedFiles.contains(f) else { return nil }
        return f
    }

    /// Ensures the stored custom font is present, valid and registered. Restores the group file from the
    /// local backup if the container was replaced. Returns the PostScript name, or nil if none configured.
    /// Throws a visible error if a custom font is configured but cannot be used.
    static func recover() throws -> String? {
        let d = defaults
        guard let file = currentFileName(), let name = d.string(forKey: nameKey), !name.isEmpty else {
            return nil
        }
        guard let dir = groupDirectory else { throw FontError.noContainer }
        let dest = dir.appendingPathComponent(file)
        let backup = backupDirectory?.appendingPathComponent(file)

        func matches(_ data: Data) -> Bool {
            guard let v = try? validate(data) else { return false }
            return v.name == name && v.ext == (file as NSString).pathExtension
        }
        let existing = try? Data(contentsOf: dest)
        if let existing, matches(existing) {
            return try register(dest, expectedName: name)
        }
        if let backup, let data = try? Data(contentsOf: backup), matches(data) {
            do { try data.write(to: dest, options: .atomic) } catch { throw FontError.writeFailed(error.localizedDescription) }
            return try register(dest, expectedName: name)
        }
        throw existing == nil ? FontError.missingFile : FontError.corruptFile
    }

    /// Removes custom font files and keys; falls back to rounded if custom was selected.
    static func reset() {
        let d = defaults
        if let old = registeredURL {
            CTFontManagerUnregisterFontsForURL(old as CFURL, .process, nil)
            registeredURL = nil; registeredName = nil
        }
        for name in allowedFiles {
            if let dir = groupDirectory { try? FileManager.default.removeItem(at: dir.appendingPathComponent(name)) }
            if let dir = backupDirectory { try? FileManager.default.removeItem(at: dir.appendingPathComponent(name)) }
        }
        d.removeObject(forKey: fileKey)
        d.removeObject(forKey: nameKey)
        UserDefaults.standard.removeObject(forKey: "savedKeyboard.\(fileKey)")
        UserDefaults.standard.removeObject(forKey: "savedKeyboard.\(nameKey)")
        if d.string(forKey: fontKey) == "custom" { d.set("rounded", forKey: fontKey) }
    }

    // MARK: Preview font

    /// SwiftUI font for a keyboard font id. `customName` is the PostScript name of the registered custom font.
    /// Falls back to rounded system if the named font is unavailable.
    static func swiftUIFont(_ id: String, size: CGFloat, customName: String?) -> Font {
        switch id {
        case "serif": return .system(size: size, weight: .medium, design: .serif)
        case "monospaced": return .system(size: size, weight: .medium, design: .monospaced)
        case "pixel": return .custom("PixelifySans-Regular", size: size)
        case "handwritten":
            return UIFont(name: handwrittenName, size: size) != nil ? .custom(handwrittenName, size: size)
                : .system(size: size, weight: .medium, design: .rounded)
        case "typewriter":
            return UIFont(name: typewriterName, size: size) != nil ? .custom(typewriterName, size: size)
                : .system(size: size, weight: .medium, design: .monospaced)
        case "custom":
            if let customName, UIFont(name: customName, size: size) != nil { return .custom(customName, size: size) }
            return .system(size: size, weight: .medium, design: .rounded)
        default: return .system(size: size, weight: .medium, design: .rounded)
        }
    }

    static var fontContentTypes: [UTType] {
        var types: [UTType] = [.font]
        if let ttf = UTType(filenameExtension: "ttf") { types.append(ttf) }
        if let otf = UTType(filenameExtension: "otf") { types.append(otf) }
        return types
    }
}
