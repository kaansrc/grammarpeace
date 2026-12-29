# GrammarPeace ✌️

**Free, open-source grammar checker powered by Claude & OpenAI.**

Stop paying $144/year for Grammarly. GrammarPeace gives you the same features — grammar checking, tone rewriting, and translation — using the best AI models available, for free.

[Website](https://grammarpeace.com) · [Chrome Web Store](https://chromewebstore.google.com/detail/grammarpeace-ai-grammar-c/llbcjpcjioapecjbkibpacpjhfjknhgh) · [Report Bug](https://github.com/kaansrc/grammarpeace/issues)

---

## Why GrammarPeace?

| Feature | Grammarly | GrammarPeace |
|---------|-----------|--------------|
| Price | $144/year | **Free** |
| AI Model | Proprietary | Claude & OpenAI (state-of-the-art) |
| Data Privacy | Collects your writing | **Your data stays yours** |
| Open Source | No | **Yes** |
| Word Limits | Yes | **No** |

## Features

- **Grammar Check** — Instant grammar and spelling corrections with one-click fixes
- **Improve Text** — Make your writing sound more natural and native
- **Tone Rewriting** — Rewrite text as Professional, Casual, Friendly, Formal, or Concise
- **Translation** — Translate between 15+ languages instantly
- **Explain Corrections** — Learn why changes were made
- **See Every Change** — Edits are highlighted before you replace anything, and Undo is one click
- **Writing Statistics** — Word count, reading time, Flesch readability score
- **Quick Presets** — Save your favorite language + tone combinations
- **History** — Access your recent corrections
- **Dark Mode** — Easy on the eyes
- **Keeps Your Formatting** — Bold, links and paragraphs survive a fix
- **Works Everywhere** — Gmail, X, LinkedIn, Reddit, WhatsApp Web and most other editors

## How It Works

1. **Select text** on any webpage
2. **Click the ✌️ button** and your text is checked right away
3. **Switch** to Improve, Tone or Translate if you want more than a fix
4. **Press Enter** to replace the text, or copy it

**Keyboard shortcut**: `Ctrl+Shift+G` (or `Cmd+Shift+G` on Mac). In a text field it checks everything, no selecting needed.

**Google Docs** hides its text from extensions. Click the extension icon and paste your text there instead.

## Installation

### Chrome Web Store (Recommended)
[Install from Chrome Web Store](https://chromewebstore.google.com/detail/grammarpeace-ai-grammar-c/llbcjpcjioapecjbkibpacpjhfjknhgh)

### Manual Installation
1. Download or clone this repository
2. Open Chrome → `chrome://extensions/`
3. Enable **Developer mode** (top right toggle)
4. Click **Load unpacked** → select this folder
5. Done!

### iPhone Keyboard (beta)
A GrammarPeace keyboard for iOS lives in [`ios/`](ios/README.md). It types like a normal keyboard (suggestions, autocorrect, accents, emoji) and has Fix, Improve, Tone and Translate in the bar above the keys. Build it with Xcode by following [ios/README.md](ios/README.md).

## Setup

GrammarPeace needs an API key from an AI provider:

1. Click the extension icon → **Settings**
2. Choose your AI provider:
   - **Anthropic (Claude)**: [console.anthropic.com](https://console.anthropic.com/)
   - **OpenAI**: [platform.openai.com](https://platform.openai.com/), or any service that works the same way (Groq, Cerebras, Ollama)
   - **OpenRouter**: [openrouter.ai](https://openrouter.ai/keys), has free models
3. Paste your API key and save

**API Cost**: Typical usage costs a few cents per month. Much cheaper than $12/month subscriptions.

## Supported AI Models

GrammarPeace uses the latest AI models for fast, accurate results:

| Provider | Model | Notes |
|----------|-------|-------|
| **Anthropic** | Claude Haiku 5.5 | Fast, cheap, excellent quality |
| **OpenAI** | GPT-5 Nano | Lightweight and efficient |

You can switch between providers in Settings. Both deliver excellent grammar checking at minimal cost.

## Cost Comparison

**Grammarly Premium**: $144/year ($12/month)

**GrammarPeace**: Pay only for what you use

| Provider | Input | Output | Cost per 1000 checks* |
|----------|-------|--------|----------------------|
| Claude Haiku 5.5 | $0.10/M tokens | $0.50/M tokens | ~$0.10 |
| GPT-5 Nano | $0.10/M tokens | $0.40/M tokens | ~$0.025 |

*Estimated based on ~350 input tokens (your text plus instructions) and ~120 output tokens per grammar check.

### Real-world example

A heavy user checking 100 texts per day:
- **Grammarly**: $144/year (fixed)
- **Claude Haiku 5.5**: ~$4/year
- **GPT-5 Nano**: ~$0.90/year

That's **over 30x cheaper** than Grammarly.

## Supported Languages

English, Spanish, French, German, Italian, Portuguese, Russian, Japanese, Korean, Chinese, Arabic, Hindi, Turkish, Dutch, Polish

## Privacy

GrammarPeace is designed with privacy as a core principle:

- **No servers** — We don't operate any servers. Zero.
- **No accounts** — No sign-up, no login, no tracking.
- **No data collection** — We don't collect analytics, usage stats, or personal data.
- **Direct API calls** — Your text goes directly from your browser to the AI provider.
- **Local keys** — Your API key and history stay on your computer.
- **Open source** — Read the code yourself.

[Full Privacy Policy](https://grammarpeace.com/privacy.html)

## File Structure

```
grammarpeace/
├── manifest.json      # Extension configuration (Manifest V3)
├── background.js      # Service worker for API calls
├── prompts.js         # What the AI is asked to do
├── content.js         # ✌️ button and panel on web pages
├── editing.js         # Reads and replaces text in fields and editors
├── panel-styles.js    # Styles for the panel
├── shared.js          # Languages, tones, keys and the diff
├── popup.html/js      # Extension popup
├── options.html/js    # Settings page
├── icons/             # Extension icons
├── ios/               # iPhone app and keyboard
├── tests/             # Extension tests, see TESTING.md
└── docs/              # Website files
```

## Tech Stack

- Chrome Extension Manifest V3
- Anthropic Claude API / OpenAI API
- Vanilla JavaScript (zero dependencies)
- Pure CSS (no frameworks)

## Contributing

Contributions welcome!

- **Found a bug?** [Open an issue](https://github.com/kaansrc/grammarpeace/issues)
- **Have an idea?** [Suggest a feature](https://github.com/kaansrc/grammarpeace/issues)
- **Want to help?** Submit a pull request

## License

MIT License — use it however you want.

---

**Made with ✌️ by [kaansrc](https://github.com/kaansrc)**

*GrammarPeace is not affiliated with Anthropic or OpenAI. It's an independent open-source project.*
