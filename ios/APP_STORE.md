# App Store listing

Copy these into [App Store Connect](https://appstoreconnect.apple.com).

| Field | Text |
|---|---|
| Name (max 30) | GrammarPeace: AI Keyboard |
| Subtitle (max 30) | Fix, rewrite and translate |
| Category | Productivity, second one Utilities |
| Price | Free |
| Bundle ID | com.grammarpeace.app |
| Privacy policy | https://grammarpeace.com/privacy.html |
| Support URL | https://grammarpeace.com/contact.html |
| Marketing URL | https://grammarpeace.com |

## Promotional text (max 170)

```
Fix your grammar right where you type. See every change before you use it, and undo it with one tap.
```

## Description (max 4000)

```
Fix your grammar, change the tone and translate, right from your keyboard.

GrammarPeace is a full keyboard with four writing tools above the keys. Type your message as usual, tap a tool, check the changes and tap Replace. If you change your mind, Undo puts your text back.

WRITING TOOLS
• Fix: grammar, spelling and punctuation
• Improve: clearer wording, same meaning
• Tone: professional, casual, friendly, formal or concise
• Translate: 15 languages

A REAL KEYBOARD
• Word suggestions and autocorrect that run on your iPhone
• Accents, emoji, number row and dark mode
• QWERTY, QWERTZ, AZERTY and Turkish layouts
• Hold the space bar to move the cursor

You can also paste text into the app and use the same tools there.

WHAT YOU NEED
The writing tools use your own API key from Anthropic (Claude), OpenAI or OpenRouter. OpenRouter has free models. With the others you pay the provider directly, usually a few cents a month. Typing, suggestions and autocorrect work without a key.

PRIVACY
There's no account and no tracking, and we have no servers. The app asks before it sends anything to an AI provider. Only text you ask to fix, rewrite or translate is sent, together with your custom dictionary, straight to the provider you picked. Everything else you type stays on your iPhone.

The writing tools need Full Access, because iOS blocks the internet for keyboards without it.

GrammarPeace is free and open source.
```

## Keywords (max 100)

```
grammar,spelling,checker,proofread,writing,tone,translator,autocorrect,punctuation,email,english
```

## Screenshots

- iPhone with Dynamic Island, large display: [store/iphone/large](../store/iphone/large)
- iPhone with Dynamic Island, medium display: [store/iphone/medium](../store/iphone/medium)

They show example text.

## App Privacy

- **Do you or your partners collect data?** Yes. Strictly, we never get the text. But it goes to an outside AI company that may keep it for a while, so saying so is the safer answer.
- **Data type:** User Content > Other User Content
- **Used for:** App Functionality
- **Linked to the user?** Yes, because the request uses the user's own API key.
- **Used for tracking?** No

`Shared/PrivacyInfo.xcprivacy` says the same. Change both together.

## Notes for the reviewer

Apple needs a working key to try the writing tools. Make a separate one with a low spending limit, put it in the notes in App Store Connect (never in this repository), and delete it after the review.

```
GrammarPeace is a keyboard with writing tools. There is no account.

API key for testing (Anthropic): PASTE THE KEY HERE

1. Open the app, go to Settings, paste the key and tap Test. The app asks for permission before it sends any text to Anthropic. Tap Allow.
2. In iPhone Settings, go to Apps > GrammarPeace > Keyboards, turn on GrammarPeace and Allow Full Access.
3. Open Messages or Notes, hold the globe key and pick GrammarPeace.
4. Type "I has a apple" and tap Fix, then Replace. Undo puts the text back.

Without Full Access the keyboard still types, with the standard settings. Full Access is only needed to reach the AI provider, for key sounds and to read the user's settings. Text is only sent when the user taps Fix, Improve, Tone or Translate, and only after they agreed. The permission can be taken back in the app under Settings.
```

## Other questions

- **Age rating:** answer No to everything about content in the app. If it asks about AI, say that the app rewrites and translates the user's own text with AI. It has no chat.
- **Encryption:** already answered in the app (`ITSAppUsesNonExemptEncryption`).
- **Rights to third-party content:** No, it doesn't contain any.
