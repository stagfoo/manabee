# Play Store listing (draft, tk-03b0)

Draft only: nothing is submitted. Closed alpha first; no production, open or
paid track without Al's explicit go. Not served on the website (the subsites
build only takes `docs/site/`).

## App name (30 max)

Manabee: Learn Real Japanese

## Short description (80 max)

Read real Japanese offline: snap a page, tap words, learn them. No account, no ads.

## Full description (4000 max)

Learn Japanese from real Japanese. Photograph a page, a sign or a label, and Manabee reads the Japanese on your phone. Tap any word for its reading and meaning, and keep the ones you want to learn.

• Reads Japanese on the device, with no upload: box a line of text and it's recognised on your phone
• A dictionary built in (JMdict, with JLPT levels) that works offline, even for conjugated words
• Flash cards with spaced repetition, a daily cap and a Focus set of 20 words at a time
• JLPT word packs from N5 to N1
• Listen: hands-free playlists of your own words
• Shadowing with native sentences, played back against the reference voice
• Games from your words: matching, quizzes, conjugation drills, Kanji Chain and mock tests

Offline, with no ads
There's no account, no ads and no tracking. Your photos, words and recordings stay on your phone. The one optional online feature, searching by English meaning on jisho.org, is off until you switch it on in Settings.

Why it asks for the camera and microphone
The camera is for photographing pages to read; the microphone is for recording yourself in Shadowing. Each is asked for the first time you use it, and nothing leaves the phone.

## Category and tags

- Category: **Education**
- Tags: Language learning, Flashcards, Dictionary

## Contact

- Website: https://stagfoo.com/manabee
- Privacy policy: https://stagfoo.com/manabee/privacy
- Email: yo@stagfoo.com (the address the feedback page writes to)

## Data safety (answers matching the app as built, 1.0.37 and later)

- Does the app collect or share user data? **No.** Nothing is sent to Stagfoo or any third party by default.
- English search (opt-in) sends the typed search text to jisho.org to return results; it is not stored by the app's developer and is user-initiated. Play counts data that is processed only transiently and only on the user's request as not "collected". Re-check this against Play's current definitions before submitting.
- Is data encrypted in transit? **Yes** (HTTPS to jisho.org).
- Can users request deletion? Everything is on the device; uninstalling deletes it. No account exists.
- Permissions: INTERNET (opt-in English search), CAMERA (page photos), RECORD_AUDIO (shadowing), ACCESS_NETWORK_STATE (added by the audio library).

## Still needed before a Play upload

- **App icon**: the launcher icon is still the flat 2D bee, not a render of the pinned seed 207415 critter. The pose is Al's to choose (stagfoo-design tool), so it was left alone.
- **Screenshots**: real ones are waiting on manabee-09's screenshot harness reaching main. Then the Play listing builder (`node tool/play-assets.mjs manabee` in stagfoo-design) can make the graphics.
- **Monetisation**: none. Pricing is undecided and the app has no payments.
