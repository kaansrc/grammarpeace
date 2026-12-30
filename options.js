// Settings page

const $ = id => document.getElementById(id);

// Setting name = element id. Keys are stored apart from these, see shared.js.
const FIELDS = {
  apiProvider: 'claude', claudeModel: '', openaiBaseUrl: '', openaiModel: '', theme: 'system', showButton: 'always',
  defaultGrammarLang: 'auto', defaultTone: 'professional', defaultFromLang: 'auto', defaultToLang: 'en'
};
const KEYS = Object.values(GP.KEY_FIELDS);

const PROVIDER_GROUPS = {
  claude: ['claudeKeyGroup', 'claudeModelGroup', 'claudeInfo'],
  openai: ['openaiKeyGroup', 'openaiBaseUrlGroup', 'openaiModelGroup', 'openaiInfo'],
  openrouter: ['openrouterKeyGroup', 'openrouterInfo']
};

let statusTimer = 0;

init();

async function init() {
  for (const id of ['defaultGrammarLang', 'defaultFromLang', 'defaultToLang']) addOptions($(id), GP.LANGUAGES);
  addOptions($('defaultTone'), GP.TONES);

  const [saved, keys] = await Promise.all([chrome.storage.sync.get(FIELDS), GP.getKeys()]);
  for (const [id, value] of Object.entries({ ...saved, ...keys })) $(id).value = value;
  showProvider();
  loadDictionary();
}

function addOptions(select, options) {
  for (const [value, name] of Object.entries(options)) select.add(new Option(name, value));
}

$('apiProvider').addEventListener('change', showProvider);

function showProvider() {
  for (const [provider, groups] of Object.entries(PROVIDER_GROUPS)) {
    for (const id of groups) $(id).style.display = provider === $('apiProvider').value ? 'block' : 'none';
  }
}

function readForm() {
  const read = ids => Object.fromEntries(ids.map(id => [id, $(id).value.trim()]));
  return { fields: read(Object.keys(FIELDS)), keys: read(KEYS) };
}

// Returns what's wrong with the form, or null.
function findProblem({ fields, keys }) {
  const provider = fields.apiProvider;
  const key = keys[GP.KEY_FIELDS[provider]];
  if (provider === 'openai' && fields.openaiBaseUrl) {
    let url;
    try { url = new URL(fields.openaiBaseUrl); } catch { return 'The base URL should look like https://api.groq.com/openai/v1.'; }
    const isLocal = ['localhost', '127.0.0.1'].includes(url.hostname);
    if (url.protocol !== 'https:' && !isLocal) return 'The base URL has to start with https:// unless it runs on this computer.';
    if (GP.isCustomServer(fields.openaiBaseUrl)) return null;
  }
  if (!key) return `Enter your ${GP.PROVIDERS[provider]} API key.`;
  if (provider === 'claude' && !key.startsWith('sk-ant-')) return 'Claude keys start with "sk-ant-".';
  if (provider === 'openrouter' && !key.startsWith('sk-or-')) return 'OpenRouter keys start with "sk-or-".';
  return null;
}

$('settingsForm').addEventListener('submit', async event => {
  event.preventDefault();
  const form = readForm();
  const problem = findProblem(form);
  if (problem) return showStatus(problem, 'error');
  try {
    await chrome.storage.local.set(form.keys);
    await chrome.storage.sync.set(form.fields);
    // Older versions kept the keys in sync storage.
    await chrome.storage.sync.remove(KEYS);
    showStatus('Saved.', 'success');
  } catch (error) {
    showStatus(`Couldn't save: ${error.message}`, 'error');
  }
});

// Runs a real correction with what's in the form, saved or not.
$('testBtn').addEventListener('click', async () => {
  const form = readForm();
  const problem = findProblem(form);
  if (problem) return showStatus(problem, 'error');
  $('testBtn').disabled = true;
  showStatus('Testing...', 'success', true);
  const response = await chrome.runtime.sendMessage({ action: 'run', task: 'test', settings: { ...form.fields, ...form.keys } })
    .catch(error => ({ success: false, error: error.message }));
  $('testBtn').disabled = false;
  if (response.success) showStatus(`It works. "This are a test." became "${response.result}"`, 'success');
  else showStatus(response.error, 'error');
});

function showStatus(message, type, stay = false) {
  const status = $('statusMessage');
  status.textContent = message;
  status.className = `status-message ${type}`;
  status.style.display = 'block';
  status.scrollIntoView({ block: 'nearest' });
  clearTimeout(statusTimer);
  if (!stay) statusTimer = setTimeout(() => { status.style.display = 'none'; }, 8000);
}

// MARK: Dictionary

async function loadDictionary() {
  const { customDictionary = [] } = await chrome.storage.sync.get('customDictionary');
  renderDictionary(customDictionary);
}

function renderDictionary(words) {
  const container = $('dictionaryWords');
  if (!words.length) {
    const empty = document.createElement('p');
    empty.className = 'empty-dictionary';
    empty.textContent = 'No custom words added yet.';
    container.replaceChildren(empty);
    return;
  }
  container.replaceChildren(...words.map(word => {
    const item = document.createElement('span');
    item.className = 'dictionary-word';
    const remove = document.createElement('button');
    remove.type = 'button';
    remove.className = 'remove-word';
    remove.textContent = '×';
    remove.setAttribute('aria-label', `Remove ${word}`);
    remove.addEventListener('click', () => removeWord(word));
    item.append(word, remove);
    return item;
  }));
}

$('addWordBtn').addEventListener('click', addWord);
$('newDictWord').addEventListener('keydown', event => {
  if (event.key !== 'Enter') return;
  event.preventDefault();
  addWord();
});

async function addWord() {
  const word = $('newDictWord').value.trim();
  if (!word) return;
  if (word.length > 50) return showStatus('That word is too long (max 50 characters).', 'error');
  const { customDictionary: words = [] } = await chrome.storage.sync.get('customDictionary');
  if (words.some(other => other.toLowerCase() === word.toLowerCase())) return showStatus(`"${word}" is already in there.`, 'error');
  if (words.length >= 200) return showStatus('The dictionary is full (max 200 words).', 'error');
  await chrome.storage.sync.set({ customDictionary: [...words, word] });
  $('newDictWord').value = '';
  renderDictionary([...words, word]);
}

async function removeWord(word) {
  const { customDictionary: words = [] } = await chrome.storage.sync.get('customDictionary');
  const rest = words.filter(other => other !== word);
  await chrome.storage.sync.set({ customDictionary: rest });
  renderDictionary(rest);
}
