import Foundation

/// Offline Simplified Chinese Pinyin candidate lookup backed by the bundled
/// `pinyin-dictionary.tsv` (rows: pinyin key<TAB>word, frequency high to low).
/// Derived from jieba (MIT) and pypinyin (MIT); see ../docs/THIRD_PARTY_NOTICES.md.
/// Not intended to match Apple's Pinyin keyboard. Never logs or transmits input.
enum PinyinInput {
    private struct Table {
        let map: [String: [String]]
        let sortedKeys: [String]
    }

    private static let table: Table = {
        var text = ""
        if let url = Bundle.main.url(forResource: "pinyin-dictionary", withExtension: "tsv"),
           let data = try? Data(contentsOf: url),
           let s = String(data: data, encoding: .utf8) {
            text = s
        }
        let map = parse(text)
        return Table(map: map, sortedKeys: map.keys.sorted())
    }()

    /// True when the dictionary resource was found and non-empty.
    static var isAvailable: Bool { !table.map.isEmpty }

    /// Lowercases, folds tone marks, maps ü to v, and keeps only a-z
    /// (drops spaces, apostrophes, digits and other characters).
    static func normalizedKey(_ raw: String) -> String {
        var out = ""
        for scalar in raw.unicodeScalars {
            switch scalar {
            case "ü", "Ü", "ǖ", "ǘ", "ǚ", "ǜ": out.append("v")
            default:
                for u in String(scalar).decomposedStringWithCanonicalMapping.unicodeScalars {
                    let v = u.value
                    if v >= 0x41 && v <= 0x5A { out.unicodeScalars.append(Unicode.Scalar(v + 32)!) }
                    else if v >= 0x61 && v <= 0x7A { out.unicodeScalars.append(u) }
                }
            }
        }
        return out
    }

    /// Parses TSV text into key -> words (file order kept, duplicates removed).
    /// Skips blank, comment (`#`) and malformed lines.
    static func parse(_ text: String) -> [String: [String]] {
        var result: [String: [String]] = [:]
        text.enumerateLines { line, _ in
            guard !line.isEmpty, !line.hasPrefix("#") else { return }
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard parts.count >= 2 else { return }
            let key = String(parts[0]), word = String(parts[1])
            guard !key.isEmpty, !word.isEmpty else { return }
            if result[key]?.contains(word) == true { return }
            result[key, default: []].append(word)
        }
        return result
    }

    /// Up to `limit` candidates: exact matches first, then words whose key
    /// starts with the input, then a greedy longest-match composition.
    static func candidates(for raw: String, limit: Int) -> [String] {
        candidates(for: raw, limit: limit, map: table.map, sortedKeys: table.sortedKeys)
    }

    static func candidates(for raw: String, limit: Int, map: [String: [String]], sortedKeys: [String]) -> [String] {
        let key = normalizedKey(raw)
        guard limit > 0, !key.isEmpty else { return [] }
        var result: [String] = []
        var seen = Set<String>()
        func add(_ w: String) {
            if result.count < limit, seen.insert(w).inserted { result.append(w) }
        }
        for w in map[key] ?? [] { add(w) }

        if result.count < limit {
            // Prefix completions: first word of each longer key, shorter keys first.
            var lo = 0, hi = sortedKeys.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if sortedKeys[mid] < key { lo = mid + 1 } else { hi = mid }
            }
            var matches: [String] = []
            var i = lo
            while i < sortedKeys.count, sortedKeys[i].hasPrefix(key), matches.count < 500 {
                if sortedKeys[i] != key { matches.append(sortedKeys[i]) }
                i += 1
            }
            // Stable sort: shorter keys first, otherwise alphabetical.
            matches.sort { $0.count != $1.count ? $0.count < $1.count : $0 < $1 }
            for k in matches {
                if result.count >= limit { break }
                if let w = map[k]?.first { add(w) }
            }
        }

        if result.count < limit, let composed = compose(key, map: map) { add(composed) }
        return result
    }

    /// Greedy longest-prefix segmentation using each key's top word.
    private static func compose(_ key: String, map: [String: [String]]) -> String? {
        let chars = Array(key)
        var pos = 0
        var out = ""
        var pieces = 0
        while pos < chars.count {
            var end = min(chars.count, pos + 24)
            var found = false
            while end > pos {
                if let w = map[String(chars[pos..<end])]?.first {
                    out += w; pos = end; pieces += 1; found = true
                    break
                }
                end -= 1
            }
            if !found { return nil }
        }
        return pieces > 1 ? out : nil
    }
}
