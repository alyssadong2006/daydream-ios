import Foundation

/// Offline emoji catalog parsed from the bundled Unicode-derived `emoji-catalog.tsv`
/// (rows: emoji<TAB>name<TAB>category<TAB>emoji-version; comments start with `#`).
enum EmojiCatalog {
    struct Entry: Equatable {
        let emoji: String
        let name: String
        let category: String
        let version: Double

        init(emoji: String, name: String, category: String, version: Double = 0) {
            self.emoji = emoji; self.name = name; self.category = category; self.version = version
        }
    }

    /// A conservative floor for emoji known to ship with each iOS generation.
    /// Apple may add newer artwork in a point update; the system Emoji keyboard
    /// remains available with 🌐 for every glyph that particular device supports.
    static func maximumEmojiVersion(for os: OperatingSystemVersion) -> Double {
        switch os.majorVersion {
        case ..<18: return os.minorVersion >= 4 ? 15.1 : 15.0
        case 18..<26: return os.minorVersion >= 4 ? 16.0 : 15.1
        case 26: return os.minorVersion >= 4 ? 17.0 : 16.0
        default: return 17.0
        }
    }

    private static let loaded: (entries: [Entry], categories: [String], byCategory: [String: [Entry]]) = {
        var text = ""
        if let url = Bundle.main.url(forResource: "emoji-catalog", withExtension: "tsv"),
           let data = try? Data(contentsOf: url),
           let s = String(data: data, encoding: .utf8) {
            text = s
        }
        let supported = maximumEmojiVersion(for: ProcessInfo.processInfo.operatingSystemVersion)
        let entries = parse(text).filter { $0.version <= supported }
        var categories: [String] = []
        var byCategory: [String: [Entry]] = [:]
        for e in entries {
            if byCategory[e.category] == nil { categories.append(e.category) }
            byCategory[e.category, default: []].append(e)
        }
        return (entries, categories, byCategory)
    }()

    /// Categories in Unicode order of first appearance.
    static var categories: [String] { loaded.categories }

    /// Entries for a category, or all entries when `category` is nil.
    static func entries(in category: String?) -> [Entry] {
        guard let category else { return loaded.entries }
        return loaded.byCategory[category] ?? []
    }

    /// One default tile (`base`) plus its skin-tone/gender/couple/family `variants`.
    struct Group: Equatable {
        let base: Entry
        let variants: [Entry]
        /// Base followed by variants, in catalog order.
        var all: [Entry] { [base] + variants }
    }

    /// Groups for a category (or everything when nil). Every OS-filtered entry
    /// appears exactly once, either as a base or as a variant.
    static func groups(in category: String?) -> [Group] {
        groups(from: entries(in: category))
    }

    private static func isTone(_ s: Unicode.Scalar) -> Bool { (0x1F3FB...0x1F3FF).contains(s.value) }

    private static func stripTones(_ emoji: String) -> String {
        var v = String.UnicodeScalarView()
        v.append(contentsOf: emoji.unicodeScalars.filter { !isTone($0) })
        return String(v)
    }

    /// Removes ", light skin tone"-style components from a CLDR name.
    private static func stripToneNames(_ name: String) -> String {
        guard let r = name.range(of: ": ") else { return name }
        let head = String(name[..<r.lowerBound])
        let parts = name[r.upperBound...].components(separatedBy: ", ").filter { !$0.hasSuffix("skin tone") }
        return parts.isEmpty ? head : head + ": " + parts.joined(separator: ", ")
    }

    /// Deterministic grouping; exposed for tests.
    static func groups(from entries: [Entry]) -> [Group] {
        let hasTone = entries.map { $0.emoji.unicodeScalars.contains(where: isTone) }
        var byEmoji: [String: Int] = [:], byName: [String: Int] = [:]
        for (i, e) in entries.enumerated() where !hasTone[i] {
            if byEmoji[e.emoji] == nil { byEmoji[e.emoji] = i }
            if byName[e.name] == nil { byName[e.name] = i }
        }

        func parent(_ i: Int) -> Int? {
            let e = entries[i]
            let name = stripToneNames(e.name)
            if hasTone[i] {
                if let j = byEmoji[stripTones(e.emoji)], j != i { return j }
                if let j = byName[name], j != i { return j }
            }
            // Couples, kisses and families collapse onto their generic emoji.
            for head in ["couple with heart", "kiss", "family"] where name.hasPrefix(head + ":") {
                if let j = byName[head], j != i { return j }
            }
            // Gender variants (ZWJ sequences only) collapse onto the neutral form.
            guard e.emoji.unicodeScalars.contains(where: { $0.value == 0x200D }) else { return nil }
            var candidates: [String] = []
            for (g, neutral) in [("man ", "person "), ("woman ", "person "), ("man:", "person:"),
                                 ("woman:", "person:"), ("men ", "people "), ("women ", "people ")]
            where name.hasPrefix(g) {
                let rest = String(name.dropFirst(g.count))
                candidates.append(neutral + rest)
                if neutral == "person " { candidates.append(rest) }
            }
            for c in candidates { if let j = byName[c], j != i { return j } }
            return nil
        }

        var order: [Int] = [], members: [Int: [Int]] = [:]
        for i in entries.indices {
            var root = i, steps = 0
            while steps < 4, let p = parent(root) { root = p; steps += 1 }
            if root == i { order.append(i) } else { members[root, default: []].append(i) }
        }
        return order.map { i in
            Group(base: entries[i], variants: (members[i] ?? []).map { entries[$0] })
        }
    }

    /// Parses TSV text; skips blank, comment and malformed lines.
    static func parse(_ text: String) -> [Entry] {
        var result: [Entry] = []
        text.enumerateLines { line, _ in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return }
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard parts.count >= 3 else { return }
            let emoji = String(parts[0]), name = String(parts[1]), category = String(parts[2])
            guard !emoji.isEmpty, !category.isEmpty else { return }
            let version = parts.count > 3 ? Double(parts[3]) ?? 0 : 0
            result.append(Entry(emoji: emoji, name: name, category: category, version: version))
        }
        return result
    }
}
