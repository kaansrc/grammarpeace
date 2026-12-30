# Chrome Web Store listing

Copy these into the [developer dashboard](https://chrome.google.com/webstore/devconsole). The title and the short description come from `manifest.json`.

## Description

```
Fix your grammar, improve your wording and translate, right where you write.

Select text on any page, or click into a text field, and click the ✌️ button. You see every change before you replace anything, and Undo is one click.

WHAT IT DOES
• Fix grammar, spelling and punctuation
• Improve wording without changing what you mean
• Change the tone: professional, casual, friendly, formal or concise
• Translate between 15 languages
• Explain corrections, so you learn from them
• Keep your own words: add names and terms that should never change
• Keep your formatting: bold, links and paragraphs survive a fix

WHERE IT WORKS
In most text fields and editors on the web, like email, chats, forums and social media. Google Docs and Google Sheets hide their text from extensions, so for those, click the GrammarPeace icon and paste your text there.

WHAT YOU NEED
Your own API key from Anthropic (Claude), OpenAI or OpenRouter. OpenRouter has free models. With the others you pay the provider directly, usually a few cents a month. You can also use a model on your own computer, for example with Ollama.

PRIVACY
There's no account and no tracking, and we have no servers. The text you ask to fix goes straight from your browser to the AI provider you picked. Your key and your history stay on your computer.

GrammarPeace is free and open source: https://github.com/kaansrc/grammarpeace

Shortcut: Ctrl+Shift+G, or Cmd+Shift+G on a Mac.
```

- **Category:** Communication, as it is now
- **Language:** English
- **Support URL:** https://github.com/kaansrc/grammarpeace/issues
- **Screenshots:** the four in [store/chrome](store/chrome)

## Privacy practices tab

**Single purpose**

```
Correct, rewrite and translate text the user selects or writes on web pages, with the AI provider they set up.
```

**Why each permission is needed**

| Permission | Text |
|---|---|
| storage | Saves the user's API key, preferences, custom dictionary and last 20 results. |
| activeTab | Reads the selected text in the current tab when the user clicks the extension or presses the shortcut. |
| contextMenus | Adds Fix, Improve and Translate to the right-click menu for selected text. |
| scripting | Adds the button to tabs that were already open when the extension was installed or updated. |
| Host permissions | Shows the button next to text fields on the sites where the user writes, and sends the text they picked to the AI provider they set up, which can be any OpenAI-compatible address, also on their own computer. |

**Remote code:** No.

**Data usage.** Tick these three. The page now says the extension doesn't collect or use data, but Chrome also counts text it sends to the AI provider and keys it saves:

- Authentication information (the API key, saved in the browser and sent only to its provider)
- Personal communications (the text of messages the user asks to fix)
- Website content (text the user selects on a page)

Then tick the three statements below them. They're all true: no selling, no other use, no credit checks.

**Privacy policy:** https://grammarpeace.com/privacy.html
