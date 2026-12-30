import Foundation

/// Typing rules that only need the text around the cursor.
enum TextRules {
    // MARK: Capitals

    enum Capitalization {
        case none, words, sentences, all
    }

    static func shouldCapitalize(before: String, mode: Capitalization) -> Bool {
        switch mode {
        case .none: return false
        case .all: return true
        case .words: return before.last.map(\.isWhitespace) ?? true
        case .sentences:
            guard let last = before.last else { return true }
            if last.isNewline { return true }
            guard last.isWhitespace else { return false }
            // Look past closing quotes and brackets: `He said "hi." ` starts a new sentence.
            let trimmed = before.reversed().drop { $0.isWhitespace || "\"'”’)]»".contains($0) }
            guard let mark = trimmed.first else { return true }
            return ".!?…。！？".contains(mark)
        }
    }

    // MARK: Space

    /// Two spaces after a word type a period, like the system keyboard.
    static func doubleSpaceMakesPeriod(before: String) -> Bool {
        guard before.last == " ", let previous = before.dropLast().last else { return false }
        return previous.isLetter || previous.isNumber || "\"'”’)]»".contains(previous)
    }

    /// `word ` + `.` should become `word.` when the space came from tapping a suggestion.
    static func removesSpaceBefore(_ character: String) -> Bool {
        [".", ",", "!", "?", ":", ";", ")"].contains(character)
    }

    // MARK: Words

    static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "'" || character == "’" || character == "_"
    }

    /// The word the cursor is at the end of.
    static func currentWord(before: String) -> String {
        let word = String(before.reversed().prefix(while: isWordCharacter).reversed())
        // A quote that opens a word isn't part of it.
        return String(word.drop { $0 == "'" || $0 == "’" })
    }

    /// True when the word belongs to a link, address, handle or path that must not be touched.
    static func isPartOfAddress(before: String) -> Bool {
        let chunk = before.reversed().prefix { !$0.isWhitespace }
        return chunk.contains { "@#/\\:".contains($0) } || String(chunk.reversed()).hasPrefix("www.")
            || chunk.dropFirst().contains(".")
    }

    /// How many characters one word-sized delete removes: the spaces after a word, then the word.
    static func wordDeleteCount(before: String) -> Int {
        guard !before.isEmpty else { return 1 }
        let reversed = Array(before.reversed())
        // A line break is its own stop, so holding delete doesn't eat the previous paragraph's last word with it.
        if reversed[0].isNewline { return 1 }

        var count = reversed.prefix { $0.isWhitespace && !$0.isNewline }.count
        let rest = reversed.dropFirst(count)
        guard let first = rest.first, !first.isNewline else { return max(count, 1) }
        if isWordCharacter(first) {
            count += rest.prefix(while: isWordCharacter).count
        } else {
            count += rest.prefix { !$0.isWhitespace && !isWordCharacter($0) }.count
        }
        return min(max(count, 1), 40)
    }

    // MARK: AI answers

    /// The AI trims its answer, so put back the spaces or newlines the user had around the text.
    /// Otherwise "hello " becomes "Hello." and the next word gets glued on.
    static func keepingEdgeWhitespace(of original: String, around answer: String) -> String {
        let leading = String(original.prefix { $0.isWhitespace })
        if leading.count == original.count { return original }
        let trailing = String(original.reversed().prefix { $0.isWhitespace }.reversed())
        return leading + answer.trimmingCharacters(in: .whitespacesAndNewlines) + trailing
    }
}

/// How fast delete repeats while the key is held: a few letters first, then whole words, then faster.
enum DeleteRepeat {
    enum Unit: Equatable { case character, word }

    struct Step: Equatable {
        let unit: Unit
        /// Seconds until the next step.
        let interval: TimeInterval
    }

    static let initialDelay: TimeInterval = 0.32
    static let charactersFirst = 8

    static func step(_ index: Int) -> Step {
        if index < charactersFirst { return Step(unit: .character, interval: 0.06) }
        let words = index - charactersFirst
        return Step(unit: .word, interval: max(0.07, 0.15 - Double(words) * 0.008))
    }
}

/// The smallest change that turns one text into another.
/// Keyboards can only delete one character at a time, so rewriting a long message
/// from scratch is slow and makes the text flicker.
struct MinimalEdit: Equatable {
    /// Characters at the end that stay as they are.
    let keptSuffix: String
    /// Characters to delete before that suffix.
    let deleteCount: Int
    let insert: String

    /// Moving the cursor costs a round trip to the app, so short endings are just retyped.
    init(from old: String, to new: String, minimumSuffix: Int = 24) {
        let a = Array(old), b = Array(new)
        var prefix = 0
        while prefix < a.count, prefix < b.count, a[prefix] == b[prefix] { prefix += 1 }

        var suffix = 0
        while suffix < a.count - prefix, suffix < b.count - prefix,
              a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }
        if suffix < minimumSuffix { suffix = 0 }

        keptSuffix = String(a[(a.count - suffix)...])
        deleteCount = a.count - prefix - suffix
        insert = String(b[prefix..<(b.count - suffix)])
    }
}
