import UIKit

/// Suggestions and automatic corrections, using the dictionaries that come with iOS. Nothing leaves the phone.
@MainActor
final class SpellChecker {
    private let checker = UITextChecker()
    private var autoCorrect = AutoCorrect()
    private var languages: [String] = []
    /// Names from Contacts and the user's own dictionary, lowercased.
    private var knownWords: Set<String> = []
    private var dictionary: Set<String> = []
    private var names: Set<String> = []
    /// Text replacements from iOS settings, like "omw".
    private var shortcuts: [String: String] = [:]
    /// Corrections the user undid. They're not tried again while the keyboard is open.
    private var rejected: Set<String> = []

    func configure(layout: LetterLayout, languages preferred: [String], dictionary words: [String]) {
        autoCorrect = AutoCorrect(layout: layout)
        dictionary = Set(words.map { $0.lowercased() })
        knownWords = dictionary.union(names)

        let available = UITextChecker.availableLanguages
        var picked: [String] = []
        for language in preferred.isEmpty ? Locale.preferredLanguages : preferred {
            let code = language.replacingOccurrences(of: "-", with: "_")
            let match = available.first { $0 == code } ?? available.first { $0.prefix(2) == code.prefix(2) }
            if let match, !picked.contains(match) { picked.append(match) }
        }
        languages = Array(picked.prefix(3))
    }

    func load(_ lexicon: UILexicon) {
        names = []
        shortcuts = [:]
        for entry in lexicon.entries {
            if entry.userInput == entry.documentText {
                names.insert(entry.documentText.lowercased())
            } else {
                shortcuts[entry.userInput.lowercased()] = entry.documentText
            }
        }
        knownWords = dictionary.union(names)
    }

    /// The first lookup loads the dictionaries. Doing it before the first word keeps that from being noticed.
    func warmUp() {
        _ = suggestions(for: "helo")
    }

    func reject(_ word: String) {
        rejected.insert(word.lowercased())
    }

    func suggestions(for word: String) -> Suggestions {
        guard !word.isEmpty else { return .none }
        var guesses: [String] = []
        let correction = correction(for: word, alternatives: &guesses)
        var ranked: [String] = []

        for language in languages {
            let isEnglish = language.hasPrefix("en")
            var completions = checker.completions(forPartialWordRange: word.fullRange, in: word, language: language) ?? []
            if isEnglish { completions += CommonWords.completions(for: word) }
            ranked += Suggestions.ranked(completions, for: word, english: isEnglish)
        }
        return Suggestions(typed: word, correction: correction, others: Suggestions.ordered(completions: ranked, guesses: guesses))
    }

    /// What space should turn `word` into, or nil to leave it.
    func correction(for word: String) -> String? {
        var ignored: [String] = []
        return correction(for: word, alternatives: &ignored)
    }

    private func correction(for word: String, alternatives: inout [String]) -> String? {
        let lowered = word.lowercased()
        guard !rejected.contains(lowered) else { return nil }
        if let expansion = shortcuts[lowered] { return expansion }
        guard !knownWords.contains(lowered) else { return nil }

        // A word that's right in any of the user's languages is left alone, so mixing languages works.
        if AutoCorrect.isCandidate(word), word.count > 1 {
            for language in languages where !isMisspelled(word, language) {
                // "dont" style words can count as known, the contraction list still applies.
                guard language.hasPrefix("en") else { return nil }
                return autoCorrect.correction(for: word, guesses: [], english: true)
            }
        }

        for language in languages {
            let guesses = word.count >= 3
                ? checker.guesses(forWordRange: word.fullRange, in: word, language: language) ?? []
                : []
            alternatives += guesses.prefix(2).map { AutoCorrect.matchingCase(of: word, in: $0) }
            if let fixed = autoCorrect.correction(for: word, guesses: guesses, english: language.hasPrefix("en")) {
                return fixed
            }
        }
        return nil
    }

    private func isMisspelled(_ word: String, _ language: String) -> Bool {
        checker.rangeOfMisspelledWord(
            in: word, range: word.fullRange, startingAt: 0, wrap: false, language: language
        ).location != NSNotFound
    }
}

private extension String {
    var fullRange: NSRange { NSRange(location: 0, length: utf16.count) }
}
