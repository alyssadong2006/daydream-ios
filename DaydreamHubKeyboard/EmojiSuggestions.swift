import Foundation

/// Local, offline emoji suggestions for the in-progress English word.
/// Text is only inspected in memory; nothing is sent, logged or stored.
enum EmojiSuggestions {
    /// Explicit synonyms keyed by word or "word word" phrase; values are emoji in priority order.
    /// Emoji are resolved against the OS-filtered catalog, so unsupported ones drop out.
    static let synonyms: [String: [String]] = [
        "pensive": ["😔"], "sad": ["😔", "😢"],
        "party": ["🎉", "🥳"], "parti": ["🎉", "🥳"], "celebrate": ["🎉", "🥳"],
        "celebration": ["🎉", "🥳"], "congrats": ["🎉"],
        "dance": ["💃", "🕺"], "danc": ["💃", "🕺"],
        "birthday": ["🎂", "🥳"], "happy birthday": ["🎂", "🥳"],
        "good night": ["😴", "🌙"], "thank": ["🙏"], "thanks": ["🙏"],
        "love": ["❤️"], "lol": ["😂"]
    ]

    static let minimumWordLength = 3
    private static let supportedBases = EmojiCatalog.groups(in: nil).map(\.base)

    static func forText(_ context: String, limit: Int = 2) -> [EmojiCatalog.Entry] {
        suggestions(for: context, in: supportedBases, limit: limit)
    }

    /// Pure helper: `bases` must already be OS-filtered base entries.
    static func suggestions(for context: String, in bases: [EmojiCatalog.Entry], limit: Int = 2) -> [EmojiCatalog.Entry] {
        guard limit > 0, let words = trailingWords(context), let word = words.last,
              word.count >= minimumWordLength else { return [] }

        var keys: [String] = []
        if words.count == 2 { keys.append(words[0] + " " + word) }
        keys.append(word)
        let stem = stemmed(word)
        if stem != word { keys.append(stem) }

        var result: [EmojiCatalog.Entry] = []
        var seen = Set<String>()
        func add(_ e: EmojiCatalog.Entry) {
            if result.count < limit, seen.insert(e.emoji).inserted { result.append(e) }
        }

        let byEmoji = Dictionary(bases.map { ($0.emoji, $0) }, uniquingKeysWith: { a, _ in a })
        for key in keys {
            for emoji in synonyms[key] ?? [] { if let e = byEmoji[emoji] { add(e) } }
        }

        // Unicode-name matches: whole-token/stem matches first, then prefixes (in-progress typing).
        var prefixMatches: [EmojiCatalog.Entry] = []
        for e in bases {
            let tokens = e.name.lowercased().split { !$0.isLetter }.map(String.init)
            if tokens.contains(where: { $0 == word || stemmed($0) == stem }) {
                add(e)
            } else if word.count >= 4, tokens.contains(where: { $0.hasPrefix(word) }) {
                prefixMatches.append(e)
            }
        }
        prefixMatches.forEach(add)
        return result
    }

    /// Last one or two lowercase words, or nil if the text ends in whitespace/punctuation
    /// (the word is finished) or is empty.
    static func trailingWords(_ context: String) -> [String]? {
        guard let last = context.last, last.isLetter || last == "'" || last == "’" else { return nil }
        var words: [String] = []
        var current = ""
        var chunks: [String] = []
        for ch in context.reversed() {
            if ch.isLetter || ch == "'" || ch == "’" { current.append(ch) }
            else {
                chunks.append(String(current.reversed())); current = ""
                // Only a single space continues into the previous word; punctuation ends context.
                if ch != " " || chunks.count >= 2 { break }
                if chunks.last?.isEmpty == true { break }
            }
        }
        if !current.isEmpty { chunks.append(String(current.reversed())) }
        words = chunks.filter { !$0.isEmpty }.reversed().map { $0.lowercased() }
        return words.isEmpty ? nil : Array(words.suffix(2))
    }

    private static func stemmed(_ w: String) -> String {
        var s = w
        for suffix in ["ing", "es", "ed", "s", "e"] where s.hasSuffix(suffix) && s.count - suffix.count >= 3 {
            s.removeLast(suffix.count); break
        }
        if s.hasSuffix("y") && s.count > 3 { s.removeLast(); s += "i" }
        return s
    }
}
