# Known Issues

## Google Docs, Sheets and other canvas apps

Google Docs draws its text as a picture, so no extension can read or change it directly. Copy your text, click the GrammarPeace icon and paste it there. The same goes for Google Sheets, Figma and Canva.

## Editors

Replace is tested with plain text fields, React forms and the editors most sites are built on: Lexical, ProseMirror, Slate, Quill and Draft.js. In those it changes only the words that differ, so bold, links and paragraphs stay.

If a site blocks edits, the new text is copied instead and a message tells you to paste it.

## The button doesn't show up

- Chrome's own pages (`chrome://`, the Chrome Web Store) don't allow extensions.
- Check the switch for the site in the extension's popup, and "Show the ✌️ button" in Settings.
- Password, email and number fields are skipped on purpose.
- After the extension updates, refresh tabs that were already open.
- Right-click and `Ctrl+Shift+G` work even when the button is off.

## iPhone keyboard

See [ios/README.md](ios/README.md#limits-to-know).
