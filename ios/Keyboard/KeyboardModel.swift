import UIKit

struct AIResult {
    let action: WritingAction
    let original: String
    let output: String
    let isSelection: Bool
    let segments: [TextDiff.Segment]
}

@MainActor
protocol KeyboardHost: AnyObject {
    var textDocumentProxy: UITextDocumentProxy { get }
    var hasFullAccess: Bool { get }
    /// A finger is on the suggestions, so they have to stay.
    var isPickingSuggestion: Bool { get }
    /// Something visible changed.
    func render()
}

/// What the keyboard does. The view controller draws whatever this says.
@MainActor
final class KeyboardModel {
    enum Shift { case off, on, locked }

    enum Panel {
        case keys, emoji, tone, translate
        case loading(WritingAction)
        case result(AIResult)
        case message(String, retry: WritingAction?)
        /// Asks before the text goes to this provider for the first time.
        case permission(AIRecipient, for: WritingAction)
    }

    private(set) var layer: KeyboardLayer = .letters
    private(set) var shift: Shift = .on
    private(set) var field: FieldKind = .text
    private(set) var returnLabel = "return"
    private(set) var layout: LetterLayout = .qwerty
    private(set) var showsNumberRow = false
    private(set) var panel: Panel = .keys
    /// Counts panel changes, so the view knows when to build a new one.
    private(set) var panelVersion = 0
    private(set) var suggestions: Suggestions = .none
    /// True while the bar shows words instead of writing tools.
    private(set) var showsSuggestions = false
    private(set) var recentEmoji: [String] = []

    var canUndo: Bool { undo != nil }
    /// The writing tools just replaced the suggestions on their own. A tap this soon was meant for a word, and must
    /// not send the text to the AI.
    var toolsJustCameBack: Bool { Date().timeIntervalSince(toolsCameBackAt) < 0.35 }

    private weak var host: KeyboardHost?
    private let settings = SharedSettings.shared
    private let feedback = Feedback()
    private let spelling = SpellChecker()

    private struct Undo {
        let inserted: String
        let original: String
        let isSelection: Bool
    }

    /// The last automatic correction. Delete right after it puts the typed word back.
    private struct Correction {
        let typed: String
        let inserted: String
    }

    private var undo: Undo?
    private var lastCorrection: Correction?
    private var aiTask: Task<Void, Never>?
    private var suggestionTask: Task<Void, Never>?
    /// True while text is being read or replaced, so typing can't get mixed into it.
    private var isEditingDocument = false
    private var autoCorrects = true
    private var suggestsWords = true
    private var toolsCameBackAt = Date.distantPast

    private var lastShiftTap = Date.distantPast
    private var isShiftHeld = false
    private var typedWhileShiftHeld = false
    /// The user tapped shift. The app's (late) text updates must not switch it back.
    private var shiftIsManual = false
    private var keyboardType: UIKeyboardType?
    private var lastKeyWasSpace = false
    private var lastSpaceCameFromSuggestion = false

    init(host: KeyboardHost) {
        self.host = host
    }

    private var proxy: UITextDocumentProxy? { host?.textDocumentProxy }
    private var before: String { proxy?.documentContextBeforeInput ?? "" }

    // MARK: Setup

    /// Called every time the keyboard comes up. Settings may have changed in the app.
    func start() {
        let hasFullAccess = host?.hasFullAccess ?? false
        feedback.isAllowed = hasFullAccess
        feedback.playsSound = settings.keyClickSound
        feedback.vibrates = settings.keyVibration
        if hasFullAccess { settings.keyboardLastSeen = Date() }

        layout = settings.letterLayout ?? LetterLayout.preferred(for: Locale.preferredLanguages)
        showsNumberRow = settings.showsNumberRow
        autoCorrects = settings.autoCorrects
        suggestsWords = settings.suggestsWords
        spelling.configure(layout: layout, languages: settings.typingLanguages, dictionary: settings.customDictionary)
        recentEmoji = UserDefaults.standard.stringArray(forKey: "recentEmoji") ?? []

        keyboardType = proxy?.keyboardType
        layer = startLayer
        fieldChanged()

        // The space bar uses the dictionaries too, so this doesn't depend on suggestions being on.
        Task { [weak self] in
            // After the keyboard has slid in.
            try? await Task.sleep(nanoseconds: 400_000_000)
            self?.spelling.warmUp()
        }
    }

    func load(_ lexicon: UILexicon) {
        spelling.load(lexicon)
    }

    func stop() {
        suggestionTask?.cancel()
        // Finish a cursor walk that's in progress, but drop the answer.
        aiTask?.cancel()
        if case .keys = panel { return }
        setPanel(.keys)
    }

    /// The text, the cursor or the whole field changed in the app.
    func fieldChanged() {
        guard !isEditingDocument else { return }
        returnLabel = Self.returnLabel(for: proxy?.returnKeyType)
        // Moving from a name field to a number field keeps the same keyboard open.
        if keyboardType != proxy?.keyboardType {
            keyboardType = proxy?.keyboardType
            layer = startLayer
        }
        field = Self.fieldKind(for: proxy?.keyboardType)
        updateAutoShift()
        scheduleSuggestions()
        host?.render()
    }

    private var startLayer: KeyboardLayer {
        switch proxy?.keyboardType {
        case .numberPad, .asciiCapableNumberPad: return .numberPad(decimal: false)
        case .decimalPad: return .numberPad(decimal: true)
        case .numbersAndPunctuation: return .numbers
        default: return .letters
        }
    }

    private static func returnLabel(for type: UIReturnKeyType?) -> String {
        switch type {
        case .go: return "go"
        case .google, .yahoo, .search: return "search"
        case .join: return "join"
        case .next: return "next"
        case .send: return "send"
        case .done: return "done"
        case .route: return "route"
        case .continue: return "continue"
        default: return "return"
        }
    }

    private static func fieldKind(for type: UIKeyboardType?) -> FieldKind {
        switch type {
        case .emailAddress: return .email
        case .URL, .webSearch: return .url
        case .twitter: return .social
        default: return .text
        }
    }

    // MARK: Typing

    func press(_ action: KeyAction) {
        switch action {
        case .character, .space: feedback.press(.character)
        case .backspace: feedback.press(.delete)
        default: feedback.press(.modifier)
        }
    }

    func tick() { feedback.tick() }

    func commit(_ action: KeyAction) {
        switch action {
        case .character(let character): type(character)
        case .space: space()
        case .enter: newline()
        case .backspace: backspace()
        case .letters: setLayer(.letters)
        case .numbers: setLayer(.numbers)
        case .symbols: setLayer(.symbols)
        case .emoji: setPanel(.emoji)
        case .shift, .globe: break
        }
    }

    private func type(_ character: String) {
        guard let proxy, beginTyping() else { return }
        let isUppercase = layer == .letters && shift != .off
        let text = isUppercase ? layout.uppercase(character) : character

        if TextRules.removesSpaceBefore(character) {
            if lastSpaceCameFromSuggestion, before.hasSuffix(" ") {
                proxy.deleteBackward()
            } else {
                applyCorrection(followedBy: text)
            }
        } else {
            lastCorrection = nil
        }
        proxy.insertText(text)

        shiftIsManual = false
        if isShiftHeld {
            typedWhileShiftHeld = true
        } else if shift == .on {
            shift = .off
        }
        if layer != .letters, text == "'" { layer = .letters }
        finishTyping()
    }

    /// Accents are already in the right case when they're shown.
    func insertAlternate(_ text: String) {
        guard let proxy, beginTyping() else { return }
        lastCorrection = nil
        proxy.insertText(text)
        shiftIsManual = false
        if shift == .on, !isShiftHeld { shift = .off }
        finishTyping()
    }

    func insertEmoji(_ emoji: String) {
        guard let proxy, beginTyping() else { return }
        feedback.press(.character)
        lastCorrection = nil
        proxy.insertText(emoji)
        recentEmoji = RecentEmoji.adding(emoji, to: recentEmoji)
        UserDefaults.standard.set(recentEmoji, forKey: "recentEmoji")
        finishTyping()
    }

    private func space() {
        guard let proxy, beginTyping() else { return }
        if lastKeyWasSpace, TextRules.doubleSpaceMakesPeriod(before: before) {
            proxy.deleteBackward()
            proxy.insertText(". ")
            lastCorrection = nil
            finishTyping()
            return
        }
        applyCorrection(followedBy: " ")
        proxy.insertText(" ")
        if layer == .numbers || layer == .symbols { layer = startLayer == .numbers ? .numbers : .letters }
        finishTyping(afterSpace: true)
    }

    private func newline() {
        guard let proxy, beginTyping() else { return }
        applyCorrection(followedBy: "\n")
        proxy.insertText("\n")
        // Return often sends the message, so there's nothing left to put back.
        lastCorrection = nil
        finishTyping()
    }

    private func backspace() {
        guard let proxy, beginTyping() else { return }
        if let correction = lastCorrection, before.hasSuffix(correction.inserted) {
            for _ in 0..<correction.inserted.count { proxy.deleteBackward() }
            proxy.insertText(correction.typed)
            spelling.reject(correction.typed)
        } else {
            proxy.deleteBackward()
        }
        lastCorrection = nil
        finishTyping()
    }

    /// Delete is being held down.
    func repeatDelete(step: Int) {
        guard let proxy, beginTyping() else { return }
        lastCorrection = nil
        let hasSelection = !(proxy.selectedText ?? "").isEmpty
        let count = DeleteRepeat.step(step).unit == .word && !hasSelection
            ? TextRules.wordDeleteCount(before: before)
            : 1
        for _ in 0..<count { proxy.deleteBackward() }
        feedback.press(.delete)
        finishTyping()
    }

    /// Dragging on the space bar.
    func moveCursor(_ steps: Int) {
        guard let proxy, !isEditingDocument else { return }
        lastCorrection = nil
        // Positions count UTF-16 units. Whole characters keep the cursor from landing inside an emoji.
        let context = steps < 0
            ? String((proxy.documentContextBeforeInput ?? "").suffix(-steps))
            : String((proxy.documentContextAfterInput ?? "").prefix(steps))
        let distance = max(context.utf16.count, 1)
        proxy.adjustTextPosition(byCharacterOffset: steps < 0 ? -distance : distance)
        feedback.tick()
    }

    /// How far up the space bar catches a tap that landed on `letter`.
    func spaceReach(over letter: String) -> CGFloat {
        // Addresses and links have no spaces.
        guard field == .text || field == .social, !isEditingDocument else { return 0 }
        let text = before
        let word = TextRules.currentWord(before: text)
        guard !word.isEmpty, !TextRules.isPartOfAddress(before: text) else { return 0 }
        return spelling.spaceReach(after: word, over: letter)
    }

    private func setLayer(_ new: KeyboardLayer) {
        guard layer != new else { return }
        layer = new
        if new == .letters { updateAutoShift() }
        host?.render()
    }

    /// Things that every key press ends, like the Undo button. Returns false while text is being replaced.
    private func beginTyping() -> Bool {
        guard !isEditingDocument else { return false }
        undo = nil
        return true
    }

    private func finishTyping(afterSpace: Bool = false) {
        lastKeyWasSpace = afterSpace
        lastSpaceCameFromSuggestion = false
        updateAutoShift()
        scheduleSuggestions()
        host?.render()
    }

    // MARK: Shift

    func shiftChanged(isDown: Bool) {
        if isDown {
            let now = Date()
            if now.timeIntervalSince(lastShiftTap) < 0.3 {
                shift = .locked
            } else {
                shift = shift == .off ? .on : .off
            }
            lastShiftTap = now
            shiftIsManual = true
            isShiftHeld = true
            typedWhileShiftHeld = false
        } else {
            isShiftHeld = false
            // Shift was held for one or more letters, so letting go ends it.
            if typedWhileShiftHeld, shift != .locked {
                shift = .off
                shiftIsManual = false
                updateAutoShift()
            }
        }
        host?.render()
    }

    private func updateAutoShift() {
        guard shift != .locked, !shiftIsManual, !isShiftHeld else { return }
        let mode: TextRules.Capitalization
        let wanted: UITextAutocapitalizationType = proxy?.autocapitalizationType ?? .sentences
        switch wanted {
        case .none: mode = .none
        case .words: mode = .words
        case .allCharacters: mode = .all
        default: mode = .sentences
        }
        shift = TextRules.shouldCapitalize(before: before, mode: mode) ? .on : .off
    }

    // MARK: Suggestions

    /// Links, addresses and fields that turned correction off are left alone.
    private var canSuggest: Bool {
        guard let proxy, field == .text || field == .social else { return false }
        return proxy.autocorrectionType != UITextAutocorrectionType.no
    }

    /// The word the cursor is at the end of, if it's one we may change.
    private var editableWord: String? {
        guard canSuggest else { return nil }
        // In the middle of a word there's no way to tell where it should end.
        if let next = proxy?.documentContextAfterInput?.first, TextRules.isWordCharacter(next) { return nil }
        let text = before
        let word = TextRules.currentWord(before: text)
        return word.isEmpty || TextRules.isPartOfAddress(before: text) ? nil : word
    }

    private func applyCorrection(followedBy text: String) {
        lastCorrection = nil
        guard autoCorrects, let proxy, let word = editableWord else { return }
        let correction = suggestions.typed == word ? suggestions.correction : spelling.correction(for: word)
        guard let correction, correction != word else { return }
        for _ in 0..<word.count { proxy.deleteBackward() }
        proxy.insertText(correction)
        lastCorrection = Correction(typed: word, inserted: correction + text)
    }

    /// Looking words up takes a few milliseconds, so it waits for a tiny pause instead of slowing every key.
    private func scheduleSuggestions() {
        suggestionTask?.cancel()
        guard suggestsWords || autoCorrects else { return }
        suggestionTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 70_000_000)
            guard !Task.isCancelled, let self else { return }
            var found = Suggestions.none
            if let word = editableWord { found = spelling.suggestions(for: word) }
            if !autoCorrects, let correction = found.correction {
                found = Suggestions(typed: found.typed, correction: nil, others: [correction] + found.others)
            }
            suggestions = found
            if suggestsWords, !found.items.isEmpty { showsSuggestions = true }
            host?.render()

            // Between words the bar stays put. After a pause the writing tools come back.
            guard showsSuggestions else { return }
            if found.items.isEmpty {
                try? await Task.sleep(nanoseconds: 900_000_000)
            } else {
                // Leave time to read the words and pick one. Reaching them with VoiceOver takes longer than any pause.
                if UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning { return }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
            while !Task.isCancelled, host?.isPickingSuggestion == true {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard !Task.isCancelled else { return }
            if !found.items.isEmpty { toolsCameBackAt = Date() }
            showTools()
        }
    }

    func showTools() {
        showsSuggestions = false
        host?.render()
    }

    func pick(_ item: Suggestions.Item) {
        guard let proxy, let word = editableWord, beginTyping() else { return }
        feedback.press(.character)
        lastCorrection = nil
        if item.text != word {
            for _ in 0..<word.count { proxy.deleteBackward() }
            proxy.insertText(item.text)
        } else {
            spelling.reject(word)
        }
        proxy.insertText(" ")
        suggestions = .none
        finishTyping(afterSpace: true)
        lastSpaceCameFromSuggestion = true
    }

    // MARK: Panels

    func setPanel(_ new: Panel) {
        panel = new
        panelVersion += 1
        if case .keys = new { updateAutoShift() }
        host?.render()
    }

    func closePanel() {
        aiTask?.cancel()
        aiTask = nil
        setPanel(.keys)
    }

    func pickLanguage(_ language: Language) {
        settings.translateTo = language
        perform(.translate(language))
    }

    /// The last used language first.
    var languages: [Language] {
        let preferred = settings.translateTo
        return [preferred] + Language.targets.filter { $0 != preferred }
    }

    // MARK: AI

    func perform(_ action: WritingAction) {
        guard let proxy, !isEditingDocument else { return }
        undo = nil
        suggestionTask?.cancel()
        // The tools are what's wanted now, also after closing the panel.
        showsSuggestions = false
        // Read it live, the user may have just turned Full Access on.
        guard host?.hasFullAccess == true else {
            setPanel(.message("""
            Turn on Full Access so GrammarPeace can reach the AI.

            Settings > General > Keyboard > Keyboards > GrammarPeace > Allow Full Access
            """, retry: nil))
            return
        }

        setPanel(.loading(action))
        aiTask?.cancel()
        // Block typing while the cursor walks through the field.
        isEditingDocument = true
        aiTask = Task { [weak self] in
            guard let self else { return }
            let capture = await DocumentText(proxy: proxy).capture()
            isEditingDocument = false
            if Task.isCancelled { return }
            let original = capture.text

            guard !original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                setPanel(.message("Type or select some text first, then tap a GrammarPeace button.", retry: nil))
                return
            }

            do {
                let answer = try await AIClient(settings: settings).run(action, on: original)
                if Task.isCancelled { return }
                let output = TextRules.keepingEdgeWhitespace(of: original, around: answer)
                guard output != original else {
                    setPanel(.message(action == .fix ? "Looks good. No mistakes found." : "No changes needed.", retry: nil))
                    return
                }

                let result = AIResult(
                    action: action,
                    original: original,
                    output: output,
                    isSelection: capture.isSelection,
                    segments: TextDiff.segments(old: original, new: output)
                )
                if settings.replaceInstantly {
                    await apply(result)
                } else {
                    setPanel(.result(result))
                }
            } catch {
                if Task.isCancelled { return }
                if error as? AIError == .permissionNeeded {
                    setPanel(.permission(settings.aiRecipient, for: action))
                } else {
                    setPanel(.message(error.localizedDescription, retry: action))
                }
            }
        }
    }

    /// The user agreed to send text to the AI, so go on with what they tapped.
    func allowAI(for action: WritingAction) {
        settings.isAIAllowed = true
        perform(action)
    }

    func apply(_ result: AIResult) async {
        guard let proxy, !isEditingDocument else { return }
        isEditingDocument = true
        let outcome = await DocumentText(proxy: proxy).replace(
            result.original, with: result.output, isSelection: result.isSelection
        )
        isEditingDocument = false

        switch outcome {
        case .replaced:
            undo = Undo(inserted: result.output, original: result.original, isSelection: result.isSelection)
            showsSuggestions = false
            setPanel(.keys)
        case .changed:
            setPanel(.message("The text changed since it was checked.", retry: result.action))
        case .refused:
            setPanel(.message("This app didn't let GrammarPeace replace the text. Tap Try again, then Copy, and paste it yourself.", retry: result.action))
        }
    }

    func copy(_ result: AIResult) {
        UIPasteboard.general.string = result.output
        setPanel(.keys)
    }

    func undoLastReplace() {
        guard let undo, let proxy, !isEditingDocument else { return }
        self.undo = nil
        isEditingDocument = true
        Task {
            let outcome = await DocumentText(proxy: proxy).replace(
                undo.inserted, with: undo.original, isSelection: undo.isSelection
            )
            isEditingDocument = false
            switch outcome {
            case .replaced: setPanel(.keys)
            case .changed: setPanel(.message("Couldn't undo because the text changed.", retry: nil))
            case .refused: setPanel(.message("This app didn't let GrammarPeace undo.", retry: nil))
            }
        }
    }
}
