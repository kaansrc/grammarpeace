import Foundation

/// Decides which spelling guess (if any) is safe to apply by itself.
/// The guesses come from iOS. This only picks one when the typed word looks like a slip of the finger.
struct AutoCorrect {
    private let positions: [Character: (x: Double, y: Double)]

    init(layout: LetterLayout = .qwerty) {
        var positions: [Character: (x: Double, y: Double)] = [:]
        let widest = layout.rows.map(\.count).max() ?? 10
        for (y, row) in layout.rows.enumerated() {
            for (x, key) in row.enumerated() where key.count == 1 {
                positions[Character(key)] = (Double(x) + Double(widest - row.count) / 2, Double(y))
            }
        }
        self.positions = positions
    }

    /// Words worth looking at: real words the user typed by hand, not codes, names in caps or half a link.
    static func isCandidate(_ word: String) -> Bool {
        guard word.count >= 2, word.count <= 30 else { return false }
        guard word.allSatisfy({ $0.isLetter || $0 == "'" || $0 == "’" }) else { return false }
        // iPhone, NASA and similar are on purpose.
        return !word.dropFirst().contains { $0.isUppercase }
    }

    /// The word to use instead, or nil when unsure.
    func correction(for word: String, guesses: [String], english: Bool) -> String? {
        if english, let fixed = Self.contractions[word.lowercased().replacingOccurrences(of: "’", with: "'")] {
            return Self.matchingCase(of: word, in: fixed)
        }
        guard Self.isCandidate(word), word.count >= 3 else { return nil }

        let typed = word.lowercased()
        let limit = typed.count <= 4 ? 1.0 : typed.count <= 7 ? 1.5 : 2.0
        var best: (word: String, score: Double)?
        for (index, guess) in guesses.prefix(6).enumerated() {
            let candidate = guess.lowercased()
            let cost = distance(typed, candidate)
            guard cost <= limit else { continue }
            var score = cost + Double(index) * 0.12
            if candidate.first != typed.first { score += 0.4 }
            if english, let rank = CommonWords.rank(of: candidate) { score -= rank < 150 ? 0.35 : 0.2 }
            if best == nil || score < best!.score { best = (guess, score) }
        }
        guard let best, best.word != word else { return nil }
        // Most of a common word ("tomorr") is a better bet than a rare one that looks like it ("Timor").
        if english, typed.count >= 5, CommonWords.rank(of: best.word.lowercased()) == nil,
           let whole = CommonWords.completions(for: typed, limit: 1).first, whole.count <= typed.count + 2 {
            return Self.matchingCase(of: word, in: whole)
        }
        return Self.matchingCase(of: word, in: best.word)
    }

    /// "Teh" becomes "The", and names like "london" keep the capital iOS suggests.
    static func matchingCase(of typed: String, in word: String) -> String {
        guard typed.first?.isUppercase == true, let first = word.first else { return word }
        return first.uppercased() + word.dropFirst()
    }

    /// Edit distance where likely typos are cheap: neighbouring keys, swapped or doubled letters, missing accents.
    func distance(_ a: String, _ b: String) -> Double {
        let s = Array(a), t = Array(b)
        if s.isEmpty { return Double(t.count) }
        if t.isEmpty { return Double(s.count) }

        var d = Array(repeating: Array(repeating: 0.0, count: t.count + 1), count: s.count + 1)
        for i in 1...s.count { d[i][0] = d[i - 1][0] + skipCost(s, i - 1) }
        for j in 1...t.count { d[0][j] = d[0][j - 1] + skipCost(t, j - 1) }
        for i in 1...s.count {
            for j in 1...t.count {
                var value = min(
                    d[i - 1][j - 1] + swapCost(s[i - 1], t[j - 1]),
                    d[i - 1][j] + skipCost(s, i - 1),
                    d[i][j - 1] + skipCost(t, j - 1)
                )
                if i > 1, j > 1, s[i - 1] == t[j - 2], s[i - 2] == t[j - 1], s[i - 1] != s[i - 2] {
                    value = min(value, d[i - 2][j - 2] + 0.6)
                }
                d[i][j] = value
            }
        }
        return d[s.count][t.count]
    }

    private func swapCost(_ a: Character, _ b: Character) -> Double {
        if a == b { return 0 }
        if Self.withoutAccent(a) == Self.withoutAccent(b) { return 0.2 }
        if let p = positions[a], let q = positions[b] {
            let dx = p.x - q.x, dy = p.y - q.y
            if (dx * dx + dy * dy).squareRoot() <= 1.2 { return 0.6 }
        }
        return 1
    }

    /// Cost of a letter that is missing on the other side.
    private func skipCost(_ text: [Character], _ index: Int) -> Double {
        let character = text[index]
        if character == "'" || character == "’" { return 0.2 }
        if index > 0, text[index - 1] == character { return 0.5 }
        return 0.8
    }

    private static func withoutAccent(_ character: Character) -> String {
        if character == "ı" { return "i" }
        return String(character).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }

    /// Only the ones that can't be another word: "well", "its" and "were" are left alone.
    private static let contractions: [String: String] = [
        "i": "I", "im": "I'm", "i'm": "I'm", "ive": "I've", "i've": "I've", "i'll": "I'll", "i'd": "I'd",
        "dont": "don't", "doesnt": "doesn't", "didnt": "didn't", "isnt": "isn't", "arent": "aren't",
        "wasnt": "wasn't", "werent": "weren't", "hasnt": "hasn't", "havent": "haven't", "hadnt": "hadn't",
        "wouldnt": "wouldn't", "couldnt": "couldn't", "shouldnt": "shouldn't", "cant": "can't", "wont": "won't",
        "youre": "you're", "theyre": "they're", "youve": "you've", "weve": "we've", "theyve": "they've",
        "youll": "you'll", "theyll": "they'll", "itll": "it'll", "thats": "that's", "whats": "what's",
        "theres": "there's", "hes": "he's", "shes": "she's", "alot": "a lot",
    ]
}

/// What the bar above the keys shows while a word is being typed.
struct Suggestions: Equatable {
    /// What the user typed, offered back when space would change it.
    var typed: String
    /// Applied by space or punctuation.
    var correction: String?
    var others: [String]

    static let none = Suggestions(typed: "", correction: nil, others: [])

    struct Item: Equatable {
        let text: String
        let label: String
        let isCorrection: Bool
    }

    /// At most three, with the automatic correction in the middle like the system keyboard.
    var items: [Item] {
        var seen = Set([typed.lowercased()])
        if let correction { seen.insert(correction.lowercased()) }
        let rest = others
            .filter { seen.insert($0.lowercased()).inserted }
            .map { Item(text: $0, label: $0, isCorrection: false) }

        guard let correction else { return Array(rest.prefix(3)) }
        let literal = Item(text: typed, label: "“\(typed)”", isCorrection: false)
        return [literal, Item(text: correction, label: correction, isCorrection: true)] + rest.prefix(1)
    }

    /// iOS returns completions alphabetically, so "th" would offer "thank" before "the".
    static func ranked(_ completions: [String], for prefix: String, english: Bool) -> [String] {
        var seen: Set = [prefix.lowercased()]
        return completions
            .filter { !$0.contains(" ") && seen.insert($0.lowercased()).inserted }
            .enumerated()
            .sorted { a, b in
                let ranks = (rank(a.element, english), rank(b.element, english))
                if ranks.0 != ranks.1 { return ranks.0 < ranks.1 }
                if a.element.count != b.element.count { return a.element.count < b.element.count }
                return a.offset < b.offset
            }
            .prefix(3)
            .map { AutoCorrect.matchingCase(of: prefix, in: $0.element) }
    }

    /// Halfway through a word, a common word that starts the same ("tomo", "tomorrow") is a better bet than
    /// a guess at a typo. Rare completions come last.
    static func ordered(completions: [String], guesses: [String]) -> [String] {
        let isCommon = { (word: String) in CommonWords.rank(of: word.lowercased()) != nil }
        return completions.filter(isCommon) + guesses + completions.filter { !isCommon($0) }
    }

    private static func rank(_ word: String, _ english: Bool) -> Int {
        english ? CommonWords.rank(of: word.lowercased()) ?? .max : .max
    }
}
