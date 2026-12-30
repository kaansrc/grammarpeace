// Popup: write or paste text here, for pages the button can't reach (like Google Docs).

const $ = id => document.getElementById(id);
const text = $('text');
let answer = null; // { original, result, compare }
let running = 0;

init();

async function init() {
  addOptions($('tone'), GP.TONES);
  addOptions($('language'), GP.LANGUAGES);

  const { theme = 'system' } = await chrome.storage.sync.get('theme');
  const dark = theme === 'dark' || (theme === 'system' && matchMedia('(prefers-color-scheme: dark)').matches);
  document.documentElement.classList.toggle('dark', dark);

  $('setup').hidden = await GP.isConfigured();

  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  await Promise.all([showSite(tab), fillIn(tab), showShortcut()]);
}

function addOptions(select, options) {
  for (const [value, name] of Object.entries(options)) select.add(new Option(name, value));
}

// Starts with the selected text, or whatever was here before the popup closed.
async function fillIn(tab) {
  const selected = tab?.id && await chrome.tabs.sendMessage(tab.id, { action: 'getSelection' }).catch(() => null);
  const { draft = '' } = await chrome.storage.session.get('draft');
  if (!text.value) text.value = selected?.text || draft;
  updateButtons();
}

async function showSite(tab) {
  let host = '';
  try {
    const url = new URL(tab.url);
    if (url.protocol.startsWith('http')) host = url.hostname;
  } catch { /* A page without a readable address. */ }
  if (!host) return;

  const { disabledSites = [] } = await chrome.storage.sync.get('disabledSites');
  $('siteRow').hidden = false;
  $('siteName').textContent = host;
  $('site').checked = !disabledSites.includes(host);
  $('site').addEventListener('change', async event => {
    const { disabledSites: sites = [] } = await chrome.storage.sync.get('disabledSites');
    const others = sites.filter(site => site !== host);
    await chrome.storage.sync.set({ disabledSites: event.target.checked ? others : [...others, host] });
  });
}

async function showShortcut() {
  const command = (await chrome.commands.getAll()).find(({ name }) => name === 'check-grammar');
  if (command?.shortcut) $('shortcut').textContent = command.shortcut;
}

function updateButtons() {
  for (const control of $('actions').children) control.disabled = !text.value.trim();
}

text.addEventListener('input', () => {
  updateButtons();
  chrome.storage.session.set({ draft: text.value });
});

$('actions').addEventListener('click', ({ target }) => {
  const { task } = target.dataset;
  if (task === 'grammar') run({ task, language: 'auto' });
  if (task === 'improve') run({ task: 'tone', tone: 'clear' });
});

$('tone').addEventListener('change', ({ target }) => {
  run({ task: 'tone', tone: target.value });
  target.value = '';
});

$('language').addEventListener('change', ({ target }) => {
  run({ task: 'translate', from: 'auto', to: target.value });
  target.value = '';
});

async function run(request) {
  const id = ++running;
  const original = text.value;
  show('Working on it...', 'muted');
  const response = await chrome.runtime.sendMessage({ action: 'run', ...request, text: original })
    .catch(error => ({ success: false, error: error.message }));
  if (id !== running) return;
  if (!response?.success) return show(response?.error || 'Something went wrong. Try again.', 'error');
  if (response.unchanged) return show('Looks good. Nothing to change.', 'muted');

  answer = { original, result: response.result };
  const parts = request.task === 'translate' ? [{ type: 'same', text: answer.result }] : GP.diff(original, answer.result);
  show('', '');
  $('result').replaceChildren(...parts.map(part => {
    if (part.type === 'same') return part.text;
    const el = document.createElement(part.type === 'add' ? 'ins' : 'del');
    el.textContent = part.text;
    return el;
  }));
  $('resultActions').hidden = false;
}

function show(message, className) {
  $('output').hidden = false;
  $('resultActions').hidden = true;
  $('result').className = className;
  $('result').textContent = message;
}

$('copy').addEventListener('click', async () => {
  await navigator.clipboard.writeText(answer.result);
  $('copy').textContent = 'Copied';
  setTimeout(() => { $('copy').textContent = 'Copy'; }, 1500);
});

$('use').addEventListener('click', () => {
  text.value = answer.result;
  text.dispatchEvent(new Event('input'));
  $('output').hidden = true;
  text.focus();
});

for (const id of ['settings', 'setupButton']) $(id).addEventListener('click', () => chrome.runtime.openOptionsPage());
$('help').addEventListener('click', () => chrome.tabs.create({ url: 'https://github.com/kaansrc/grammarpeace#readme' }));
