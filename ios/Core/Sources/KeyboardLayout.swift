import CoreGraphics
import Foundation

/// Which set of keys is showing.
enum KeyboardLayer: Equatable {
    case letters, numbers, symbols
    /// 3x4 digits for fields that only take numbers.
    case numberPad(decimal: Bool)
}

enum KeyAction: Hashable {
    case character(String)
    case shift
    case backspace
    case letters, numbers, symbols
    case globe
    case emoji
    case space
    case enter
}

/// Extra keys next to the space bar, depending on what the field is for.
enum FieldKind: Equatable {
    case text, email, url, social
}

enum LetterLayout: String, CaseIterable, Identifiable {
    case qwerty, qwertz, azerty, turkish

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .qwerty: return "QWERTY"
        case .qwertz: return "QWERTZ (German)"
        case .azerty: return "AZERTY (French)"
        case .turkish: return "Turkish Q"
        }
    }

    var rows: [[String]] {
        switch self {
        case .qwerty: return Self.split("qwertyuiop", "asdfghjkl", "zxcvbnm")
        case .qwertz: return Self.split("qwertzuiopü", "asdfghjklöä", "yxcvbnm")
        case .azerty: return Self.split("azertyuiop", "qsdfghjklm", "wxcvbn'")
        case .turkish: return Self.split("qwertyuıopğü", "asdfghjklşi", "zxcvbnmöç")
        }
    }

    /// The layout that matches the phone's language, so Turkish or German users get theirs by default.
    static func preferred(for languages: [String]) -> LetterLayout {
        switch languages.first.map({ String($0.prefix(2)).lowercased() }) {
        case "tr": return .turkish
        case "de": return .qwertz
        case "fr": return .azerty
        default: return .qwerty
        }
    }

    /// Turkish has two letter i pairs (i/İ and ı/I), so casing depends on the layout.
    func uppercase(_ text: String) -> String {
        guard self == .turkish else { return text == "ß" ? "ß" : text.uppercased() }
        return text.replacingOccurrences(of: "i", with: "İ").uppercased()
    }

    private static func split(_ rows: String...) -> [[String]] {
        rows.map { $0.map(String.init) }
    }
}

enum KeyCharacters {
    static let digits = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
    static let numberRow2 = ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""]
    static let symbolRow1 = ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="]
    static let symbolRow2 = ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"]
    static let punctuation = [".", ",", "?", "!", "'"]

    /// Shown after a long press. The first one is picked if you just let go.
    static func alternates(for key: String) -> [String] {
        table[key] ?? []
    }

    private static let table: [String: [String]] = [
        "a": ["á", "à", "â", "ä", "ã", "å", "æ"],
        "c": ["ç", "ć", "č"],
        "d": ["ð"],
        "e": ["é", "è", "ê", "ë", "ę", "ē"],
        "g": ["ğ"],
        "i": ["í", "ì", "î", "ï", "ı"],
        "ı": ["i", "í", "î", "ï"],
        "l": ["ł"],
        "n": ["ñ", "ń"],
        "o": ["ó", "ò", "ô", "ö", "õ", "ø", "œ"],
        "s": ["ş", "ß", "ś", "š"],
        "u": ["ú", "ù", "û", "ü", "ū"],
        "y": ["ý", "ÿ"],
        "z": ["ž", "ź", "ż"],
        "0": ["°"],
        "-": ["–", "—", "•"],
        "/": ["\\"],
        "$": ["€", "£", "¥", "₺", "₹", "₩"],
        "&": ["§"],
        "\"": ["“", "”", "„", "«", "»"],
        ".": ["…"],
        "?": ["¿"],
        "!": ["¡"],
        "'": ["’", "‘", "`"],
        "%": ["‰"],
        "=": ["≠", "≈"],
    ]
}

struct KeySlot: Equatable {
    let action: KeyAction
    /// Where the key is drawn.
    let frame: CGRect
    /// Where a touch counts as this key. These tile the whole keyboard, so there are no dead gaps.
    let hitFrame: CGRect
}

/// Thumbs often land a little above the space bar, on the letters over it. How far up a tap still counts as space
/// depends on the typed word: after "get" a low "v" is a missed space, after "lo" it isn't.
enum SpaceReach {
    static let farthest: CGFloat = 0.26

    /// As a share of a row's height. Zero leaves the letter alone. `isWord` is only true when it's sure.
    static func share(isWord: Bool, letterContinuesWord: Bool) -> CGFloat {
        switch (isWord, letterContinuesWord) {
        case (true, false): return farthest
        // "the" and "then": only the gap between the drawn keys.
        case (true, true): return 0.1
        // A name, a typo or a language iOS knows little about, so there's no telling.
        case (false, false): return 0.15
        case (false, true): return 0
        }
    }
}

/// Turns a layout and a size into key positions.
struct KeyboardGeometry: Equatable {
    struct Options: Equatable {
        var layer: KeyboardLayer = .letters
        var layout: LetterLayout = .qwerty
        var field: FieldKind = .text
        var showsGlobe = false
        var showsNumberRow = false
    }

    let slots: [KeySlot]

    init(options: Options, size: CGSize) {
        let rows = Self.rows(for: options, width: size.width)
        let rowHeight = size.height / CGFloat(max(rows.count, 1))
        var slots: [KeySlot] = []

        for (index, row) in rows.enumerated() {
            let y = CGFloat(index) * rowHeight
            // Touch areas meet halfway between neighbours, and reach the screen edge on both sides.
            for (position, key) in row.enumerated() {
                let left = position == 0 ? 0 : (row[position - 1].maxX + key.minX) / 2
                let right = position == row.count - 1 ? size.width : (key.maxX + row[position + 1].minX) / 2
                slots.append(KeySlot(
                    action: key.action,
                    frame: CGRect(x: key.minX, y: y, width: key.maxX - key.minX, height: rowHeight),
                    hitFrame: CGRect(x: left, y: y, width: right - left, height: rowHeight)
                ))
            }
        }
        self.slots = slots
    }

    /// The key under a finger. Points outside the keyboard snap to the closest key.
    func index(at point: CGPoint) -> Int? {
        guard let first = slots.first, let last = slots.last else { return nil }
        let width = slots.map(\.hitFrame.maxX).max() ?? 0
        let x = min(max(point.x, 0), width - 0.5)
        let y = min(max(point.y, first.hitFrame.minY), last.hitFrame.maxY - 0.5)
        return slots.firstIndex { slot in
            x >= slot.hitFrame.minX && x < slot.hitFrame.maxX && y >= slot.hitFrame.minY && y < slot.hitFrame.maxY
        }
    }

    /// The space bar if the point is just above it, and how far above, as a share of a row's height.
    func spaceBar(justBelow point: CGPoint) -> (slot: KeySlot, distance: CGFloat)? {
        guard let slot = slots.first(where: { $0.action == .space }) else { return nil }
        let bar = slot.hitFrame
        guard point.x >= bar.minX, point.x < bar.maxX, point.y < bar.minY else { return nil }
        let distance = (bar.minY - point.y) / bar.height
        guard distance <= SpaceReach.farthest else { return nil }
        return (slot, distance)
    }

    // MARK: Rows

    private struct Key {
        let action: KeyAction
        let minX: CGFloat
        let maxX: CGFloat
    }

    private static func rows(for options: Options, width: CGFloat) -> [[Key]] {
        if case .numberPad(let decimal) = options.layer {
            return numberPad(decimal: decimal, width: width)
        }

        var rows: [[Key]] = []
        let letters = options.layout.rows
        switch options.layer {
        case .letters:
            let columns = CGFloat(letters.map(\.count).max() ?? 10)
            let unit = width / columns
            if options.showsNumberRow {
                rows.append(centered(KeyCharacters.digits, unit: width / 10, width: width))
            }
            rows.append(centered(letters[0], unit: unit, width: width))
            rows.append(centered(letters[1], unit: unit, width: width))
            rows.append(withSides(letters[2], unit: unit, left: .shift, width: width))
        case .numbers:
            let unit = width / 10
            rows.append(centered(KeyCharacters.digits, unit: unit, width: width))
            rows.append(centered(KeyCharacters.numberRow2, unit: unit, width: width))
            rows.append(withSides(KeyCharacters.punctuation, unit: unit * 1.4, left: .symbols, width: width))
        case .symbols:
            let unit = width / 10
            rows.append(centered(KeyCharacters.symbolRow1, unit: unit, width: width))
            rows.append(centered(KeyCharacters.symbolRow2, unit: unit, width: width))
            rows.append(withSides(KeyCharacters.punctuation, unit: unit * 1.4, left: .numbers, width: width))
        case .numberPad:
            break
        }
        rows.append(bottomRow(options, width: width))
        return rows
    }

    private static func centered(_ keys: [String], unit: CGFloat, width: CGFloat) -> [Key] {
        var x = (width - unit * CGFloat(keys.count)) / 2
        return keys.map { key in
            defer { x += unit }
            return Key(action: .character(key), minX: x, maxX: x + unit)
        }
    }

    /// Third row: a key on each side (shift or layer switch, and delete) with the characters in the middle.
    private static func withSides(_ keys: [String], unit: CGFloat, left: KeyAction, width: CGFloat) -> [Key] {
        let middle = centered(keys, unit: unit, width: width)
        let free = middle.first?.minX ?? 0
        let side = min(free, width * 0.135)
        return [Key(action: left, minX: 0, maxX: side)]
            + middle
            + [Key(action: .backspace, minX: width - side, maxX: width)]
    }

    private static func bottomRow(_ options: Options, width: CGFloat) -> [Key] {
        let unit = width / 10
        var left: [(KeyAction, CGFloat)] = [(options.layer == .letters ? .numbers : .letters, 1.25)]
        if options.showsGlobe { left.append((.globe, 1.1)) }
        left.append((.emoji, 1.1))

        var right: [(KeyAction, CGFloat)] = []
        if options.layer == .letters {
            switch options.field {
            case .text: break
            case .email: right = [(.character("@"), 1), (.character("."), 1)]
            case .url: right = [(.character("/"), 1), (.character("."), 1)]
            case .social: right = [(.character("@"), 1), (.character("#"), 1)]
            }
        }
        right.append((.enter, 2.25))

        let used = (left + right).reduce(0) { $0 + $1.1 }
        var x: CGFloat = 0
        return (left + [(.space, 10 - used)] + right).map { action, units in
            defer { x += units * unit }
            return Key(action: action, minX: x, maxX: x + units * unit)
        }
    }

    private static func numberPad(decimal: Bool, width: CGFloat) -> [[Key]] {
        let unit = width / 3
        func row(_ actions: [KeyAction]) -> [Key] {
            actions.enumerated().map { index, action in
                Key(action: action, minX: CGFloat(index) * unit, maxX: CGFloat(index + 1) * unit)
            }
        }
        let separator = Locale.current.decimalSeparator ?? "."
        return [
            row(["1", "2", "3"].map { .character($0) }),
            row(["4", "5", "6"].map { .character($0) }),
            row(["7", "8", "9"].map { .character($0) }),
            row([decimal ? .character(separator) : .numbers, .character("0"), .backspace]),
        ]
    }
}
