// Reads text from fields and editors on the page, and puts new text back.
var GP_EDITING = (() => {
  const FIELD_TYPES = new Set(['text', 'search', 'url', 'tel']);
  const wait = ms => new Promise(resolve => setTimeout(resolve, ms));

  const isField = el => el instanceof HTMLTextAreaElement ||
    (el instanceof HTMLInputElement && FIELD_TYPES.has(el.type));

  // The focused element, also when it's inside a web component.
  function activeElement() {
    let el = document.activeElement;
    while (el?.shadowRoot?.activeElement) el = el.shadowRoot.activeElement;
    return el;
  }

  // The outermost editable element around a node, or null.
  function editorAround(node) {
    let el = node?.nodeType === Node.ELEMENT_NODE ? node : node?.parentElement;
    if (!el?.isContentEditable) return null;
    while (el.parentElement?.isContentEditable) el = el.parentElement;
    return el;
  }

  function selectionFor(el) {
    const root = el?.getRootNode?.();
    return (root instanceof ShadowRoot && root.getSelection?.()) || window.getSelection();
  }

  // Plain text of an editor plus where each piece of it lives, so changes can go back to the exact spot.
  function readEditor(editor) {
    const pieces = [];
    let text = '';
    let lastBlock = null;
    const blockOf = node => {
      let el = node.parentElement;
      while (el && el !== editor && getComputedStyle(el).display.startsWith('inline')) el = el.parentElement;
      return el;
    };
    const walker = document.createTreeWalker(editor, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT, node => {
      if (node.nodeType === Node.TEXT_NODE) return node.data ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP;
      // Chips, buttons and placeholders inside an editor aren't the user's text.
      if (node.getAttribute('contenteditable') === 'false') return NodeFilter.FILTER_REJECT;
      return node.tagName === 'BR' ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP;
    });
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      const block = blockOf(node);
      if (lastBlock && block !== lastBlock) text += '\n';
      lastBlock = block;
      if (node.nodeType === Node.TEXT_NODE) {
        pieces.push({ node, start: text.length, end: text.length + node.length });
        text += node.data.replace(/\u00a0/g, ' ');
      } else if (node.nextSibling) {
        // A <br> at the end of a block only keeps an empty line open.
        text += '\n';
      }
    }
    return { text, pieces };
  }

  function offsetsIn(pieces, range) {
    let start = null;
    let end = null;
    for (const piece of pieces) {
      if (!range.intersectsNode(piece.node)) continue;
      const from = piece.node === range.startContainer ? range.startOffset : 0;
      const to = piece.node === range.endContainer ? range.endOffset : piece.node.length;
      if (to <= from) continue;
      start ??= piece.start + from;
      end = piece.start + to;
    }
    return start === null ? null : { start, end };
  }

  // What the user selected. With `wholeField`, a field without a selection counts as fully selected.
  function read({ wholeField = false } = {}) {
    const el = activeElement();
    if (isField(el)) {
      let { selectionStart: start, selectionEnd: end } = el;
      if (start === end) {
        if (!wholeField) return null;
        start = 0;
        end = el.value.length;
      }
      const text = el.value.slice(start, end);
      return text.trim() ? { kind: 'field', el, start, end, text, editable: !el.readOnly && !el.disabled } : null;
    }
    // Passwords, email addresses, numbers.
    if (el instanceof HTMLInputElement) return null;

    const selection = selectionFor(el);
    const range = selection?.rangeCount ? selection.getRangeAt(0) : null;
    if (range && !range.collapsed) {
      const editor = editorAround(range.commonAncestorContainer);
      if (editor) {
        const { text, pieces } = readEditor(editor);
        const offsets = offsetsIn(pieces, range);
        const selected = offsets && text.slice(offsets.start, offsets.end);
        return selected?.trim() ? { kind: 'editor', el: editor, ...offsets, text: selected, editable: true } : null;
      }
      const text = selection.toString();
      return text.trim() ? { kind: 'page', text: text.trim(), editable: false } : null;
    }

    const editor = wholeField && editorAround(el);
    if (!editor) return null;
    const { text } = readEditor(editor);
    return text.trim() ? { kind: 'editor', el: editor, start: 0, end: text.length, text, editable: true } : null;
  }

  // Puts `next` where `target` was read from. Resolves to { ok, undo } where `undo` is a target and text
  // that bring the old text back, or { ok: false, reason }.
  async function replace(target, next) {
    if (!target.editable) return { ok: false, reason: 'readonly' };
    if (!target.el.isConnected) return { ok: false, reason: 'changed' };
    if (target.el instanceof HTMLInputElement) next = next.replace(/\s*\n\s*/g, ' ');
    const reason = target.kind === 'field' ? replaceInField(target, next) : await replaceInEditor(target, next);
    if (reason) return { ok: false, reason };
    // Undoing by replacing again works in every editor. The browser's own undo confuses the ones with their own history.
    return { ok: true, undo: { target: { ...target, text: next, end: target.start + next.length }, text: target.text } };
  }

  // Both of these return why it didn't work, or null.
  function replaceInField({ el, start, end, text }, next) {
    if (el.value.slice(start, end) !== text) return 'changed';
    const expected = el.value.slice(0, start) + next + el.value.slice(end);
    if (el.maxLength >= 0 && expected.length > el.maxLength) return 'long';

    el.focus({ preventScroll: true });
    el.setSelectionRange(start, end);
    // The old command is still the only way to edit that keeps Ctrl+Z working and that React notices.
    if (next) document.execCommand('insertText', false, next);
    else document.execCommand('delete');
    if (el.value !== expected) {
      const prototype = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
      Object.getOwnPropertyDescriptor(prototype, 'value').set.call(el, expected);
      el.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertReplacementText', data: next }));
    }
    el.dispatchEvent(new Event('change', { bubbles: true }));
    el.setSelectionRange(start + next.length, start + next.length);
    return el.value === expected ? null : 'blocked';
  }

  const squash = text => text.replace(/\s+/g, ' ').trim();

  async function replaceInEditor({ el, start, end, text: original }, next) {
    const before = readEditor(el).text;
    if (before.slice(start, end) !== original) return 'changed';
    const head = before.slice(0, start);
    const tail = before.slice(end);
    const isDone = async () => {
      await wait(40);
      return squash(readEditor(el).text) === squash(head + next + tail);
    };
    el.focus({ preventScroll: true });

    // Changing only the words that differ keeps bold, links, mentions and paragraphs.
    // A full rewrite changes nearly every word, so neighbours are joined to keep it quick.
    let edits = editsBetween(original, next);
    if (edits.length > 40) edits = editsBetween(original, next, true);
    if (edits.length <= 60 && edits.every(edit => !edit.crossesLines)) {
      // Last one first, so the positions of the others stay right.
      for (const edit of edits.reverse()) {
        if (!await select(el, start + edit.start, start + edit.end)) break;
        const text = readEditor(el).text;
        insert(el, edit.insert);
        // Editors need a moment to take in a change, and those built on React to draw it.
        // The next one would land in the wrong place before that.
        let tries = 20;
        do await wait(8); while (--tries && readEditor(el).text === text);
      }
      if (await isDone()) return null;
    }

    // Otherwise the whole piece at once. Whatever the first try left in between gets replaced too.
    for (const attempt of [paste, insert]) {
      const now = readEditor(el).text;
      if (!now.startsWith(head) || !now.endsWith(tail)) return 'blocked';
      if (!await select(el, start, now.length - tail.length)) return 'blocked';
      attempt(el, next);
      if (await isDone()) return null;
    }
    return 'blocked';
  }

  const isDraft = editor => editor.matches('.public-DraftEditor-content, .DraftEditor-root *');

  // Replaces the current selection.
  function insert(editor, text) {
    // Lexical and Slate keep their own copy of the text and learn about edits from this event.
    // They cancel it when they've handled it. In plain editors it does nothing.
    const range = selectionFor(editor).getRangeAt(0);
    const event = new InputEvent('beforeinput', {
      bubbles: true, cancelable: true, composed: true,
      inputType: text ? 'insertReplacementText' : 'deleteContentBackward', data: text || null,
      targetRanges: [new StaticRange(range)]
    });
    if (!focusedPart(editor).dispatchEvent(event)) return;
    // Draft.js (used by X) only takes text from typing and pasting.
    if (text && isDraft(editor)) paste(editor, text);
    else if (text) document.execCommand('insertText', false, text);
    else document.execCommand('delete');
  }

  function paste(editor, text) {
    const clipboardData = new DataTransfer();
    clipboardData.setData('text/plain', text);
    focusedPart(editor).dispatchEvent(new ClipboardEvent('paste', { bubbles: true, cancelable: true, composed: true, clipboardData }));
  }

  // Where a real event would start: the element the cursor is in.
  function focusedPart(editor) {
    const node = selectionFor(editor).anchorNode;
    const el = node?.nodeType === Node.ELEMENT_NODE ? node : node?.parentElement;
    return el && editor.contains(el) ? el : editor;
  }

  // Selects characters `start` to `end` of the editor's text. Reads the editor again every time,
  // because editors like Lexical swap their elements after each change.
  async function select(editor, start, end) {
    const { pieces } = readEditor(editor);
    const first = pieces.find(piece => (start === end ? start <= piece.end : start < piece.end) && start >= piece.start);
    const last = start === end ? first : pieces.findLast(piece => end > piece.start && end <= piece.end);
    if (!first || !last) return false;
    const range = document.createRange();
    range.setStart(first.node, start - first.start);
    range.setEnd(last.node, end - last.start);
    const selection = selectionFor(editor);
    selection.removeAllRanges();
    selection.addRange(range);
    // Editors follow the selection through an event that comes a moment later.
    await wait(12);
    return true;
  }

  // The changes from one text to another as { start, end, insert } in the old text's positions.
  // `join` turns changes with only a space between them into one.
  function editsBetween(before, after, join = false) {
    const edits = [];
    let position = 0;
    let gap = '';
    for (const part of GP.diff(before, after)) {
      if (part.type === 'same') {
        position += part.text.length;
        gap = part.text;
        continue;
      }
      const last = edits[edits.length - 1];
      let edit = last;
      if (last && last.end === position) {
        // Directly after the previous change.
      } else if (join && last && /^[^\S\n]+$/.test(gap)) {
        last.end = position;
        last.insert += gap;
      } else {
        edit = { start: position, end: position, insert: '' };
        edits.push(edit);
      }
      if (part.type === 'remove') {
        position += part.text.length;
        edit.end = position;
      } else {
        edit.insert += part.text;
      }
    }
    for (const edit of edits) {
      edit.crossesLines = edit.insert.includes('\n') || before.slice(edit.start, edit.end).includes('\n');
    }
    return edits;
  }

  return { read, replace, editsBetween, activeElement };
})();
