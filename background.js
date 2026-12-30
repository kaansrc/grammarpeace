// Service worker: talks to the AI provider and passes clicks and shortcuts on to the page.
importScripts('shared.js', 'prompts.js');

const MENU_ITEMS = [
  { id: 'fix', title: 'Fix grammar' },
  { id: 'improve', title: 'Improve writing' },
  { id: 'translate', title: 'Translate' }
];

const REQUEST_TIMEOUT_MS = 60000;

// MARK: Setup

chrome.runtime.onInstalled.addListener(async ({ reason }) => {
  await chrome.contextMenus.removeAll();
  for (const item of MENU_ITEMS) {
    chrome.contextMenus.create({ ...item, contexts: ['selection'] });
  }

  if (reason === 'install') {
    chrome.runtime.openOptionsPage();
    addToOpenTabs();
  }
  if (reason === 'update') copyKeysToLocal();
});

// Tabs that were open before installing don't have the content script yet, so nothing would happen there.
async function addToOpenTabs() {
  const tabs = await chrome.tabs.query({ url: ['http://*/*', 'https://*/*'] });
  for (const tab of tabs) injectInto(tab.id);
}

async function injectInto(tabId) {
  const files = chrome.runtime.getManifest().content_scripts[0].js;
  try {
    await chrome.scripting.executeScript({ target: { tabId, allFrames: true }, files });
    return true;
  } catch {
    return false; // Chrome Web Store and other protected pages.
  }
}

async function copyKeysToLocal() {
  const keys = await GP.getKeys();
  await chrome.storage.local.set(Object.fromEntries(Object.entries(keys).filter(([, value]) => value)));
}

// MARK: Context menu and shortcut

chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (!tab?.id) return;
  // Only the frame that was clicked. Without this every iframe on the page opens its own panel.
  tellPage(tab.id, { action: 'open', task: info.menuItemId, text: info.selectionText }, { frameId: info.frameId || 0 });
});

chrome.commands.onCommand.addListener(async command => {
  if (command !== 'check-grammar') return;
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  // Goes to every frame, the one with the cursor answers.
  if (tab?.id) tellPage(tab.id, { action: 'shortcut' });
});

async function tellPage(tabId, message, options) {
  try {
    await chrome.tabs.sendMessage(tabId, message, options);
  } catch {
    if (await injectInto(tabId)) chrome.tabs.sendMessage(tabId, message, options).catch(() => {});
  }
}

// MARK: Requests from the page and the popup

const TASKS = { grammar, tone, translate, detectTone, alternatives, explain, test };

chrome.runtime.onMessage.addListener((request, sender, sendResponse) => {
  if (request.action === 'openSettings') {
    chrome.runtime.openOptionsPage();
    return false;
  }
  const task = request.action === 'run' && Object.hasOwn(TASKS, request.task) && TASKS[request.task];
  if (!task) return false;

  task(request)
    .then(result => sendResponse({ success: true, ...result }))
    .catch(error => sendResponse({ success: false, error: error.message, needsSetup: error.needsSetup === true }));
  return true; // The answer comes later.
});

async function withDictionary(request) {
  const { customDictionary } = await chrome.storage.sync.get('customDictionary');
  return { ...request, dictionary: customDictionary };
}

async function grammar(request) {
  const prompt = PROMPTS.grammar(await withDictionary(request));
  // Fixing mistakes hardly makes a text longer. When it does, the model wrote its thinking into the answer.
  // That rarely happens twice in a row.
  const longest = request.text.length * 1.5 + 40;
  for (let attempt = 0; attempt < 2; attempt++) {
    const answer = await rewrite(request.text, prompt);
    if (answer.result.length <= longest) return answer;
  }
  throw new Error('The AI added its own notes to the text, so nothing was changed. Try again.');
}

async function tone(request) {
  return rewrite(request.text, PROMPTS.tone(await withDictionary(request)));
}

async function translate(request) {
  return rewrite(request.text, PROMPTS.translate(await withDictionary(request)));
}

async function rewrite(text, prompt) {
  const answer = GP.keepEdges(text, await ask(prompt, text.length));
  return { result: answer, unchanged: answer === text };
}

async function detectTone(request) {
  const answer = (await ask(PROMPTS.detectTone(request), 0)).toLowerCase();
  const found = Object.keys(GP.TONES).find(name => answer.includes(name));
  if (!found) throw new Error("Couldn't tell the tone of this text.");
  return { tone: found };
}

async function alternatives(request) {
  const answer = await ask(PROMPTS.alternatives(await withDictionary(request)), request.text.length * 2);
  let options = [...answer.matchAll(/<option>([\s\S]*?)<\/option>/g)].map(match => match[1].trim()).filter(Boolean);
  // Smaller models sometimes send a numbered list instead.
  if (!options.length) options = answer.split(/^\s*\d+[.)]\s+/m).map(part => part.trim()).filter(Boolean);
  if (!options.length) throw new Error('No alternatives came back. Try again.');
  return { alternatives: options.slice(0, 2) };
}

async function explain(request) {
  return { explanation: await ask(PROMPTS.explain(request), request.text.length) };
}

// The settings page tests what's in the form before it's saved.
async function test({ settings }) {
  const prompt = PROMPTS.grammar({ text: 'This are a test.' });
  return { result: await ask(prompt, 20, settings) };
}

// MARK: AI providers

async function loadSettings() {
  const [synced, keys] = await Promise.all([
    chrome.storage.sync.get(['apiProvider', 'claudeModel', 'openaiBaseUrl', 'openaiModel']),
    GP.getKeys()
  ]);
  return { ...synced, ...keys };
}

// `textLength` is how long the text is, because an answer is about as long as its input. A fixed limit
// cuts long answers off, and Replace would then delete half a message. Some languages need 2 tokens per letter.
async function ask(prompt, textLength, override) {
  const settings = override || await loadSettings();
  const provider = settings.apiProvider || 'claude';
  const name = GP.PROVIDERS[provider];
  const key = settings[GP.KEY_FIELDS[provider]];
  const custom = provider === 'openai' && GP.isCustomServer(settings.openaiBaseUrl);
  if (!key && !custom) {
    throw Object.assign(new Error(`Add your ${name} API key in Settings to get started.`), { needsSetup: true });
  }

  const maxTokens = Math.min(16000, 2048 + textLength * 2);

  if (provider === 'claude') {
    const model = settings.claudeModel || GP.DEFAULT_CLAUDE_MODEL;
    const body = {
      model,
      max_tokens: maxTokens,
      system: prompt.system,
      messages: [{ role: 'user', content: prompt.user }]
    };
    // Rewrites are simple, low effort keeps them fast. Older models reject the parameter.
    if (model === GP.DEFAULT_CLAUDE_MODEL) body.output_config = { effort: 'low' };
    const data = await post('https://api.anthropic.com/v1/messages', {
      'x-api-key': key,
      'anthropic-version': '2023-06-01',
      'anthropic-dangerous-direct-browser-access': 'true'
    }, body, name);
    if (data.stop_reason === 'refusal') throw new Error('Claude declined to rewrite this text.');
    if (data.stop_reason === 'max_tokens') throw tooLong();
    // The answer can start with thinking blocks, so only join the text ones.
    return clean((data.content || []).filter(block => block.type === 'text').map(block => block.text).join(''), name);
  }

  const native = provider === 'openai' && !custom;
  const model = provider === 'openrouter' ? 'openrouter/free' : settings.openaiModel || GP.DEFAULT_OPENAI_MODEL;
  const base = provider === 'openrouter'
    ? 'https://openrouter.ai/api/v1'
    : (settings.openaiBaseUrl || GP.DEFAULT_OPENAI_URL).replace(/\/+$/, '');
  const body = {
    model,
    // OpenAI renamed the parameter, compatible servers still use the old name.
    [native ? 'max_completion_tokens' : 'max_tokens']: maxTokens,
    messages: [{ role: 'system', content: prompt.system }, { role: 'user', content: prompt.user }]
  };
  // These think before answering by default, which is slow and eats the token limit.
  if (native && ['gpt-5', 'gpt-5-mini', 'gpt-5-nano'].includes(model)) body.reasoning_effort = 'minimal';

  const data = await post(`${base}/chat/completions`, key ? { Authorization: `Bearer ${key}` } : {}, body, name);
  const choice = data.choices?.[0];
  if (!choice?.message) throw new Error(`${name} sent an answer GrammarPeace couldn't read.`);
  if (choice.finish_reason === 'length') throw tooLong();
  if (choice.message.refusal) throw new Error(`${name} refused to respond: ${choice.message.refusal}`);
  return clean(choice.message.content || '', name);
}

function tooLong() {
  return new Error('The answer was cut off, so nothing was changed. Try a shorter piece of text.');
}

async function post(url, headers, body, name) {
  let response;
  try {
    response = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', ...headers },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS)
    });
  } catch (error) {
    if (error.name === 'TimeoutError') throw new Error(`${name} took too long to answer. Try again.`);
    throw new Error(`Couldn't reach ${name}. Check your connection${url.startsWith('http:') ? ' and that the server is running' : ''}.`);
  }

  const data = await response.json().catch(() => ({}));
  if (response.ok) return data;

  const detail = data.error?.message || (typeof data.error === 'string' ? data.error : '');
  if (response.status === 401 || response.status === 403) {
    throw Object.assign(new Error(`${name} didn't accept your API key. Check it in Settings.`), { needsSetup: true });
  }
  if (response.status === 402) throw new Error(`Your ${name} account is out of credit.`);
  if (response.status === 429) throw new Error(`${name} says you've hit your limit. Wait a moment and try again.`);
  if (response.status >= 500) throw new Error(`${name} is having trouble right now. Try again in a moment.`);
  throw new Error(detail || `${name} request failed (${response.status}).`);
}

// The prompts ask for the text inside <text> tags. Anything outside them is a note or reasoning, and must not end up
// in someone's message. If a model changes its mind and writes a second version, the last one counts.
// Smaller models sometimes leave the tags out, then the whole answer does.
function clean(answer, name) {
  const text = answer
    .replace(/^[\s\S]*<\/think>/, '')
    .replace(/<\/text>(?![\s\S]*<\/text>)[\s\S]*$/, '')
    .replace(/^[\s\S]*<text>/, '')
    .trim();
  if (!text) throw new Error(`${name} returned an empty response. Please try again.`);
  return text;
}
