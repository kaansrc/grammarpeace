# GrammarPeace for iPhone ✌️

A custom iOS keyboard that fixes grammar, improves wording, changes tone and translates, right where you type. Same prompts and providers as the Chrome extension.

## How it works

The bar above the keys has:

- **✌️ Fix**: fixes grammar and spelling in the whole message
- **Improve**: better wording, same tone
- **Tone**: Professional, Casual, Friendly, Formal, Concise
- **Translate**: 15 languages

If you select text first, only the selection is changed. Otherwise the keyboard reads the whole field.

You get a preview with the changes highlighted, then tap **Replace**. **Undo** takes the place of Fix right after. Turn on **Replace without preview** in the app to skip the preview.

While you type a word, the bar shows suggestions instead. Tap the wand to get the tools back, or pause for two seconds.

Typing works like you'd expect from an iPhone keyboard:

- Typos are fixed on space. Delete right after puts your word back.
- Hold delete to remove letters, then whole words.
- Hold the space bar and slide to move the cursor.
- A tap just above the space bar counts as space when no word goes on with that letter, so "get" isn't followed by a "v".
- Hold a letter or symbol for more (ç, ğ, ı, ö, ş, €, …).
- Double tap shift for caps lock, slide from 123 to a digit and back.
- QWERTY, QWERTZ, AZERTY and Turkish Q layouts, an optional number row, and emoji.

Suggestions and corrections use the dictionaries that come with iOS, so typing never leaves the phone.

The app itself has an editor with the same tools, the keyboard setup and the settings.

## Project layout

```
ios/
  project.yml      XcodeGen spec (generates the .xcodeproj)
  App/             The app: editor, setup guide, settings (SwiftUI)
  Keyboard/        Keyboard extension (UIKit)
  Core/            Logic without UI: layouts, autocorrect, diff, prompts, API parsing, with tests
  Shared/          Used by both: settings, Keychain, API client
```

The app and the keyboard share settings through an App Group. API keys are stored in the Keychain under that group.

Two things to know before changing the keyboard UI:

- **No scroll views near the toolbar.** iOS 26 and later blur whatever is next to a scroll view's edge, which put the buttons behind fog. Where scrolling is needed, call `hideEdgeEffects()`.
- **Backgrounds stay see-through, but never `.clear`.** The system draws the glass behind the keyboard. iOS doesn't deliver touches to fully clear areas, so use `Theme.background`.

## Build it

You need a Mac with Xcode 15 or later and an iPhone running iOS 16+.

1. Install XcodeGen and generate the project:
   ```sh
   brew install xcodegen
   cd ios
   xcodegen
   open GrammarPeace.xcodeproj
   ```
2. In `project.yml`, set `DEVELOPMENT_TEAM` to your team ID (or pick your team in Xcode under Signing & Capabilities for **both** targets).
3. If Xcode says the bundle ID or App Group is taken, change `BUNDLE_ID_PREFIX` and replace `group.com.grammarpeace.shared` everywhere in `project.yml`, then run `xcodegen` again.
4. Plug in your iPhone, select the **GrammarPeace** scheme and run.

The keyboard needs App Groups, which needs a paid Apple Developer account ($99/year) to run on a device. The simulator works for UI checks, but test real typing on a phone.

Run `xcodegen` again whenever you add or remove files.

## Set it up on the phone

1. Open the GrammarPeace app. The Keyboard tab shows what's left to do. Add your API key in Settings and tap **Test**.
2. Settings > General > Keyboard > Keyboards > Add New Keyboard > GrammarPeace.
3. Tap GrammarPeace and turn on **Allow Full Access**. Without it iOS blocks network access, so the AI buttons can't work.
4. In any app, hold the 🌐 key and pick GrammarPeace.

## Test checklist

Run the unit tests with `cd ios/Core && swift test`. Then try these on a real phone, since they depend on how each app talks to the keyboard:

- iOS 26 or later: nothing in the bar is blurred, in light and dark mode, in a glass app (Notes) and an older one
- A long message (a few paragraphs) in Messages, Notes, Mail and WhatsApp
- A message with emoji in the middle, then Fix and Undo
- Selected text in the middle of a message, then Replace and Undo
- Hold delete, then lift your finger, it should stop right away
- Fast typing with two thumbs, also on Q, A and P at the screen edges
- Typos with the languages you use, and names from your contacts

## Providers

| Provider | Default model | Notes |
|---|---|---|
| Claude | `claude-haiku-5-5` | Fast and cheap, good fit for a keyboard. Model can be changed in the app. |
| OpenAI | `gpt-5-nano` | Base URL and model can be changed, so any OpenAI-compatible API works. |
| OpenRouter | `openrouter/free` | Free models. |

## Limits to know

- iOS only gives keyboards the text near the cursor. GrammarPeace walks the cursor through the field to read it all, up to about 8,000 characters. A few apps return less, so selecting the text first is the most reliable.
- Password fields, phone number pads and some banking apps always force the system keyboard.
- Keyboard extensions get around 50-70MB of memory. That's why the emoji panel has the common ones instead of all of them.

## App Store notes

- Apple requires keyboards to work as real keyboards, which this does.
- The texts, screenshots and answers for App Store Connect are in [APP_STORE.md](APP_STORE.md).
- Apple wants permission before text goes to an outside AI. `AIClient` is the only place that sends anything, and it refuses until the user agreed to that provider (`SharedSettings.isAIAllowed`).
- `Shared/PrivacyInfo.xcprivacy` tells Apple why the app uses some iOS features. Update it when you start using another one from [Apple's list](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api).
