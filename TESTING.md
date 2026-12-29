# Testing

## Extension

The tests run the extension in a real Chromium against a fake AI server, so they need no API key.

```bash
npm install --no-save playwright && npx playwright install chromium
node --test tests/*.test.mjs
```

The React test is skipped unless `REACT_DIR` points to a folder with React 18's `react.js` and `react-dom.js` (the UMD builds).

To try it by hand:

1. Open `chrome://extensions/`, turn on **Developer mode**, click **Load unpacked** and pick this folder.
2. Add a key in Settings and click **Test key**.
3. Open `test-page.html` or any site, select some text and click ✌️.

Worth checking before a release: Gmail, X, LinkedIn, Reddit and WhatsApp Web, with some bold text and a link in the message.

## iPhone app

The typing logic (layouts, touch areas, autocorrect, delete speed, diff, API parsing) is a Swift package:

```bash
cd ios/Core && swift test
```

For the rest, see the checklist in [ios/README.md](ios/README.md#test-checklist).
