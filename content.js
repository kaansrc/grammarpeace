// The ✌️ button and the panel on web pages.
(() => {
  // The page may already have it, for example when it's added again after installing.
  if (globalThis.__grammarPeaceLoaded) return;
  globalThis.__grammarPeaceLoaded = true;

  const { LANGUAGES, TONES } = GP;
  const TABS = {
    fix: 'Fix', improve: 'Improve', tone: 'Tone', translate: 'Translate', history: 'History', more: 'More'
  };
  const PROGRESS = {
    fix: 'Checking your text...', improve: 'Improving your text...',
    tone: 'Rewriting your text...', translate: 'Translating your text...'
  };
  const HISTORY_LIMIT = 20;
  const isTop = window === window.top;
  const isGoogleDocs = location.hostname === 'docs.google.com';
  const isMac = /mac/i.test(navigator.platform);

  const settings = {
    theme: 'system', showButton: 'always', disabledSites: [], defaultGrammarLang: 'auto', defaultTone: 'professional',
    defaultFromLang: 'auto', defaultToLang: 'en', presets: []
  };

  let ui = null; // { host, layer }
  let trigger = null;
  let panel = null; // The open panel's state, see openPanel().
  let toastTimer = 0;

  // MARK: Settings

  const isAlive = () => Boolean(chrome.runtime?.id);

  function loadSettings() {
    chrome.storage.sync.get(settings).then(saved => {
      Object.assign(settings, saved);
      applyTheme();
    }).catch(() => {});
  }

  chrome.storage.onChanged.addListener((changes, area) => {
    if (area !== 'sync') return;
    for (const [name, { newValue }] of Object.entries(changes)) {
      if (name in settings && newValue !== undefined) settings[name] = newValue;
    }
    applyTheme();
    if (!buttonAllowed()) hideTrigger();
  });

  const systemDark = matchMedia('(prefers-color-scheme: dark)');
  systemDark.addEventListener('change', applyTheme);

  function applyTheme() {
    const dark = settings.theme === 'dark' || (settings.theme === 'system' && systemDark.matches);
    ui?.layer.classList.toggle('dark', dark);
  }

  function buttonAllowed(target) {
    if (settings.showButton === 'never' || settings.disabledSites.includes(location.hostname)) return false;
    return settings.showButton !== 'editable' || !target || target.editable;
  }

  // MARK: Building blocks

  // h('button', { class: 'btn', onclick }, 'Copy') makes an element. Text is always set as text, never as HTML.
  function h(tag, props = {}, ...children) {
    const el = document.createElement(tag);
    for (const [name, value] of Object.entries(props)) {
      if (value === undefined || value === null || value === false) continue;
      if (name.startsWith('on')) {
        // Only real clicks count, so a page's script can't press buttons that use the user's API key.
        el.addEventListener(name.slice(2), event => { if (event.isTrusted || event.type !== 'click') value(event); });
      } else if (name === 'value') el.value = value;
      else el.setAttribute(name, value === true ? '' : value);
    }
    el.append(...children.flat().filter(child => child !== null && child !== undefined && child !== false));
    return el;
  }

  function select(options, value, label, onchange) {
    const el = h('select', { 'aria-label': label, onchange: () => onchange(el.value) },
      Object.entries(options).map(([id, name]) => h('option', { value: id }, name)));
    el.value = value;
    return el;
  }

  // Everything lives in a closed shadow root: page styles can't touch it, and pages can't read it.
  function getUI(near) {
    // A modal dialog covers and freezes everything outside of it, so the UI has to go inside.
    const parent = near?.closest?.('dialog[open]') || document.documentElement;
    if (!ui) {
      const host = document.createElement('grammarpeace-ui');
      const root = host.attachShadow({ mode: 'closed' });
      const layer = h('div', { class: 'gp' });
      root.append(h('style', {}, GP_STYLES), layer);
      // Typing in the panel must not trigger the page's shortcuts, like Gmail's.
      for (const type of ['keydown', 'keyup', 'keypress', 'input', 'paste', 'copy', 'cut']) {
        host.addEventListener(type, event => event.stopPropagation());
      }
      ui = { host, root, layer };
      applyTheme();
    }
    if (ui.host.parentNode !== parent) parent.append(ui.host);
    return ui;
  }

  const isOurs = event => ui && event.composedPath().includes(ui.host);

  function toast(message, action) {
    const { layer } = getUI(GP_EDITING.activeElement());
    layer.querySelector('.toast')?.remove();
    clearTimeout(toastTimer);
    const box = h('div', { class: 'toast', role: 'status' }, h('span', {}, message));
    const close = () => box.remove();
    if (action) {
      box.append(h('button', {
        // Keeps the cursor in the page's field.
        onmousedown: event => event.preventDefault(),
        onclick: () => { close(); action.run(); }
      }, action.label));
    }
    layer.append(box);
    toastTimer = setTimeout(close, action ? 8000 : 5000);
  }

  // MARK: ✌️ button

  // Pages fire mouse and key events before the selection is final.
  const afterSelection = run => setTimeout(run, 10);

  document.addEventListener('mouseup', event => {
    if (event.button !== 0 || isOurs(event)) return;
    const point = { x: event.clientX, y: event.clientY };
    afterSelection(() => updateTrigger(point));
  }, true);

  document.addEventListener('keyup', event => {
    if (isOurs(event)) return;
    const selects = event.shiftKey || event.key === 'Shift' || ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'a') ||
      event.key === 'Meta' || event.key === 'Control';
    if (selects) afterSelection(() => updateTrigger(null));
    else hideTrigger();
  }, true);

  document.addEventListener('mousedown', event => {
    if (isOurs(event)) return;
    hideTrigger();
    closePanel();
  }, true);

  addEventListener('scroll', event => { if (!isOurs(event)) hideTrigger(); }, { capture: true, passive: true });
  addEventListener('resize', () => { hideTrigger(); placePanel(); });
  addEventListener('blur', () => setTimeout(() => { if (!document.hasFocus()) hideTrigger(); }, 200));

  function updateTrigger(point) {
    if (!isAlive() || panel) return;
    const target = GP_EDITING.read();
    if (!target || !/\p{L}/u.test(target.text) || !buttonAllowed(target)) return hideTrigger();
    if (trigger?.target.text === target.text && !point) return;
    showTrigger(target, point || selectionPoint(target));
  }

  // Where the selection ends, for selections made with the keyboard.
  function selectionPoint(target) {
    const rects = target.kind === 'field' ? [] : window.getSelection().rangeCount ? window.getSelection().getRangeAt(0).getClientRects() : [];
    const rect = rects[rects.length - 1] || target.el?.getBoundingClientRect() || { right: innerWidth / 2, bottom: 80 };
    return { x: rect.right, y: Math.min(rect.bottom, innerHeight - 50) };
  }

  function showTrigger(target, { x, y }) {
    hideTrigger();
    const { layer } = getUI(target.el);
    const size = 32;
    const left = Math.min(Math.max(x + 8, 8), innerWidth - size - 8);
    const top = y + 12 + size > innerHeight - 8 ? y - size - 12 : y + 12;
    const el = h('button', {
      class: 'trigger', 'aria-label': 'Fix with GrammarPeace', title: 'Fix with GrammarPeace',
      style: `left:${left}px;top:${Math.max(top, 8)}px`,
      // Keeps the selection in the page.
      onmousedown: event => event.preventDefault(),
      onclick: () => openPanel(trigger.target, 'fix', { x: left, y: top })
    }, '✌️');
    layer.append(el);
    trigger = { el, target };
  }

  function hideTrigger() {
    trigger?.el.remove();
    trigger = null;
  }

  // MARK: Panel

  function openPanel(target, tab, point) {
    hideTrigger();
    closePanel();
    const { layer } = getUI(target.el);
    layer.querySelector('.toast')?.remove();

    const words = target.text.trim().split(/\s+/).length;
    panel = {
      target,
      tab: null,
      point: panelPoint(target, point || selectionPoint(target)),
      language: settings.defaultGrammarLang,
      tone: null,
      from: settings.defaultFromLang,
      to: settings.defaultToLang,
      showChanges: true,
      // Answers by request, so going back to a tab is instant and doesn't cost anything.
      answers: new Map(),
      options: h('div', { class: 'options' }),
      body: h('div', { class: 'body', 'aria-live': 'polite' }),
      footer: h('footer', { hidden: true })
    };
    panel.tabs = Object.entries(TABS).map(([id, name]) =>
      h('button', { class: 'tab', role: 'tab', 'data-tab': id, onclick: () => showTab(id) }, name));
    panel.el = h('div', { class: 'panel', role: 'dialog', 'aria-label': 'GrammarPeace', tabindex: '-1', onkeydown: panelKeys },
      h('header', {},
        h('strong', {}, '✌️ GrammarPeace'),
        h('span', { class: 'count' }, `${words} ${words === 1 ? 'word' : 'words'}`),
        h('button', { class: 'icon', title: 'Settings', 'aria-label': 'Settings', onclick: openSettings }, '⚙'),
        h('button', { class: 'icon', title: 'Close (Esc)', 'aria-label': 'Close', onclick: closePanel }, '✕')),
      h('div', { class: 'tabs', role: 'tablist' }, panel.tabs),
      panel.options, panel.body, panel.footer);
    layer.append(panel.el);
    showTab(tab);
    panel.el.focus({ preventScroll: true });
  }

  // Below the whole field when it's small, so the text being fixed stays visible.
  function panelPoint(target, point) {
    const bottom = target.el?.getBoundingClientRect().bottom;
    return bottom > point.y && bottom < innerHeight * 0.6 ? { x: point.x, y: bottom } : point;
  }

  function closePanel() {
    panel?.el.remove();
    panel = null;
  }

  // Next to the text when it fits, always fully on screen.
  function placePanel() {
    if (!panel) return;
    const { width, height } = panel.el.getBoundingClientRect();
    const { x, y } = panel.point;
    const below = y + 12;
    const above = y - height - 28;
    const top = below + height <= innerHeight - 8 ? below : above >= 8 ? above : innerHeight - height - 8;
    panel.el.style.left = `${Math.max(8, Math.min(x - 40, innerWidth - width - 8))}px`;
    panel.el.style.top = `${Math.max(8, top)}px`;
  }

  function panelKeys(event) {
    if (event.key === 'Escape') {
      const { target } = panel;
      closePanel();
      target.el?.focus?.({ preventScroll: true });
    } else if (event.key === 'Enter' && !event.isComposing && !event.target.closest?.('button, select')) {
      event.preventDefault();
      panel.primary?.();
    }
  }

  function setBody(...content) {
    panel.body.replaceChildren(...content.flat());
    placePanel();
  }

  function setFooter(...content) {
    panel.footer.replaceChildren(...content.flat().filter(Boolean));
    panel.footer.hidden = !content.length;
    if (!content.length) panel.primary = null;
  }

  function showTab(tab) {
    panel.tab = tab;
    for (const el of panel.tabs) el.setAttribute('aria-selected', String(el.dataset.tab === tab));
    panel.options.replaceChildren(...tabOptions(tab));
    panel.options.hidden = !panel.options.childElementCount;
    setFooter();
    if (tab === 'history') return showHistory();
    if (tab === 'more') return showMore();
    if (tab === 'tone' && !panel.tone) {
      return setBody(h('div', { class: 'row between', style: 'margin:0' },
        h('span', { class: 'note' }, 'Pick a tone to rewrite your text.'),
        h('button', { class: 'btn small', onclick: detectTone }, 'Detect current')));
    }
    run();
  }

  function tabOptions(tab) {
    if (tab === 'fix') {
      return [select({ auto: 'Auto-detect', ...LANGUAGES }, panel.language, 'Language of the text', value => {
        panel.language = value;
        run();
      })];
    }
    if (tab === 'tone') {
      return Object.entries(TONES).map(([id, name]) => h('button', {
        class: 'chip', 'data-tone': id, 'aria-pressed': String(panel.tone === id), onclick: () => pickTone(id)
      }, name));
    }
    if (tab === 'translate') {
      return [
        select({ auto: 'Auto-detect', ...LANGUAGES }, panel.from, 'Translate from', value => { panel.from = value; run(); }),
        h('span', {}, 'to'),
        select(LANGUAGES, panel.to, 'Translate to', value => { panel.to = value; run(); })
      ];
    }
    return [];
  }

  function pickTone(tone) {
    panel.tone = tone;
    for (const el of panel.options.querySelectorAll('.chip')) el.setAttribute('aria-pressed', String(el.dataset.tone === tone));
    run();
  }

  // MARK: AI requests

  function request() {
    const { target: { text }, tab } = panel;
    if (tab === 'fix') return { task: 'grammar', text, language: panel.language };
    if (tab === 'improve') return { task: 'tone', text, tone: 'clear' };
    if (tab === 'tone') return { task: 'tone', text, tone: panel.tone };
    return { task: 'translate', text, from: panel.from, to: panel.to };
  }

  async function send(message) {
    const refresh = 'GrammarPeace was updated. Refresh this page to keep using it.';
    if (!isAlive()) return { success: false, error: refresh };
    try {
      return await chrome.runtime.sendMessage({ action: 'run', ...message }) || { success: false, error: 'No answer came back. Try again.' };
    } catch {
      return { success: false, error: isAlive() ? 'Something went wrong. Try again.' : refresh };
    }
  }

  async function run() {
    const current = panel;
    const message = request();
    const id = JSON.stringify(message);
    current.running = id;
    let answer = current.answers.get(id);
    if (!answer) {
      setFooter();
      setBody(h('div', { class: 'loading' }, h('span', { class: 'spinner' }), PROGRESS[current.tab]));
      answer = await send(message);
      if (answer.success) {
        current.answers.set(id, answer);
        if (!answer.unchanged) saveToHistory(message, answer.result, current.tab);
      }
    }
    // The panel was closed or something else was picked in the meantime.
    if (panel !== current || current.running !== id || !(current.tab in PROGRESS)) return;
    if (answer.success) showAnswer(answer);
    else showProblem(answer);
  }

  function showProblem(answer) {
    setBody(h('p', { class: 'error', role: 'alert' }, answer.error));
    setFooter(h('span', { class: 'space' }), answer.needsSetup
      ? h('button', { class: 'btn primary', onclick: openSettings }, 'Open settings')
      : h('button', { class: 'btn', onclick: run }, 'Try again'));
  }

  function showAnswer({ result, unchanged }) {
    const { target, tab } = panel;
    if (unchanged) {
      setBody(h('p', { class: 'good' }, tab === 'fix' ? '✓ Looks good. No mistakes found.' : '✓ No changes needed.'));
      return setFooter();
    }

    const output = h('div', { class: 'result', dir: 'auto' });
    const extra = h('div', {});
    const canCompare = tab !== 'translate';
    const draw = () => {
      if (canCompare && panel.showChanges) {
        output.replaceChildren(...GP.diff(target.text, panel.result).map(({ type, text }) =>
          type === 'same' ? text : h(type === 'add' ? 'ins' : 'del', {}, text)));
      } else {
        output.textContent = panel.result;
      }
    };
    panel.result = result;
    draw();
    setBody(output, extra);

    const copy = h('button', { class: 'btn', onclick: () => copyText(panel.result, copy) }, 'Copy');
    const quiet = canCompare && [
      h('button', {
        class: 'btn quiet', onclick: event => {
          panel.showChanges = !panel.showChanges;
          event.currentTarget.textContent = panel.showChanges ? 'Hide edits' : 'Show edits';
          draw();
        }
      }, panel.showChanges ? 'Hide edits' : 'Show edits'),
      h('button', { class: 'btn quiet', onclick: event => explain(event.currentTarget, extra) }, 'Explain'),
      h('button', { class: 'btn quiet', onclick: event => alternatives(event.currentTarget, extra, draw) }, 'Rephrase')
    ];
    panel.primary = target.editable ? replace : () => copyText(panel.result, copy);
    if (target.editable) {
      setFooter(quiet, h('span', { class: 'space' }), copy,
        h('button', { class: 'btn primary', title: 'Replace (Enter)', onclick: replace }, 'Replace'));
    } else {
      copy.classList.add('primary');
      setFooter(quiet, h('span', { class: 'space' }), copy);
    }
    placePanel();
  }

  async function withExtra(button, extra, loading, message, show) {
    const current = panel;
    button.disabled = true;
    extra.className = 'extra';
    extra.replaceChildren(h('div', { class: 'loading' }, h('span', { class: 'spinner' }), loading));
    placePanel();
    const answer = await send({ ...message, text: current.target.text, result: current.result });
    button.disabled = false;
    if (panel !== current || !extra.isConnected) return;
    extra.replaceChildren(...(answer.success ? show(answer) : [h('p', { class: 'error' }, answer.error)]));
    placePanel();
    extra.scrollIntoView({ block: 'nearest' });
  }

  function explain(button, extra) {
    return withExtra(button, extra, 'Looking at the changes...', { task: 'explain' }, ({ explanation }) => {
      const lines = explanation.split('\n').map(line => line.replace(/^\s*(?:[-*•]|\d+[.)])\s+/, '').trim()).filter(Boolean);
      return [h('p', { class: 'title' }, 'What changed'), h('ul', {}, lines.map(line => h('li', {}, line)))];
    });
  }

  function alternatives(button, extra, draw) {
    return withExtra(button, extra, 'Writing other versions...', { task: 'alternatives' }, ({ alternatives: options }) =>
      options.map(option => h('div', { class: 'card' },
        h('p', {}, option),
        h('div', { class: 'row', style: 'margin-top:8px' },
          h('button', {
            class: 'btn small', onclick: () => {
              panel.result = GP.keepEdges(panel.target.text, option);
              draw();
              panel.body.scrollTop = 0;
            }
          }, 'Use this'),
          h('button', { class: 'btn small', onclick: event => copyText(option, event.currentTarget) }, 'Copy')))));
  }

  async function detectTone(event) {
    const button = event.currentTarget;
    const current = panel;
    button.disabled = true;
    button.textContent = 'Checking...';
    const answer = await send({ task: 'detectTone', text: current.target.text });
    if (panel !== current || current.tab !== 'tone' || current.tone) return;
    setBody(answer.success
      ? h('p', {}, 'Right now it sounds ', h('b', {}, TONES[answer.tone].toLowerCase()), '. Pick a tone to change it.')
      : h('p', { class: 'error' }, answer.error));
  }

  // MARK: Using the answer

  async function copyText(text, button) {
    const label = button?.textContent;
    let copied = true;
    try {
      await navigator.clipboard.writeText(text);
    } catch {
      copied = copyTheOldWay(text);
    }
    if (!button) return copied;
    button.textContent = copied ? 'Copied' : "Couldn't copy";
    setTimeout(() => { button.textContent = label; }, 1500);
    return copied;
  }

  // Pages without https and some iframes don't get the clipboard API.
  function copyTheOldWay(text) {
    const area = h('textarea', { style: 'position:fixed;opacity:0' });
    area.value = text;
    const { layer } = getUI();
    layer.append(area);
    area.select();
    const copied = document.execCommand('copy');
    area.remove();
    return copied;
  }

  async function replace() {
    if (!panel || panel.isReplacing) return;
    panel.isReplacing = true;
    const { target, result } = panel;
    closePanel();
    const outcome = await GP_EDITING.replace(target, result);
    if (outcome.ok) {
      return toast('Replaced', {
        label: 'Undo',
        run: async () => {
          const { ok } = await GP_EDITING.replace(outcome.undo.target, outcome.undo.text);
          if (!ok) toast("Couldn't undo because the text changed.");
        }
      });
    }
    const why = {
      changed: 'The text changed in the meantime',
      long: "The new text is too long for this field",
      blocked: "This page doesn't allow direct edits"
    }[outcome.reason] || "Couldn't replace the text";
    const copied = await copyText(result);
    toast(copied ? `${why}, so it's copied. Press ${isMac ? '⌘V' : 'Ctrl+V'} to paste.` : `${why}.`);
  }

  // MARK: History, stats and presets

  async function saveToHistory({ text }, result, actionType) {
    try {
      const { history = [] } = await chrome.storage.local.get('history');
      history.unshift({
        id: Date.now(), original: text.slice(0, 5000), result: result.slice(0, 20000), actionType,
        timestamp: new Date().toISOString()
      });
      await chrome.storage.local.set({ history: history.slice(0, HISTORY_LIMIT) });
    } catch { /* The extension was updated or storage is full. The answer still shows. */ }
  }

  async function showHistory() {
    const current = panel;
    const { history = [] } = await chrome.storage.local.get('history').catch(() => ({}));
    if (panel !== current || panel.tab !== 'history') return;
    if (!history.length) return setBody(h('p', { class: 'note' }, 'Nothing here yet.'));

    const names = { ...TABS, grammar: 'Fix' };
    const format = new Intl.DateTimeFormat(undefined, { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
    setBody(
      h('div', { class: 'row between' }, h('span', { class: 'note' }, 'Saved on this computer only'),
        h('button', {
          class: 'btn small', onclick: async () => {
            await chrome.storage.local.set({ history: [] });
            showHistory();
          }
        }, 'Clear')),
      history.map(item => h('div', { class: 'card' },
        h('div', { class: 'row between' },
          h('b', {}, names[item.actionType] || item.actionType),
          h('span', { class: 'note' }, format.format(new Date(item.timestamp)))),
        h('p', { class: 'old clamp' }, item.original),
        h('p', { class: 'clamp' }, item.result),
        h('div', { class: 'row', style: 'margin-top:8px' },
          h('button', { class: 'btn small', onclick: event => copyText(item.result, event.currentTarget) }, 'Copy')))));
  }

  function showMore() {
    const stats = writingStats(panel.target.text);
    const language = select({ auto: 'Auto-detect', ...LANGUAGES }, panel.language, 'Preset language', () => {});
    const tone = select(TONES, settings.defaultTone, 'Preset tone', () => {});
    setBody(
      h('p', { class: 'title' }, 'Writing stats'),
      h('div', { class: 'stats' }, stats.map(([name, value]) => h('div', {}, h('b', {}, value), name))),
      h('p', { class: 'title' }, 'Presets'),
      h('p', { class: 'note', style: 'margin-bottom:8px' }, 'Rewrite in a language and tone you use a lot with one click.'),
      settings.presets.map(preset => h('div', { class: 'card row', style: 'justify-content:space-between' },
        h('span', {}, `${LANGUAGES[preset.language] || 'Auto-detect'}, ${(TONES[preset.tone] || preset.tone).toLowerCase()}`),
        h('span', { class: 'row' },
          h('button', { class: 'btn small', onclick: () => applyPreset(preset) }, 'Use'),
          h('button', {
            class: 'btn small', 'aria-label': 'Delete preset',
            onclick: () => savePresets(settings.presets.filter(other => other.id !== preset.id))
          }, '✕')))),
      h('div', { class: 'row' }, language, tone, h('button', {
        class: 'btn small',
        onclick: () => savePresets([...settings.presets, { id: Date.now(), language: language.value, tone: tone.value }])
      }, 'Save preset')));
  }

  async function savePresets(presets) {
    settings.presets = presets;
    showMore();
    await chrome.storage.sync.set({ presets }).catch(() => {});
  }

  function applyPreset({ language, tone }) {
    panel.language = language;
    panel.tone = tone;
    showTab('tone');
  }

  function writingStats(text) {
    const words = text.trim().split(/\s+/);
    const sentences = Math.max(text.split(/[.!?…。！？]+/).filter(part => part.trim()).length, 1);
    const seconds = Math.max(Math.round(words.length / 200 * 60), 1);
    const count = (name, value) => [value === 1 ? name : `${name}s`, value];
    const stats = [
      count('word', words.length), count('character', text.trim().length), count('sentence', sentences),
      count('paragraph', text.trim().split(/\n\s*\n/).length),
      ['read time', seconds < 60 ? `${seconds}s` : `${Math.round(seconds / 60)}m`]
    ];
    // The Flesch score only means something for English.
    if (/^[\x00-\x7f‘’“”–—…]*$/.test(text)) {
      const syllables = words.reduce((sum, word) => sum + countSyllables(word), 0);
      const score = 206.835 - 1.015 * (words.length / sentences) - 84.6 * (syllables / words.length);
      stats.push(['ease (0-100)', Math.max(0, Math.min(100, Math.round(score)))]);
    }
    return stats;
  }

  function countSyllables(word) {
    word = word.toLowerCase().replace(/[^a-z]/g, '');
    if (word.length <= 3) return 1;
    word = word.replace(/(?:[^laeiouy]es|ed|[^laeiouy]e)$/, '').replace(/^y/, '');
    return word.match(/[aeiouy]{1,2}/g)?.length || 1;
  }

  // MARK: Messages from the service worker and the popup

  function openSettings() {
    chrome.runtime.sendMessage({ action: 'openSettings' }).catch(() => {});
  }

  // Shortcut messages go to every frame. The one with the cursor takes it.
  function handlesShortcut() {
    if (isGoogleDocs) return isTop;
    return document.hasFocus() && !(GP_EDITING.activeElement() instanceof HTMLIFrameElement);
  }

  chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
    if (message.action === 'getSelection') {
      const text = document.hasFocus() || isTop ? GP_EDITING.read()?.text : null;
      if (text) sendResponse({ text });
      return;
    }

    if (message.action === 'shortcut') {
      if (!handlesShortcut()) return;
      if (panel) return closePanel();
      const target = GP_EDITING.read({ wholeField: true });
      if (target) return openPanel(target, 'fix');
      toast(isGoogleDocs
        ? 'Google Docs hides its text from extensions. Copy it, then paste it in the GrammarPeace popup.'
        : 'Select some text or click in a text field first.');
      return;
    }

    if (message.action === 'open') {
      const target = GP_EDITING.read() || { kind: 'page', text: message.text || '', editable: false };
      if (target.text.trim()) openPanel(target, message.task in TABS ? message.task : 'fix');
    }
  });

  loadSettings();
})();
