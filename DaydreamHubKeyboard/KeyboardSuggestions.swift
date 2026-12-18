import Foundation
import UIKit

/// Local-only word suggestions using UITextChecker. No networking, logging or storage.
enum KeyboardSuggestions {
    static let maxCandidates = 3
    static let minCorrectionLength = 3

    /// The trailing word fragment being typed, or nil if the context ends in a non-word character.
    static func currentWord(in context: String) -> String? {
        var chars: [Character] = []
        for ch in context.reversed() {
            if ch.isLetter || ch == "'" || ch == "’" { chars.append(ch) } else { break }
        }
        // Strip leading apostrophes (quotes).
        var word = String(chars.reversed())
        while let f = word.first, f == "'" || f == "’" { word.removeFirst() }
        return word.isEmpty ? nil : word
    }

    static func candidates(for context: String, language: String) -> [String] {
        guard let word = currentWord(in: context), isEligible(word), supports(language) else { return [] }
        let range = NSRange(location: 0, length: (word as NSString).length)
        let checker = UITextChecker()
        var out: [String] = []
        var seen = Set<String>()
        func add(_ list: [String]?) {
            for c in list ?? [] {
                let key = c.lowercased()
                guard !c.contains(" "), !seen.contains(key) else { continue }
                seen.insert(key)
                out.append(matchCase(c, to: word))
            }
        }
        let misspelled = isMisspelled(word, language: language, checker: checker)
        if misspelled {
            add(checker.guesses(forWordRange: range, in: word, language: language))
        }
        add(checker.completions(forPartialWordRange: range, in: word, language: language))
        out.removeAll { $0.lowercased() == word.lowercased() && !misspelled }
        return Array(out.prefix(maxCandidates))
    }

    /// Conservative: only for clearly misspelled lowercase-ish words of reasonable length.
    static func correction(for context: String, language: String) -> String? {
        guard let word = currentWord(in: context), isEligible(word),
              word.count >= minCorrectionLength, supports(language),
              !word.contains("'"), !word.contains("’"),
              !isAllCapsOrMixed(word) else { return nil }
        let range = NSRange(location: 0, length: (word as NSString).length)
        let checker = UITextChecker()
        guard isMisspelled(word, language: language, checker: checker),
              let guess = checker.guesses(forWordRange: range, in: word, language: language)?.first,
              !guess.contains(" "), guess.lowercased() != word.lowercased(),
              abs(guess.count - word.count) <= 1,
              editDistance(guess.lowercased(), word.lowercased()) <= 2 else { return nil }
        return matchCase(guess, to: word)
    }

    // MARK: Helpers (internal for tests)

    static func supports(_ language: String) -> Bool {
        language.lowercased().hasPrefix("en")
    }

    static func isEligible(_ word: String) -> Bool {
        !word.isEmpty && word.count <= 24 && word.allSatisfy { $0.isLetter || $0 == "'" || $0 == "’" }
            && word.unicodeScalars.allSatisfy { $0.isASCII || $0 == "’" }
    }

    static func isAllCapsOrMixed(_ word: String) -> Bool {
        let rest = word.dropFirst()
        return rest.contains { $0.isUppercase }
    }

    static func matchCase(_ candidate: String, to word: String) -> String {
        if word.count > 1, word == word.uppercased(), word != word.lowercased() { return candidate.uppercased() }
        if let f = word.first, f.isUppercase { return candidate.prefix(1).uppercased() + candidate.dropFirst() }
        return candidate
    }

    static func editDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }

    private static func isMisspelled(_ word: String, language: String, checker: UITextChecker) -> Bool {
        let r = checker.rangeOfMisspelledWord(in: word, range: NSRange(location: 0, length: (word as NSString).length),
                                              startingAt: 0, wrap: false, language: language)
        return r.location != NSNotFound
    }
}
