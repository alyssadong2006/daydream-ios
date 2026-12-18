import Foundation

/// Offline emoji catalog parsed from the bundled Unicode-derived `emoji-catalog.tsv`
/// (rows: emoji<TAB>name<TAB>category; lines starting with `#` are comments).
enum EmojiCatalog {
    struct Entry: Equatable {
        let emoji: String
        let name: String
        let category: String
    }

    private static let loaded: (entries: [Entry], categories: [String], byCategory: [String: [Entry]]) = {
        var text = ""
        if let url = Bundle.main.url(forResource: "emoji-catalog", withExtension: "tsv"),
           let data = try? Data(contentsOf: url),
           let s = String(data: data, encoding: .utf8) {
            text = s
        }
        let entries = parse(text)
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
            result.append(Entry(emoji: emoji, name: name, category: category))
        }
        return result
    }
}
