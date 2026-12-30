import UIKit

/// Reads and replaces the text in the host app's field.
///
/// iOS only gives a keyboard the text near the cursor, so to read a whole message
/// we walk the cursor to the end, then step backwards collecting chunks.
@MainActor
struct DocumentText {
    let proxy: UITextDocumentProxy

    private let maxCharacters = 8000

    struct Capture {
        let text: String
        let isSelection: Bool
    }

    /// Returns the selected text, or the whole field when nothing is selected.
    func capture(ignoringSelection: Bool = false) async -> Capture {
        if !ignoringSelection, let selected = proxy.selectedText, !selected.isEmpty {
            return Capture(text: selected, isSelection: true)
        }

        await moveToEnd()
        let canReachEnd = (proxy.documentContextAfterInput ?? "").isEmpty
        var text = await readBackwards()
        // The cursor goes back by as much as was read, so if it's not at the end again, something was missed.
        for _ in 0..<2 where canReachEnd {
            if await waitUntil(timeout: 200, { (proxy.documentContextAfterInput ?? "").isEmpty && shows(text) }) { break }
            await moveToEnd()
            text = await readBackwards()
        }
        return Capture(text: text, isSelection: false)
    }

    /// Reads from the cursor to the start of the field, and puts the cursor back.
    private func readBackwards() async -> String {
        var collected = ""
        var steps = 0
        while steps < 300, collected.count < maxCharacters {
            steps += 1
            // Right after a move, apps can report nothing for a moment. Taking that as the start would skip a character.
            await waitUntil(timeout: 80) { !(proxy.documentContextBeforeInput ?? "").isEmpty }
            let before = proxy.documentContextBeforeInput ?? ""
            if !before.isEmpty {
                collected = before + collected
                guard await move(by: -before.utf16.count) else { break }
            } else if await move(by: -1, timeout: 80) {
                // Some apps report nothing at the start of a paragraph even though there's more above it.
                // If they don't show the character that was just passed either, it's the line break.
                collected = String(proxy.documentContextAfterInput?.first ?? "\n") + collected
            } else {
                break
            }
        }

        // Put the cursor back where the text ends.
        if !collected.isEmpty {
            await move(by: collected.utf16.count)
        }
        return collected
    }

    enum Outcome {
        case replaced
        /// The field no longer holds the text, so nothing was touched.
        case changed
        /// The app didn't take the deletes, so nothing new was typed.
        case refused
    }

    /// Replaces `original` with `replacement`, but never deletes text the user changed in the meantime,
    /// and never types the new text while the old one is still there.
    func replace(_ original: String, with replacement: String, isSelection: Bool) async -> Outcome {
        guard !original.isEmpty else { return .changed }
        if isSelection {
            if proxy.selectedText == original {
                return await replaceSelection(original, with: replacement)
            }
            // Selection is gone but the cursor is still right after the text (for example on Undo).
            let before = proxy.documentContextBeforeInput ?? ""
            guard before.hasSuffix(original) else { return .changed }
            return await rewrite(before, to: before.dropLast(original.count) + replacement)
        }

        // Read the field again and only replace if it still matches exactly.
        guard await capture(ignoringSelection: true).text == original else { return .changed }
        return await rewrite(original, to: replacement)
    }

    /// Typing over a selection replaces it. Some apps still report a selection they already dropped though,
    /// and then the new text lands next to the old one, which has to go.
    private func replaceSelection(_ original: String, with replacement: String) async -> Outcome {
        let oldBefore = proxy.documentContextBeforeInput ?? ""
        let oldAfter = proxy.documentContextAfterInput ?? ""
        proxy.insertText(replacement)
        await waitUntil { proxy.selectedText == nil && (proxy.documentContextBeforeInput ?? "") != oldBefore }

        let before = proxy.documentContextBeforeInput ?? ""
        let after = proxy.documentContextAfterInput ?? ""
        if after.hasPrefix(original), !oldAfter.hasPrefix(original) {
            await move(by: original.utf16.count)
            return await rewrite(before + original, to: before)
        }
        // A long replacement can fill everything the app shows, so look in front of it.
        var isInFront = false
        var head = String(before.dropLast(replacement.count))
        if !before.hasSuffix(replacement) || head.isEmpty {
            isInFront = await move(by: -replacement.utf16.count)
            head = isInFront ? proxy.documentContextBeforeInput ?? "" : ""
        }
        let isLeftOver = !head.isEmpty && !oldBefore.hasSuffix(head) && (head.hasSuffix(original) || original.hasSuffix(head))
        guard isLeftOver else {
            if isInFront { await move(by: replacement.utf16.count) }
            return .replaced
        }
        if !isInFront { await move(by: -replacement.utf16.count) }
        let isGone = await delete(original.count, from: head.hasSuffix(original) ? head : original)
        await move(by: replacement.utf16.count)
        return isGone ? .replaced : .refused
    }

    /// Changes only the part that's different. `old` is the text right before the cursor.
    private func rewrite(_ old: String, to new: String) async -> Outcome {
        var edit = MinimalEdit(from: old, to: new)
        if !edit.keptSuffix.isEmpty {
            let isInPlace = await move(by: -edit.keptSuffix.utf16.count) && shows(String(old.dropLast(edit.keptSuffix.count)))
            if !isInPlace {
                // The app didn't move the cursor as asked, so the ending has to be typed again.
                await moveToEnd()
                edit = MinimalEdit(from: old, to: new, minimumSuffix: .max)
            }
        }
        guard await delete(edit.deleteCount, from: String(old.dropLast(edit.keptSuffix.count))) else {
            await move(by: edit.keptSuffix.utf16.count)
            return .refused
        }
        if !edit.insert.isEmpty { proxy.insertText(edit.insert) }
        if !edit.keptSuffix.isEmpty {
            await pause(milliseconds: 60) // Lets the app take in the typed text before the cursor moves again.
            await move(by: edit.keptSuffix.utf16.count)
        }
        return .replaced
    }

    /// Deletes the last `count` characters of `text`, which is what's before the cursor, and makes sure they're gone.
    /// Some apps drop deletes that come in fast, so this slows down when that happens.
    /// Returns false, with the text as it was, if the app doesn't take them at all.
    private func delete(_ count: Int, from text: String) async -> Bool {
        let all = Array(text)
        let goal = max(0, all.count - count)
        var left = all.count
        var batch = 1 // A single one first, to see if the app takes it.
        var largestBatch = 64
        var timeout = 1000
        var failures = 0
        while left > goal {
            let size = min(batch, left - goal)
            // deleteBackward removes one visible character, so this counts Characters, not UTF-16 units.
            for _ in 0..<size { proxy.deleteBackward() }
            let start = Date()
            if await waitUntil(timeout: timeout, { shows(String(all[..<(left - size)])) }) {
                if left == all.count { timeout = max(150, Int(Date().timeIntervalSince(start) * 5000)) }
                left -= size
                failures = 0
                batch = min(batch * 4, largestBatch)
                continue
            }
            failures += 1
            largestBatch = max(1, size / 4)
            batch = largestBatch
            // See how far it got. A delete that arrives late can also go too far.
            if let reached = (0...left).last(where: { shows(String(all[..<$0])) }) { left = reached }
            if left < goal {
                proxy.insertText(String(all[left..<goal]))
                return true
            }
            if failures == 4 {
                if left < all.count { proxy.insertText(String(all[left...])) }
                return false
            }
        }
        return true
    }

    /// True if the app reports `text` before the cursor. Apps only show the end of it,
    /// and some show nothing at the start of a paragraph.
    private func shows(_ text: String) -> Bool {
        let before = proxy.documentContextBeforeInput ?? ""
        return before.isEmpty ? text.isEmpty || text.last?.isNewline == true : text.hasSuffix(before)
    }

    @discardableResult
    private func waitUntil(timeout: Int = 500, _ condition: () -> Bool) async -> Bool {
        for _ in 0..<(timeout / 10) {
            if condition() { return true }
            await pause(milliseconds: 10)
        }
        return condition()
    }

    private func moveToEnd() async {
        var steps = 0
        while steps < 300 {
            steps += 1
            let after = proxy.documentContextAfterInput ?? ""
            let moved = after.isEmpty ? await move(by: 1, timeout: 80) : await move(by: after.utf16.count)
            guard moved else { break }
        }
    }

    /// Moves the cursor by UTF-16 units (what UIKit text positions use, an emoji is 2+)
    /// and waits until the host app reports the new context.
    /// Without this we could read the old context twice and duplicate text.
    /// Returns false if the context never changed (the host ignored the move).
    @discardableResult
    private func move(by offset: Int, timeout: Int = 500) async -> Bool {
        guard offset != 0 else { return true }
        let oldBefore = proxy.documentContextBeforeInput
        let oldAfter = proxy.documentContextAfterInput
        proxy.adjustTextPosition(byCharacterOffset: offset)

        for _ in 0..<(timeout / 10) {
            await pause(milliseconds: 10)
            if proxy.documentContextBeforeInput != oldBefore || proxy.documentContextAfterInput != oldAfter {
                return true
            }
        }
        return false
    }

    /// A sleep that ignores task cancellation. Cancelling halfway through a cursor walk
    /// must not turn the waits into no-ops, or the cursor ends up in the wrong place.
    private func pause(milliseconds: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(milliseconds)) {
                continuation.resume()
            }
        }
    }
}
