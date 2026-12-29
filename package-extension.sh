#!/bin/bash
# Packs the extension for the Chrome Web Store.
set -euo pipefail
cd "$(dirname "$0")"

OUTPUT="grammarpeace-chrome-webstore.zip"
FILES=(
  manifest.json background.js prompts.js shared.js
  content.js editing.js panel-styles.js
  popup.html popup.js options.html options.js
  icons/icon16.png icons/icon32.png icons/icon48.png icons/icon128.png
)

rm -f "$OUTPUT"
zip -q "$OUTPUT" "${FILES[@]}"

echo "✅ $OUTPUT ($(du -h "$OUTPUT" | cut -f1))"
echo "Upload it at https://chrome.google.com/webstore/devconsole"
