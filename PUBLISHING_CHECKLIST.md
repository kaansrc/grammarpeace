# Publishing checklist

## Both

- [ ] Merge the pull request, so the new privacy page is live at [grammarpeace.com/privacy.html](https://grammarpeace.com/privacy.html)

## Chrome extension (update)

- [ ] Try Fix, Tone, Translate and Undo in Gmail, LinkedIn and WhatsApp Web
- [ ] Raise `version` in `manifest.json` if that version was uploaded before
- [ ] Run `./package-extension.sh`
- [ ] In the [developer dashboard](https://chrome.google.com/webstore/devconsole), open GrammarPeace > Package > Upload new package
- [ ] Copy the texts, screenshots and privacy answers from [STORE_LISTING.md](STORE_LISTING.md)
- [ ] Submit for review

## iPhone app (first release)

- [ ] Use the keyboard on a real iPhone for a few days, with Fix, Replace and Undo in WhatsApp, Messages and Mail
- [ ] In App Store Connect, add a new app with the bundle ID `com.grammarpeace.app`
- [ ] In Xcode, pick Any iOS Device, then Product > Archive > Distribute App
- [ ] Test the uploaded version with TestFlight, first alone, then with a few people
- [ ] Copy the texts, screenshots and privacy answers from [ios/APP_STORE.md](ios/APP_STORE.md)
- [ ] Add the reviewer's API key to the review notes
- [ ] Submit for review
- [ ] Delete the reviewer's API key when the app is approved

For the next upload, raise `CURRENT_PROJECT_VERSION` in `ios/project.yml`. For a new release, also raise `MARKETING_VERSION`.
