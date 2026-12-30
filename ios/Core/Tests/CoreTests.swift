import XCTest
@testable import Core

final class KeyboardLayoutTests: XCTestCase {
    private let size = CGSize(width: 390, height: 216)

    private func geometry(_ change: (inout KeyboardGeometry.Options) -> Void = { _ in }) -> KeyboardGeometry {
        var options = KeyboardGeometry.Options()
        change(&options)
        return KeyboardGeometry(options: options, size: size)
    }

    func testEveryPointHitsAKey() {
        let layers: [KeyboardLayer] = [.letters, .numbers, .symbols, .numberPad(decimal: true)]
        for layout in LetterLayout.allCases {
            for layer in layers {
                for numberRow in [false, true] {
                    let g = geometry { $0.layer = layer; $0.layout = layout; $0.showsNumberRow = numberRow; $0.showsGlobe = numberRow }
                    for x in stride(from: -5.0, through: 395.0, by: 3) {
                        for y in stride(from: -30.0, through: 230.0, by: 5) {
                            XCTAssertNotNil(g.index(at: CGPoint(x: x, y: y)), "\(layout) \(layer) \(x),\(y)")
                        }
                    }
                }
            }
        }
    }

    func testKeysDoNotOverlapAndStayOnScreen() {
        for layout in LetterLayout.allCases {
            for field in [FieldKind.text, .email, .url, .social] {
                let slots = geometry { $0.layout = layout; $0.field = field; $0.showsGlobe = true }.slots
                for slot in slots {
                    XCTAssertGreaterThanOrEqual(slot.frame.minX, -0.01)
                    XCTAssertLessThanOrEqual(slot.frame.maxX, size.width + 0.01)
                    XCTAssertGreaterThan(slot.frame.width, 28, "\(layout) \(slot.action)")
                }
                for (i, a) in slots.enumerated() {
                    for b in slots[(i + 1)...] {
                        let shared = a.frame.intersection(b.frame)
                        XCTAssertLessThan(shared.width * shared.height, 0.01, "\(a.action) \(b.action)")
                    }
                }
            }
        }
    }

    func testEdgeOfSecondRowBelongsToA() {
        let g = geometry()
        XCTAssertEqual(g.slots[g.index(at: CGPoint(x: 1, y: 80))!].action, .character("a"))
        XCTAssertEqual(g.slots[g.index(at: CGPoint(x: 389, y: 80))!].action, .character("l"))
    }

    func testSpaceBarCatchesTapsJustAboveIt() {
        let g = geometry()
        let space = g.slots.first { $0.action == .space }!.hitFrame
        func distance(_ x: CGFloat, _ above: CGFloat) -> CGFloat? { g.spaceBar(justBelow: CGPoint(x: x, y: space.minY - above))?.distance }
        XCTAssertEqual(distance(space.midX, 5.4)!, 0.1, accuracy: 0.001)
        XCTAssertNil(distance(space.midX, 15), "the middle of the letter")
        XCTAssertNil(distance(space.midX, -1), "already on the bar")
        XCTAssertNil(distance(space.minX - 1, 5), "over the emoji key")
        XCTAssertNil(distance(space.maxX + 1, 5), "over return")
        XCTAssertNil(geometry { $0.layer = .numberPad(decimal: true) }.spaceBar(justBelow: CGPoint(x: 190, y: 150)))
    }

    func testSpaceReachDependsOnTheWord() {
        let missedSpace = SpaceReach.share(isWord: true, letterContinuesWord: false) // get|v
        let unknown = SpaceReach.share(isWord: false, letterContinuesWord: false) // kaan|v
        let either = SpaceReach.share(isWord: true, letterContinuesWord: true) // the|n
        XCTAssertEqual(missedSpace, SpaceReach.farthest)
        XCTAssertGreaterThan(missedSpace, unknown)
        XCTAssertGreaterThan(unknown, either)
        XCTAssertEqual(SpaceReach.share(isWord: false, letterContinuesWord: true), 0) // lo|v
    }

    func testTurkishCasing() {
        XCTAssertEqual(LetterLayout.turkish.uppercase("i"), "İ")
        XCTAssertEqual(LetterLayout.turkish.uppercase("ı"), "I")
        XCTAssertEqual(LetterLayout.qwerty.uppercase("i"), "I")
        XCTAssertEqual(LetterLayout.preferred(for: ["tr-TR", "en-US"]), .turkish)
        XCTAssertEqual(LetterLayout.preferred(for: ["en-US", "tr-TR"]), .qwerty)
    }
}

final class TextRulesTests: XCTestCase {
    func testSentenceCapitals() {
        func caps(_ text: String) -> Bool { TextRules.shouldCapitalize(before: text, mode: .sentences) }
        XCTAssertTrue(caps(""))
        XCTAssertTrue(caps("Hi. "))
        XCTAssertTrue(caps("Hi.\n"))
        XCTAssertTrue(caps("He said \"hi.\" "))
        XCTAssertFalse(caps("Hi"))
        XCTAssertFalse(caps("Hi "))
        XCTAssertFalse(caps("3."))
        XCTAssertFalse(caps("one, "))
    }

    func testDoubleSpace() {
        XCTAssertTrue(TextRules.doubleSpaceMakesPeriod(before: "done "))
        XCTAssertFalse(TextRules.doubleSpaceMakesPeriod(before: "done. "))
        XCTAssertFalse(TextRules.doubleSpaceMakesPeriod(before: "done"))
        XCTAssertFalse(TextRules.doubleSpaceMakesPeriod(before: " "))
    }

    func testCurrentWord() {
        XCTAssertEqual(TextRules.currentWord(before: "hello wor"), "wor")
        XCTAssertEqual(TextRules.currentWord(before: "I don't"), "don't")
        XCTAssertEqual(TextRules.currentWord(before: "'quoted"), "quoted")
        XCTAssertEqual(TextRules.currentWord(before: "hello "), "")
    }

    func testAddressesAreLeftAlone() {
        for text in ["me@exampel", "see https://teh", "www.teh", "exampel.co", "#teh", "@teh"] {
            XCTAssertTrue(TextRules.isPartOfAddress(before: text), text)
        }
        XCTAssertFalse(TextRules.isPartOfAddress(before: "Done. teh"))
    }

    func testWordDelete() {
        XCTAssertEqual(TextRules.wordDeleteCount(before: "hello world"), 5)
        XCTAssertEqual(TextRules.wordDeleteCount(before: "hello world  "), 7)
        XCTAssertEqual(TextRules.wordDeleteCount(before: "line one\n"), 1)
        XCTAssertEqual(TextRules.wordDeleteCount(before: "what?!"), 2)
        XCTAssertEqual(TextRules.wordDeleteCount(before: "a\n  "), 2)
        XCTAssertEqual(TextRules.wordDeleteCount(before: ""), 1)
        XCTAssertEqual(TextRules.wordDeleteCount(before: "hi 👍🏽"), 1)
        XCTAssertEqual(TextRules.wordDeleteCount(before: String(repeating: "x", count: 500)), 40)
    }

    /// The old keyboard removed one character every 0.08s after 0.45s, so 100 words took almost a minute.
    func testHoldingDeleteClearsAMessageQuickly() {
        var text = String(repeating: "word ", count: 100)
        var time = DeleteRepeat.initialDelay, step = 0
        text.removeLast()
        while !text.isEmpty {
            let next = DeleteRepeat.step(step)
            text.removeLast(min(text.count, next.unit == .word ? TextRules.wordDeleteCount(before: text) : 1))
            time += next.interval
            step += 1
        }
        XCTAssertLessThan(time, 9)
    }

    func testEdgeWhitespace() {
        XCTAssertEqual(TextRules.keepingEdgeWhitespace(of: " hello \n", around: "Hello."), " Hello. \n")
        XCTAssertEqual(TextRules.keepingEdgeWhitespace(of: "  ", around: "x"), "  ")
    }
}

final class MinimalEditTests: XCTestCase {
    private func apply(_ edit: MinimalEdit, to old: String) -> String {
        String(old.dropLast(edit.keptSuffix.count).dropLast(edit.deleteCount)) + edit.insert + edit.keptSuffix
    }

    func testRebuildsTheNewText() {
        let samples = ["", "a", "aa", "hello", "hello world", "Hello, world!", "👍🏽 ok 👨‍👩‍👧", "aaaaaaaa", "ab ab ab",
                       "me and him goes to the store yesterday and it was nice",
                       "He and I went to the store yesterday and it was nice"]
        for old in samples {
            for new in samples {
                for minimum in [1, 24] {
                    XCTAssertEqual(apply(MinimalEdit(from: old, to: new, minimumSuffix: minimum), to: old), new)
                }
            }
        }
    }

    func testOnlyTouchesTheMistake() {
        let tail = " and the rest of this long message is already fine."
        let edit = MinimalEdit(from: "I has a dog" + tail, to: "I have a dog" + tail)
        XCTAssertEqual(edit.deleteCount, 1)
        XCTAssertEqual(edit.insert, "ve")
    }
}

final class AutoCorrectTests: XCTestCase {
    private let auto = AutoCorrect()

    func testFixesSlips() {
        XCTAssertEqual(auto.correction(for: "teh", guesses: ["the", "ten", "tech"], english: true), "the")
        XCTAssertEqual(auto.correction(for: "Teh", guesses: ["the"], english: true), "The")
        XCTAssertEqual(auto.correction(for: "helko", guesses: ["hello", "helot"], english: true), "hello")
        XCTAssertEqual(auto.correction(for: "tommorow", guesses: ["tomorrow"], english: true), "tomorrow")
        XCTAssertEqual(auto.correction(for: "guzel", guesses: ["güzel"], english: false), "güzel")
    }

    func testContractions() {
        XCTAssertEqual(auto.correction(for: "dont", guesses: [], english: true), "don't")
        XCTAssertEqual(auto.correction(for: "Dont", guesses: [], english: true), "Don't")
        XCTAssertEqual(auto.correction(for: "i", guesses: [], english: true), "I")
        XCTAssertNil(auto.correction(for: "i", guesses: [], english: false))
    }

    func testLeavesUnsureWordsAlone() {
        XCTAssertNil(auto.correction(for: "kaan", guesses: ["khan's", "clang", "canoe"], english: true))
        XCTAssertNil(auto.correction(for: "NASAA", guesses: ["NASA"], english: true))
        XCTAssertNil(auto.correction(for: "iPhoen", guesses: ["iPhone"], english: true))
        XCTAssertNil(auto.correction(for: "abc1", guesses: ["abc"], english: true))
        XCTAssertNil(auto.correction(for: "xqzt", guesses: ["quiet", "exit"], english: true))
        XCTAssertNil(auto.correction(for: "hello", guesses: [], english: true))
    }

    func testSuggestionsPutCorrectionInTheMiddle() {
        let s = Suggestions(typed: "teh", correction: "the", others: ["the", "tech", "ten"])
        XCTAssertEqual(s.items.map(\.text), ["teh", "the", "tech"])
        XCTAssertEqual(s.items.map(\.isCorrection), [false, true, false])
        XCTAssertEqual(Suggestions(typed: "wor", correction: nil, others: ["work", "word", "world", "worn"]).items.count, 3)
    }

    func testCommonCompletionsComeBeforeGuesses() {
        let others = Suggestions.ordered(completions: ["Help", "Hello", "Helot"], guesses: ["Hey", "Her"])
        XCTAssertEqual(others, ["Help", "Hello", "Hey", "Her", "Helot"])
        XCTAssertEqual(Suggestions(typed: "Hel", correction: "Her", others: others).items.map(\.text), ["Hel", "Her", "Help"])
    }

    func testCompletionsPutCommonWordsFirst() {
        XCTAssertEqual(Suggestions.ranked(["thank", "that", "the", "theatre", "thaw"], for: "Th", english: true).first, "The")
        XCTAssertEqual(Suggestions.ranked(["help", "help", "hello", "hell"], for: "hel", english: true), ["help", "hello", "hell"])
        XCTAssertEqual(CommonWords.completions(for: "tomor"), ["tomorrow"])
    }
}

final class TextDiffTests: XCTestCase {
    func testSegmentsRebuildBothTexts() {
        let old = "me and him goes to the store", new = "He and I go to the store."
        let segments = TextDiff.segments(old: old, new: new)
        XCTAssertEqual(segments.filter { $0.kind != .added }.map(\.text).joined(), old)
        XCTAssertEqual(segments.filter { $0.kind != .removed }.map(\.text).joined(), new)
    }

    func testLongTextWithOneMistakeIsStillHighlighted() {
        let filler = String(repeating: "some words here ", count: 400)
        let segments = TextDiff.segments(old: filler + "teh end " + filler, new: filler + "the end " + filler)
        XCTAssertEqual(segments.filter { $0.kind == .added }.map(\.text), ["the"])
    }
}

final class AIWireTests: XCTestCase {
    func testClaudeSkipsThinkingAndRejectsCutOffAnswers() throws {
        let ok: [String: Any] = ["stop_reason": "end_turn", "content": [["type": "thinking", "thinking": ""], ["type": "text", "text": " Hi. "]]]
        XCTAssertEqual(try AIWire.claudeText(ok), "Hi.")
        XCTAssertThrowsError(try AIWire.claudeText(["stop_reason": "max_tokens", "content": []])) { XCTAssertEqual($0 as? AIError, .tooLong) }
    }

    func testChatAnswers() throws {
        func answer(_ text: String, _ finish: String = "stop") -> [String: Any] {
            ["choices": [["finish_reason": finish, "message": ["content": text]]]]
        }
        XCTAssertEqual(try AIWire.chatText(answer("<think>hm</think>\n<text>\nHi.\n</text>"), provider: "X"), "Hi.")
        // Notes around the text must not end up in the message.
        XCTAssertEqual(try AIWire.chatText(answer("Here you go:\n<text>Hi.\n\nBye.</text>\n\nNote: I left it."), provider: "X"), "Hi.\n\nBye.")
        XCTAssertEqual(try AIWire.chatText(answer("Hi."), provider: "X"), "Hi.")
        // It changed its mind halfway.
        XCTAssertEqual(try AIWire.chatText(answer("<text>Hi</text>\n\nWait, I need to be careful.\n\n<text>Hi.</text>"), provider: "X"), "Hi.")
        XCTAssertThrowsError(try AIWire.chatText(answer("Hi", "length"), provider: "X"))
        XCTAssertThrowsError(try AIWire.chatText(answer("  "), provider: "X"))
    }

    func testThinkingInTheAnswerIsNotAFix() {
        let original = "since they getvalngv togethercvery well"
        XCTAssertTrue(AIWire.isPlausibleFix("since they get along together very well", of: original))
        XCTAssertFalse(AIWire.isPlausibleFix("""
        since they getvalngv togethercvery well

        Wait, I need to be careful. That looks like a garbled version of "get along together very well". The safest fix is:

        since they get along together very well
        """, of: original))
        XCTAssertTrue(AIWire.isPlausibleFix("Are you okay?", of: "r u ok"))
    }

    func testPromptsKeepDictionaryWordsAndLanguage() {
        let words = ["Mikla", "Kaan"]
        for prompt in [
            Prompts.grammar("a", language: .auto, dictionary: words),
            Prompts.tone("a", tone: .clear, dictionary: words),
            Prompts.translate("a", to: .es, dictionary: words),
        ] {
            XCTAssertTrue(prompt.system.contains("\n- Spell these words exactly like this, with the same capital and small letters, even if they look like names or typos, and never translate them: Mikla, Kaan\n"))
        }
        XCTAssertFalse(Prompts.tone("a", tone: .clear, dictionary: []).system.contains("exactly like this"))
        // Someone with English picked can still write in Turkish.
        for language in [Language.auto, .en] {
            XCTAssertTrue(Prompts.grammar("a", language: language, dictionary: []).system.contains("Never translate."))
        }
    }

    func testAlmostFinishedCommonWordBeatsRareGuess() {
        let autoCorrect = AutoCorrect()
        XCTAssertEqual(autoCorrect.correction(for: "tomorr", guesses: ["Timor", "tumor"], english: true), "tomorrow")
        XCTAssertEqual(autoCorrect.correction(for: "Tomorr", guesses: ["Timor"], english: true), "Tomorrow")
        // Common guesses, names nobody was halfway through and other languages stay as they were.
        XCTAssertEqual(autoCorrect.correction(for: "peopke", guesses: ["people"], english: true), "people")
        XCTAssertEqual(autoCorrect.correction(for: "londn", guesses: ["London"], english: true), "London")
        XCTAssertEqual(autoCorrect.correction(for: "tomorr", guesses: ["Timor"], english: false), "Timor")
        XCTAssertNil(autoCorrect.correction(for: "tomorr", guesses: [], english: true))
    }

    func testPermissionIsPerProviderAndSaysWhatIsSent() {
        let anthropic = AIRecipient(provider: .claude)
        let openRouter = AIRecipient(provider: .openrouter)
        let server = AIRecipient(provider: .openai, customServer: "http://MyMac.local:11434/v1")
        let ids = [anthropic, AIRecipient(provider: .openai), openRouter, server].map(\.id)
        XCTAssertEqual(Set(ids).count, 4)
        // Another port or path on the same computer doesn't ask again, another computer does.
        XCTAssertEqual(server.id, AIRecipient(provider: .openai, customServer: "http://mymac.local/api").id)
        XCTAssertNotEqual(server.id, AIRecipient(provider: .openai, customServer: "https://example.com/v1").id)

        XCTAssertEqual(anthropic.question, "Send your text to Anthropic?")
        XCTAssertEqual(server.question, "Send your text to mymac.local?")
        XCTAssertTrue(openRouter.explanation.contains("passes it on"))
        for recipient in [anthropic, openRouter, server] {
            XCTAssertTrue(recipient.explanation.contains("custom dictionary"))
        }
    }

    func testBodies() {
        let prompt = Prompts.grammar("is it ok?", language: .auto, dictionary: ["Mikla"])
        XCTAssertEqual(prompt.user, "<text>\nis it ok?\n</text>")
        XCTAssertTrue(prompt.system.contains("Mikla"))
        let claude = AIWire.claudeBody(prompt, model: "m", defaultModel: "m", maxTokens: 5)
        XCTAssertNotNil(claude["output_config"])
        XCTAssertNil(AIWire.claudeBody(prompt, model: "other", defaultModel: "m", maxTokens: 5)["output_config"])
        XCTAssertNotNil(AIWire.chatBody(prompt, model: "gpt-5-nano", maxTokens: 5, isOpenAI: true)["max_completion_tokens"])
        XCTAssertNil(AIWire.chatBody(prompt, model: "gpt-5-nano", maxTokens: 5, isOpenAI: false)["reasoning_effort"])
    }
}
