import Foundation

/// Simple streaming container for a complete Daydream backup.
///
/// Layout: magic, UInt32 format version, then entries of
/// `UInt16 nameLength | UTF-8 name | UInt64 size | bytes`, terminated by a zero-length name.
/// Names come from a fixed allow-list so an untrusted file can't write outside the staging folder.
enum BackupArchive {
    static let magic = Data("DAYDREAMBACKUP\n".utf8)
    static let formatVersion: UInt32 = 1
    static let fileExtension = "daydream"
    static let maxEntries = 20_000
    private static let chunk = 1 << 20

    enum ArchiveError: LocalizedError, Equatable {
        case notABackup, unsupportedVersion(UInt32), truncated, badName(String), duplicate(String)
        case tooLarge(String), tooManyEntries, writeFailed(String)
        var errorDescription: String? {
            switch self {
            case .notABackup: return "This file isn't a Daydream backup."
            case .unsupportedVersion(let v): return "This backup was made by a newer Daydream (format \(v)). Update the app first."
            case .truncated: return "The backup file is incomplete or damaged."
            case .badName(let n): return "The backup contains an unexpected item (\(n.prefix(60)))."
            case .duplicate(let n): return "The backup contains \(n) twice."
            case .tooLarge(let n): return "\(n) in the backup is larger than allowed."
            case .tooManyEntries: return "The backup contains too many items."
            case .writeFailed(let m): return "Couldn't write the backup: \(m)"
            }
        }
    }

    // MARK: Names

    private static let fixedNames: [String: Int64] = [
        "manifest.json": 1_000_000,
        "birthdays.json": 6_000_000,
        "music/library.json": 20_000_000,
        "music/playlists.json": 20_000_000,
        "music/settings.json": 100_000,
        "settings/keyboard.json": 100_000,
        "settings/widgets.json": 100_000,
        "settings/themes.json": 2_000_000,
        "settings/photos.json": 100_000,
        "files/keyboard-background.jpg": 8_000_000,
        "files/keyboard-custom.ttf": 5 * 1024 * 1024,
        "files/keyboard-custom.otf": 5 * 1024 * 1024
    ]
    static let maxAudioBytes: Int64 = 2_000_000_000
    static let maxThemePhotoBytes: Int64 = 8_000_000

    /// Max size for an allowed entry name, or nil if the name isn't allowed.
    static func limit(for name: String) -> Int64? {
        if let fixed = fixedNames[name] { return fixed }
        if name.hasPrefix("music/audio/") {
            return audioTrackID(fromEntry: name) != nil ? maxAudioBytes : nil
        }
        if name.hasPrefix("themes/theme-pack-"), name.hasSuffix(".jpg") {
            let id = name.dropFirst("themes/theme-pack-".count).dropLast(4)
            let ok = !id.isEmpty && id.count <= 64 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
            return ok ? maxThemePhotoBytes : nil
        }
        return nil
    }

    /// `music/audio/<UUID>` or `music/audio/<UUID>.<ext>` with a short alphanumeric extension.
    static func audioTrackID(fromEntry name: String) -> UUID? {
        guard name.hasPrefix("music/audio/") else { return nil }
        let file = name.dropFirst("music/audio/".count)
        let parts = file.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2, let id = UUID(uuidString: String(parts[0])) else { return nil }
        if parts.count == 2 {
            let ext = parts[1]
            guard (1...5).contains(ext.count), ext.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        }
        return id
    }

    static func audioEntryName(for track: MusicTrack) -> String {
        let ext = (track.fileName as NSString).pathExtension
        let safe = (1...5).contains(ext.count) && ext.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) })
        return "music/audio/\(track.id.uuidString)" + (safe ? ".\(ext.lowercased())" : "")
    }

    // MARK: Writing

    final class Writer {
        private let handle: FileHandle
        private var names = Set<String>()

        init(url: URL) throws {
            FileManager.default.createFile(atPath: url.path, contents: nil,
                                           attributes: [.protectionKey: FileProtectionType.complete])
            guard let h = FileHandle(forWritingAtPath: url.path) else { throw ArchiveError.writeFailed("can't create file") }
            handle = h
            var version = BackupArchive.formatVersion.bigEndian
            try write(BackupArchive.magic)
            try write(Data(bytes: &version, count: 4))
        }

        private func write(_ data: Data) throws {
            do { try handle.write(contentsOf: data) } catch { throw ArchiveError.writeFailed(error.localizedDescription) }
        }

        private func header(_ name: String, size: UInt64) throws {
            guard BackupArchive.limit(for: name) != nil else { throw ArchiveError.badName(name) }
            guard names.insert(name).inserted else { throw ArchiveError.duplicate(name) }
            let utf8 = Data(name.utf8)
            var length = UInt16(utf8.count).bigEndian
            var big = size.bigEndian
            try write(Data(bytes: &length, count: 2))
            try write(utf8)
            try write(Data(bytes: &big, count: 8))
        }

        func add(_ name: String, data: Data) throws {
            try header(name, size: UInt64(data.count))
            try write(data)
        }

        /// Streams a file in 1 MB chunks.
        func addFile(_ name: String, from url: URL) throws {
            let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.uint64Value ?? 0
            guard let input = FileHandle(forReadingAtPath: url.path) else { throw ArchiveError.writeFailed("can't read \(url.lastPathComponent)") }
            defer { try? input.close() }
            try header(name, size: size)
            var remaining = size
            while remaining > 0 {
                let piece = try autoreleasepool { try input.read(upToCount: Int(min(UInt64(BackupArchive.chunk), remaining))) } ?? Data()
                guard !piece.isEmpty else { throw ArchiveError.writeFailed("\(url.lastPathComponent) changed while backing up") }
                try write(piece)
                remaining -= UInt64(piece.count)
            }
        }

        func finish() throws {
            var zero = UInt16(0).bigEndian
            try write(Data(bytes: &zero, count: 2))
            try handle.close()
        }
    }

    // MARK: Reading

    /// Validates the whole archive and extracts every entry into `directory` (names become relative paths).
    /// Returns the extracted entry names. Throws without partial success on any problem.
    @discardableResult
    static func extract(_ url: URL, into directory: URL) throws -> [String] {
        guard let input = FileHandle(forReadingAtPath: url.path) else { throw ArchiveError.notABackup }
        defer { try? input.close() }
        func read(_ count: Int) throws -> Data {
            let data = try input.read(upToCount: count) ?? Data()
            guard data.count == count else { throw ArchiveError.truncated }
            return data
        }
        func integer<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
            let data = try read(MemoryLayout<T>.size)
            return data.reduce(T(0)) { ($0 << 8) | T($1) }
        }
        guard (try? read(magic.count)) == magic else { throw ArchiveError.notABackup }
        let version = try integer(UInt32.self)
        guard version == formatVersion else { throw ArchiveError.unsupportedVersion(version) }

        let fm = FileManager.default
        var names: [String] = []
        var seen = Set<String>()
        while true {
            let length = try integer(UInt16.self)
            if length == 0 { break }
            guard names.count < maxEntries else { throw ArchiveError.tooManyEntries }
            guard length <= 200, let name = String(data: try read(Int(length)), encoding: .utf8) else {
                throw ArchiveError.badName("?")
            }
            guard let limit = limit(for: name) else { throw ArchiveError.badName(name) }
            guard seen.insert(name).inserted else { throw ArchiveError.duplicate(name) }
            let size = try integer(UInt64.self)
            guard size <= UInt64(limit) else { throw ArchiveError.tooLarge(name) }

            let dest = directory.appendingPathComponent(name)
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            fm.createFile(atPath: dest.path, contents: nil)
            guard let output = FileHandle(forWritingAtPath: dest.path) else { throw ArchiveError.writeFailed(name) }
            do {
                var remaining = size
                while remaining > 0 {
                    let piece = try autoreleasepool { try read(Int(min(UInt64(chunk), remaining))) }
                    try output.write(contentsOf: piece)
                    remaining -= UInt64(piece.count)
                }
                try output.close()
            } catch {
                try? output.close()
                throw error
            }
            names.append(name)
        }
        // Trailing bytes mean the file was altered or concatenated.
        if let extra = try input.read(upToCount: 1), !extra.isEmpty { throw ArchiveError.truncated }
        guard names.first == "manifest.json" else { throw ArchiveError.notABackup }
        return names
    }
}
