// Lists used by the service worker, the page UI, the popup and the settings page.
// `var`, so loading it a second time into the same page isn't an error.
var GP = {
  LANGUAGES: {
    en: 'English', es: 'Spanish', fr: 'French', de: 'German', it: 'Italian', pt: 'Portuguese', ru: 'Russian',
    ja: 'Japanese', ko: 'Korean', zh: 'Chinese', ar: 'Arabic', hi: 'Hindi', tr: 'Turkish', nl: 'Dutch', pl: 'Polish'
  },

  TONES: {
    professional: 'Professional', casual: 'Casual', friendly: 'Friendly', formal: 'Formal', concise: 'Concise'
  },

  PROVIDERS: { claude: 'Claude', openai: 'OpenAI', openrouter: 'OpenRouter' },

  // Keys live in chrome.storage.local, so they stay on this computer. Everything else syncs.
  KEY_FIELDS: { claude: 'claudeApiKey', openai: 'openaiApiKey', openrouter: 'openrouterApiKey' },

  DEFAULT_CLAUDE_MODEL: 'claude-haiku-5-5',
  DEFAULT_OPENAI_MODEL: 'gpt-5-nano',
  DEFAULT_OPENAI_URL: 'https://api.openai.com/v1',

  // Versions before 1.3 kept keys in sync storage. Those still work until settings are saved again.
  async getKeys() {
    const names = Object.values(GP.KEY_FIELDS);
    const [local, synced] = await Promise.all([chrome.storage.local.get(names), chrome.storage.sync.get(names)]);
    return Object.fromEntries(names.map(name => [name, local[name] || synced[name] || '']));
  },

  async isConfigured() {
    const { apiProvider = 'claude', openaiBaseUrl } = await chrome.storage.sync.get(['apiProvider', 'openaiBaseUrl']);
    const keys = await GP.getKeys();
    // Local servers like Ollama don't use keys.
    return Boolean(keys[GP.KEY_FIELDS[apiProvider]]) || (apiProvider === 'openai' && GP.isCustomServer(openaiBaseUrl));
  },

  isCustomServer(url) {
    return Boolean(url) && url.replace(/\/+$/, '') !== GP.DEFAULT_OPENAI_URL;
  },

  // The AI trims its answer, so put back the spaces and line breaks the user had around the text.
  keepEdges(original, answer) {
    const lead = original.match(/^\s*/)[0];
    const trail = original.length > lead.length ? original.match(/\s*$/)[0] : '';
    return lead + answer.trim() + trail;
  },

  // Word-level diff: a list of { type: 'same' | 'add' | 'remove', text }.
  diff(before, after, maxTokens = 1200) {
    const split = text => text.split(/(\s+)/).filter(Boolean);
    const oldAll = split(before);
    const newAll = split(after);
    let start = 0;
    while (start < oldAll.length && start < newAll.length && oldAll[start] === newAll[start]) start++;
    let end = 0;
    while (end < oldAll.length - start && end < newAll.length - start &&
           oldAll[oldAll.length - 1 - end] === newAll[newAll.length - 1 - end]) end++;
    const a = oldAll.slice(start, oldAll.length - end);
    const b = newAll.slice(start, newAll.length - end);
    if (a.length > maxTokens || b.length > maxTokens) return [{ type: 'same', text: after }];

    const table = Array.from({ length: a.length + 1 }, () => new Uint16Array(b.length + 1));
    for (let i = a.length - 1; i >= 0; i--) {
      for (let j = b.length - 1; j >= 0; j--) {
        table[i][j] = a[i] === b[j] ? table[i + 1][j + 1] + 1 : Math.max(table[i + 1][j], table[i][j + 1]);
      }
    }

    const parts = [];
    const push = (type, text) => {
      if (!text) return;
      const last = parts[parts.length - 1];
      if (last && last.type === type) last.text += text;
      else parts.push({ type, text });
    };
    push('same', oldAll.slice(0, start).join(''));
    let i = 0;
    let j = 0;
    while (i < a.length || j < b.length) {
      if (i < a.length && j < b.length && a[i] === b[j]) { push('same', a[i]); i++; j++; }
      else if (i < a.length && (j === b.length || table[i + 1][j] >= table[i][j + 1])) push('remove', a[i++]);
      else push('add', b[j++]);
    }
    push('same', oldAll.slice(oldAll.length - end).join(''));
    return parts;
  }
};
