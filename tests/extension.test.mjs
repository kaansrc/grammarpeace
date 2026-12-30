// Runs the extension in a real Chromium against a fake AI server.
//   npx playwright install chromium   (once)
//   node --test tests/*.test.mjs
import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright');
const root = join(import.meta.dirname, '..');

let server, base, temp, context, worker, extensionId, page;
let requests = [];
let respond = null; // Set by a test to answer differently.

const FIXES = { teh: 'the', 'I has': 'I have', 'he are': 'he is' };

function fakeAnswer({ messages: [system, user] }) {
  const text = user.content.match(/<text>\n([\s\S]*)\n<\/text>/)?.[1] ?? '';
  if (system.content.includes('proofreader')) {
    return Object.entries(FIXES).reduce((all, [bad, good]) => all.replaceAll(bad, good), text);
  }
  if (system.content.includes('Name the tone')) return 'Casual.';
  if (system.content.includes('grammar teacher')) return '- "teh" is a typo\n- <img src=x onerror=alert(1)> stays text';
  if (system.content.includes('2 other ways')) return '<option>Version "one" here.</option><option>Version two.</option>';
  if (system.content.includes('translator')) return `[${system.content.match(/into (\w+)/)[1]}] ${text}`;
  return `Rewritten: ${text}`;
}

const PAGES = {
  '/fields': `<textarea id="area" rows="5" cols="60">I has teh book.</textarea><input id="line" value="I has teh pen.">
    <input id="short" maxlength="8" value="I has it"><input id="email" type="email" value="teh@x.com"><p id="text">I has teh page.</p>`,
  '/editor': `<div id="ed" contenteditable="true"><p>I has <b>teh bold</b> and a <a href="#">link</a>.</p><p>And he are fine.</p></div>`,
  '/react': `<div id="app"></div><script src="/react.js"></script><script src="/react-dom.js"></script><script>
    function App() { const [v, set] = React.useState('I has teh book.');
      return React.createElement('div', null, React.createElement('textarea', { id: 'area', value: v, onChange: e => set(e.target.value) }),
        React.createElement('output', { id: 'state' }, v)); }
    ReactDOM.createRoot(document.getElementById('app')).render(React.createElement(App));</script>`,
  '/frames': `<p>outer</p><iframe id="a" src="/fields" width="600" height="400"></iframe><iframe src="/fields"></iframe>`,
  '/dialog': `<dialog id="d"><textarea id="area" cols="50">I has teh book.</textarea></dialog><script>d.showModal()</script>`,
  '/hostile': `<style>* { color: red !important; font-size: 40px !important; display: block !important } button { display: none !important }</style>
    <textarea id="area" cols="50">I has teh book.</textarea><script>window.keys = ''; addEventListener('keydown', e => { window.keys += e.key })</script>`,
  '/component': `<my-box></my-box><script>customElements.define('my-box', class extends HTMLElement { constructor() { super();
    this.attachShadow({ mode: 'open' }).innerHTML = '<textarea id="area" cols="50">I has teh book.</textarea>' } })</script>`
};

before(async () => {
  server = createServer((req, res) => {
    if (req.url === '/v1/chat/completions') {
      let body = '';
      req.on('data', chunk => { body += chunk; });
      req.on('end', () => {
        const json = JSON.parse(body);
        requests.push({ headers: req.headers, body: json });
        const { status = 200, data, finish = 'stop', delay = 0 } = respond?.(json) ?? {};
        setTimeout(() => {
          res.writeHead(status, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify(data ?? { choices: [{ finish_reason: finish, message: { content: fakeAnswer(json) } }] }));
        }, delay);
      });
      return;
    }
    if (req.url.endsWith('.js')) {
      res.writeHead(200, { 'Content-Type': 'text/javascript' });
      return res.end(process.env.REACT_DIR ? readFileSync(join(process.env.REACT_DIR, req.url)) : '');
    }
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(`<!doctype html><title>Test</title><body style="padding:40px;font:16px sans-serif">${PAGES[req.url] ?? ''}`);
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  base = `http://127.0.0.1:${server.address().port}`;

  // The panel is a closed shadow root, which tests can't look into. This opens it in a copy.
  temp = mkdtempSync(join(tmpdir(), 'grammarpeace-'));
  const extension = join(temp, 'extension');
  for (const file of ['manifest.json', 'background.js', 'shared.js', 'prompts.js', 'editing.js', 'content.js', 'panel-styles.js',
    'popup.html', 'popup.js', 'options.html', 'options.js', 'icons']) cpSync(join(root, file), join(extension, file), { recursive: true });
  const content = join(extension, 'content.js');
  const source = readFileSync(content, 'utf8');
  assert.ok(source.includes("mode: 'closed'"));
  writeFileSync(content, source.replace("mode: 'closed'", "mode: 'open'"));

  context = await chromium.launchPersistentContext(join(temp, 'profile'), {
    channel: 'chromium', headless: true, viewport: { width: 1000, height: 700 },
    args: [`--disable-extensions-except=${extension}`, `--load-extension=${extension}`]
  });
  context.setDefaultTimeout(4000);
  await context.grantPermissions(['clipboard-read', 'clipboard-write'], { origin: base });
  worker = context.serviceWorkers()[0] ?? await context.waitForEvent('serviceworker');
  extensionId = new URL(worker.url()).host;
  page = await context.newPage();
});

after(async () => {
  await context?.close();
  server?.close();
  rmSync(temp, { recursive: true, force: true });
});

beforeEach(async () => {
  requests = [];
  respond = null;
  await worker.evaluate(async url => {
    await chrome.storage.sync.clear();
    await chrome.storage.local.clear();
    await chrome.storage.sync.set({ apiProvider: 'openai', openaiBaseUrl: `${url}/v1`, openaiModel: 'test' });
  }, base);
});

const visit = path => page.goto(base + path);
const trigger = (scope = page) => scope.locator('.trigger');
const panel = (scope = page) => scope.locator('.panel');
const button = (name, scope = page) => panel(scope).getByRole('button', { name, exact: true });

async function selectAll(selector, scope = page) {
  await scope.locator(selector).click();
  await page.keyboard.press('ControlOrMeta+a');
}

async function openOn(selector, scope = page) {
  await selectAll(selector, scope);
  await trigger(scope).click();
  await panel(scope).locator('.result, .good, .error').waitFor();
}

async function sendShortcut() {
  await worker.evaluate(async () => {
    const [tab] = await chrome.tabs.query({ active: true, lastFocusedWindow: true });
    await chrome.tabs.sendMessage(tab.id, { action: 'shortcut' });
  });
}

test('one click fixes a textarea, and Undo brings it back', async () => {
  await visit('/fields');
  await openOn('#area');
  assert.deepEqual(await panel().locator('del').allTextContents(), ['has', 'teh']);
  assert.deepEqual(await panel().locator('ins').allTextContents(), ['have', 'the']);
  await button('Replace').click();
  assert.equal(await page.inputValue('#area'), 'I have the book.');
  await page.locator('.toast button').click();
  assert.equal(await page.inputValue('#area'), 'I has teh book.');
});

test('replaces only the selected part and keeps the spaces around it', async () => {
  await visit('/fields');
  await page.evaluate(() => { area.value = 'one teh  two'; area.focus(); area.setSelectionRange(3, 9); });
  await sendShortcut();
  await panel().locator('.result').waitFor();
  await page.keyboard.press('Enter');
  await page.waitForFunction(() => area.value !== 'one teh  two');
  assert.equal(await page.inputValue('#area'), 'one the  two');
});

test('the shortcut fixes a whole field without selecting', async () => {
  await visit('/fields');
  await page.click('#line');
  await sendShortcut();
  await panel().locator('.result').waitFor();
  await button('Replace').click();
  assert.equal(await page.inputValue('#line'), 'I have the pen.');
});

test('the shortcut explains itself when there is no text', async () => {
  await visit('/fields');
  await page.evaluate(() => document.activeElement.blur());
  await sendShortcut();
  assert.match(await page.locator('.toast').textContent(), /Select some text/);
});

test('rich text keeps bold, links and paragraphs', async () => {
  await visit('/editor');
  await openOn('#ed');
  assert.match(requests[0].body.messages[1].content, /I has teh bold and a link\.\nAnd he are fine\./);
  await button('Replace').click();
  await page.locator('.toast').waitFor();
  assert.equal(await page.innerHTML('#ed'), '<p>I have <b>the bold</b> and a <a href="#">link</a>.</p><p>And he is fine.</p>');
  await page.locator('.toast button').click();
  await page.waitForFunction(() => document.getElementById('ed').innerText === 'I has teh bold and a link.\n\nAnd he are fine.');
  assert.equal(await page.locator('#ed b').textContent(), 'teh bold');
});

test('React sees the change', { skip: !process.env.REACT_DIR }, async () => {
  await visit('/react');
  await openOn('#area');
  await button('Replace').click();
  await page.waitForFunction(() => document.getElementById('state').textContent === 'I have the book.');
  assert.equal(await page.inputValue('#area'), 'I have the book.');
});

test('works inside a frame and opens only there', async () => {
  await visit('/frames');
  const frame = page.frames()[1];
  await openOn('#area', frame);
  await button('Replace', frame).click();
  assert.equal(await frame.inputValue('#area'), 'I have the book.');
  await frame.click('#line');
  await sendShortcut();
  await panel(frame).waitFor();
  assert.equal(await panel(page).count() + await panel(page.frames()[2]).count(), 0);
});

test('works in modal dialogs', async () => {
  await visit('/dialog');
  await openOn('#area');
  await button('Replace').click();
  assert.equal(await page.inputValue('#area'), 'I have the book.');
});

test('works inside web components', async () => {
  await visit('/component');
  await openOn('#area');
  await button('Replace').click();
  assert.equal(await page.inputValue('#area'), 'I have the book.');
});

test('page styles and shortcuts stay out of the panel', async () => {
  await visit('/hostile');
  await openOn('#area');
  const style = await button('Replace').evaluate(el => { const s = getComputedStyle(el); return [s.fontSize, s.display]; });
  assert.deepEqual(style, ['13px', 'block']);
  await page.evaluate(() => { window.keys = ''; });
  await button('Copy').focus();
  await page.keyboard.press('e');
  await page.keyboard.press('Escape');
  assert.equal(await panel().count(), 0);
  assert.equal(await page.evaluate(() => window.keys), '');
});

test("scripts on the page can't press the buttons", async () => {
  await visit('/fields');
  await selectAll('#area');
  await trigger().waitFor();
  await page.evaluate(() => document.querySelector('grammarpeace-ui').shadowRoot.querySelector('.trigger').click());
  await page.waitForTimeout(100);
  assert.equal(await panel().count(), 0);
  assert.equal(requests.length, 0);
});

test('fields it should leave alone', async () => {
  await visit('/fields');
  await selectAll('#email');
  await page.waitForTimeout(80);
  assert.equal(await trigger().count(), 0);

  await openOn('#short');
  await button('Replace').click();
  assert.match(await page.locator('.toast').textContent(), /too long for this field, so it's copied/);
  assert.equal(await page.inputValue('#short'), 'I has it');
  assert.equal(await page.evaluate(() => navigator.clipboard.readText()), 'I have it');
});

test('never overwrites text that changed in the meantime', async () => {
  await visit('/fields');
  await openOn('#area');
  await page.evaluate(() => { area.value = 'Something new'; });
  await button('Replace').click();
  assert.match(await page.locator('.toast').textContent(), /changed in the meantime/);
  assert.equal(await page.inputValue('#area'), 'Something new');
});

test('text on the page can be copied', async () => {
  await visit('/fields');
  await page.locator('#text').selectText();
  await page.locator('#text').dispatchEvent('mouseup', { button: 0, clientX: 100, clientY: 100 });
  await trigger().click();
  await panel().locator('.result').waitFor();
  assert.equal(await button('Replace').count(), 0);
  await button('Copy').click();
  await button('Copied').waitFor();
  assert.equal(await page.evaluate(() => navigator.clipboard.readText()), 'I have the page.');
});

test('tone, translate, explain and rephrase', async () => {
  await visit('/fields');
  await openOn('#area');
  await button('Explain').click();
  assert.deepEqual(await panel().locator('.extra li').allTextContents(),
    ['"teh" is a typo', '<img src=x onerror=alert(1)> stays text']);
  await button('Rephrase').click();
  await panel().locator('.card').first().waitFor();
  await button('Use this').first().click();
  await panel().getByRole('tab', { name: 'Tone' }).click();
  await button('Detect current').click();
  await panel().getByText('Right now it sounds casual').waitFor();
  await button('Formal').click();
  await panel().locator('.result').waitFor();
  assert.match(requests.at(-1).body.messages[0].content, /sounds formal/);

  await panel().getByRole('tab', { name: 'Translate' }).click();
  await panel().getByText('[English]').waitFor();
  await panel().getByLabel('Translate to').selectOption('tr');
  await panel().getByText('[Turkish]').waitFor();
  await button('Replace').click();
  assert.equal(await page.inputValue('#area'), '[Turkish] I has teh book.');
});

test('custom words and the language stay in every prompt', async () => {
  await worker.evaluate(() => chrome.storage.sync.set({ customDictionary: ['Mikla', 'Kaan'] }));
  const popup = await context.newPage();
  await popup.goto(`chrome-extension://${extensionId}/popup.html`);
  const run = request => popup.evaluate(r => chrome.runtime.sendMessage({ action: 'run', text: 'I has teh book.', ...r }), request);
  for (const request of [{ task: 'grammar', language: 'en' }, { task: 'tone', tone: 'clear' }, { task: 'translate', to: 'es' },
    { task: 'alternatives', result: 'I have the book.' }]) {
    assert.equal((await run(request)).success, true, request.task);
    assert.match(requests.at(-1).body.messages[0].content, /never translate them: Mikla, Kaan(\n|$)/, request.task);
  }
  assert.match(requests[0].body.messages[0].content, /mostly in English\..*Never translate\./);
  await popup.close();
});

test("notes from the AI don't end up in the text", async () => {
  await visit('/fields');
  for (const content of ['<text>I have the book.</text>\n\nNote: I left the rest.', 'Here you go:\n<text>\nI have the book.\n</text>',
    '<text>I has the book.</text>\n\nWait, that is not right.\n\n<text>I have the book.</text>', 'I have the book.']) {
    respond = () => ({ data: { choices: [{ message: { content } }] } });
    await openOn('#area');
    await button('Replace').click();
    assert.equal(await page.inputValue('#area'), 'I have the book.');
    await page.locator('.toast button').click();
    assert.equal(await page.inputValue('#area'), 'I has teh book.');
  }
});

test('thinking in the answer never reaches the text', async () => {
  const thinking = 'I has the book.\n\nWait, I need to be careful, that is still wrong. The safest fix is:\n\nI have the book.';
  let answers = [thinking, '<text>I have the book.</text>'];
  respond = () => ({ data: { choices: [{ message: { content: answers.shift() ?? thinking } }] } });
  await visit('/fields');
  await openOn('#area');
  await button('Replace').click();
  assert.equal(await page.inputValue('#area'), 'I have the book.');
  answers = [];
  await visit('/fields');
  await openOn('#area');
  assert.match(await panel().locator('.error').textContent(), /added its own notes/);
  assert.equal(await button('Replace').count(), 0);
});

test('a chosen version with quotes is used in full', async () => {
  await visit('/fields');
  await openOn('#area');
  await button('Rephrase').click();
  await button('Use this').first().click();
  await button('Replace').click();
  assert.equal(await page.inputValue('#area'), 'Version "one" here.');
});

test('going back to a tab does not ask again', async () => {
  await visit('/fields');
  await openOn('#area');
  await panel().getByRole('tab', { name: 'Improve' }).click();
  await panel().getByText('Rewritten:').waitFor();
  await panel().getByRole('tab', { name: 'Fix' }).click();
  await panel().locator('ins', { hasText: 'have' }).waitFor();
  assert.equal(requests.length, 2);
});

test('a slow answer does not land in another tab', async () => {
  respond = json => json.messages[0].content.includes('proofreader') ? { delay: 400 } : {};
  await visit('/fields');
  await selectAll('#area');
  await trigger().click();
  await panel().getByRole('tab', { name: 'Improve' }).click();
  await panel().getByText('Rewritten:').waitFor();
  await page.waitForTimeout(500);
  assert.match(await panel().locator('.result').textContent(), /Rewritten/);
});

test('problems are explained', async () => {
  await visit('/fields');
  for (const [answer, message] of [
    [{ finish: 'length' }, /cut off, so nothing was changed/],
    [{ status: 401, data: {} }, /didn't accept your API key/],
    [{ status: 429, data: {} }, /hit your limit/],
    [{ status: 400, data: { error: { message: 'Unknown model' } } }, /Unknown model/],
    [{ data: { choices: [{ message: { content: '<think>hm</think>' } }] } }, /empty response/]
  ]) {
    respond = () => answer;
    await openOn('#area');
    assert.match(await panel().locator('.error').textContent(), message);
    assert.equal(await button('Replace').count(), 0);
    await page.keyboard.press('Escape');
  }
});

test('talks to Claude the way its API expects', async () => {
  await worker.evaluate(async () => {
    await chrome.storage.sync.set({ apiProvider: 'claude' });
    await chrome.storage.local.set({ claudeApiKey: 'sk-ant-test' });
    globalThis.realFetch ??= fetch;
    globalThis.fetch = async (url, init) => {
      globalThis.sent = { url, headers: init.headers, body: JSON.parse(init.body) };
      return Response.json({ stop_reason: 'end_turn', content: [{ type: 'thinking', thinking: '' }, { type: 'text', text: 'I have the book.' }] });
    };
  });
  try {
    await visit('/fields');
    await openOn('#area');
    assert.deepEqual(await panel().locator('ins').allTextContents(), ['have', 'the']);
    const sent = await worker.evaluate(() => globalThis.sent);
    assert.equal(sent.headers['x-api-key'], 'sk-ant-test');
    assert.equal(sent.body.model, 'claude-haiku-5-5');
    assert.deepEqual(sent.body.output_config, { effort: 'low' });
    assert.equal(sent.body.messages.length, 1);
    assert.ok(sent.body.max_tokens >= 2048);
  } finally {
    await worker.evaluate(() => { globalThis.fetch = globalThis.realFetch; });
  }
});

test('a missing key leads to settings', async () => {
  await worker.evaluate(() => chrome.storage.sync.clear());
  await visit('/fields');
  await openOn('#area');
  assert.match(await panel().locator('.error').textContent(), /Add your Claude API key/);
  const [options] = await Promise.all([context.waitForEvent('page'), button('Open settings').click()]);
  assert.match(options.url(), /options\.html/);
  await options.close();
});

test('the button can be limited or turned off', async () => {
  await visit('/fields');
  await worker.evaluate(() => chrome.storage.sync.set({ disabledSites: ['127.0.0.1'] }));
  await selectAll('#area');
  await page.waitForTimeout(80);
  assert.equal(await trigger().count(), 0);
});

test('history stays complete and presets work', async () => {
  await visit('/fields');
  await openOn('#area');
  await panel().getByRole('tab', { name: 'History' }).click();
  await panel().getByText('I have the book.').waitFor();
  await button('Clear').click();
  await panel().getByText('Nothing here yet').waitFor();

  await panel().getByRole('tab', { name: 'More' }).click();
  await panel().getByLabel('Preset tone').selectOption('concise');
  await button('Save preset').click();
  await button('Use').click();
  await panel().getByText('Rewritten:').waitFor();
  assert.match(requests.at(-1).body.messages[0].content, /concise/);
});

test('popup fixes pasted text', async () => {
  const popup = await context.newPage();
  await popup.goto(`chrome-extension://${extensionId}/popup.html`);
  await popup.fill('#text', 'I has teh doc.');
  await popup.click('[data-task="grammar"]');
  await popup.locator('ins').first().waitFor();
  assert.deepEqual(await popup.locator('ins').allTextContents(), ['have', 'the']);
  await popup.click('#use');
  assert.equal(await popup.inputValue('#text'), 'I have the doc.');
  await popup.reload();
  await popup.waitForFunction(() => document.getElementById('text').value === 'I have the doc.');
  await popup.close();
});

test('settings save keys on this computer only, and move old ones', async () => {
  await worker.evaluate(() => chrome.storage.sync.set({ claudeApiKey: 'sk-ant-old', apiProvider: 'claude' }));
  const options = await context.newPage();
  await options.goto(`chrome-extension://${extensionId}/options.html`);
  await options.waitForFunction(() => document.getElementById('claudeApiKey').value === 'sk-ant-old');
  await options.fill('#newDictWord', 'Mikla');
  await options.click('#addWordBtn');
  await options.locator('.dictionary-word').waitFor();
  await options.click('button[type=submit]');
  await options.getByText('Saved.').waitFor();
  const [synced, local] = await worker.evaluate(() => Promise.all([chrome.storage.sync.get(), chrome.storage.local.get()]));
  assert.equal(synced.claudeApiKey, undefined);
  assert.equal(local.claudeApiKey, 'sk-ant-old');
  assert.deepEqual(synced.customDictionary, ['Mikla']);

  await options.selectOption('#apiProvider', 'openai');
  await options.fill('#openaiBaseUrl', `${base}/v1`);
  await options.click('#testBtn');
  await options.getByText('It works').waitFor();
  await options.close();
});
