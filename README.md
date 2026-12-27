# Vocalima

A small native iPhone app and Home Screen widget. Add an English word, automatically look up its Arabic meaning and a usage example, review, and save. The widget shows one of your saved words each day.

## Install the real app from Windows

Follow [the native installation guide](INSTALL_IPHONE.md). GitHub builds the real SwiftUI app and widget into an IPA; AltStore Classic on your Windows PC signs and installs it using your Apple account. No App Store publication is required. Free-account installations require refreshing within seven days. The first native build passed on the hosted Intel Mac runner using Xcode 26.6. Download the IPA artifact from a successful run; only AltStore or Apple signing makes it installable on your own device.

## Try the design on your iPhone

[Open the interactive Vocalima design preview](https://vocalima-design-azmi.sinceregazelle2.chatgpt.site). Open the link in Safari and sign in with the same ChatGPT account if prompted. You can add/edit/delete words, search the list, practise saved words in Quiz, change light/dark appearance, and configure widget size and app style colour in Settings. No Apple Developer membership is needed for this browser preview.

The preview starts with zero words and stores changes in that browser. Old unedited demo entries are removed on upgrade; added and edited words are kept. It is an interactive design prototype; it does not install a native iOS widget or run Apple's on-device model. The native app now has the same Home, My Words, Quiz, and Settings structure, fixed pomegranate branding, style controls, and light/dark appearance. Native compilation and physical-device behavior are checked separately from the browser preview. The preview source is in [DesignPreview/index.html](DesignPreview/index.html).

For local native testing, use the IPA and AltStore route above. GitHub’s hosted Mac compiles the project without you owning a Mac. TestFlight is an optional later distribution route that requires Apple Developer Program membership; it is not needed for the current free sideloading route.

## Open the native project

1. Unzip this folder on a Mac with a current Xcode with an iOS SDK that supports your phone’s installed iOS version. For your iPhone 17e on iOS 27.2.1, use an Xcode release that supports that device and OS.
2. Open `Vocalima.xcodeproj`. Choose the **Vocalima** scheme and an iPhone simulator, then press Run.
3. Add a word in the app. On the simulator Home Screen, touch and hold, choose **Edit → Add Widget**, search for **Vocalima**, and add the medium or large widget.

No package installation, API key, backend, or app user account is needed for word lookup. Build with Xcode 26 or later to include on-device example generation; earlier SDKs exclude that optional integration. For your phone, use a current compatible Xcode. Enable Apple Intelligence in Settings and let its model finish downloading. Apple Intelligence may require your device and Siri to use a supported language such as English; Arabic meanings still use the separate translation service.

## Install on your iPhone

1. In `Config.xcconfig`, change `BASE_BUNDLE_ID` to a unique reverse-domain identifier if the default is unavailable. This also derives the App Group identifier.
2. Select the **Vocalima** target in Xcode → **Signing & Capabilities**. Select your development team and enable automatic signing. Do the same for **VocalimaWidgetExtension**. If needed, remove the empty `DEVELOPMENT_TEAM` entry in `Config.xcconfig` before selecting the team.
3. Enable **App Groups** on both targets, register the group matching `APP_GROUP_IDENTIFIER` (by default `group.com.azmi.vocalima`), and check that same group for both targets. Xcode must provision this entitlement for the selected team. App Groups are a developer capability; a free Personal Team may not support them. Use an eligible Apple Developer Program team for device provisioning, or try the simulator first.
4. Connect your iPhone, enable Developer Mode if requested, select it as the run destination, and press Run. This app requires iOS 17 or later.
5. Open Vocalima once and save a word. Add its widget using the steps above.

This is a source project, not an installable or signed IPA. TestFlight or App Store distribution requires signing, the appropriate Apple developer membership, and Apple's distribution workflow. No submission has been made.

## How it behaves

- **First launch:** your vocabulary starts empty. No sample words are inserted.
- **Settings:** choose a preferred medium/large widget preview, a preset app style colour, or a custom colour. Purple is the default. The selected colour styles app controls, tabs, links, and cards as well as the widget background. The fixed pomegranate icon and logo keep their original coral/mint colours. Preferences save in the shared App Group container; colour changes update the app accent and request a widget timeline reload. Text switches between black and white for readability. iOS controls installed widget size: choose the same size when adding or resizing it on the Home Screen.
- **Add:** enter one English word and tap **Find meaning and example** (or Search on the keyboard). Review the fields, edit if needed, then Save.
- **Daily word:** the first word appears immediately. Words rotate in order at local calendar-day boundaries and repeat after the last word.
- **Stable today:** adding a word preserves the current word and appends the new word to the waiting list. Removing today's word advances to the next remaining word.
- **Edit/delete:** tap a saved word to edit it; swipe left to delete it.
- **Widget:** medium and large sizes include the English word, Arabic meaning, and example. Tap to open the app. Smaller sizes are intentionally omitted so the sentence has space.
- **Offline:** lookup requires internet. Once saved, words and examples are stored in the app's shared on-device container; the widget performs no network requests.
- **Refresh:** WidgetKit receives 14 days of scheduled entries and a request for the following timeline. Saving or deleting a word requests a fresh timeline. iOS ultimately controls when a widget refreshes, so a change exactly at midnight is not guaranteed. Changes of time zone can also wait for a system reload or the next app launch.

## Automatic lookup and its limits

[Free Dictionary API](https://dictionaryapi.dev/) supplies definitions and real usage examples. On an eligible device with Apple Intelligence available (including iPhone 17e), the app uses Apple’s Foundation Models framework to generate one short English example using the selected dictionary sense. It checks the returned text for length and presence of the word. If generation is unavailable or fails, the app falls back to the shortest available dictionary example containing the word. It translates the selected sense’s definition into Arabic using [MyMemory](https://mymemory.translated.net/). The Arabic field is therefore usually a definition rather than a one-word translation. Very long definitions (over MyMemory's 500-byte input limit) fall back to translating the word itself.

These are public services with coverage and usage limits. Some words have no suitable dictionary example; on-device generation can be unavailable or fail. Translations and generated examples can be imperfect, and fallback dictionary examples are not guaranteed to be beginner-level. The app shows missing results explicitly and lets you fill or correct the fields; it does not invent an example or silently save an error as a translation. An unknown word must still have a dictionary entry to use automatic lookup. This is a first version with editable results, rather than a guarantee of coverage for every word.

Lookup shares the queried word with Free Dictionary API and a selected English definition (or the word) with MyMemory. Saved vocabulary is not uploaded by Vocalima. Sentence generation runs on-device when Apple Intelligence is available; it is not sent to a model service by the app. Requests to the dictionary and translation service use HTTPS. The app makes no request to MyMemory's contribution endpoint. Third-party services have their own logging and terms.

Dictionary source and license links are retained with saved entries and shown in the editor. Translation attribution appears there too. Review provider terms and privacy disclosures before distributing publicly.

## Branding

The user-supplied pomegranate image is kept unchanged in `Branding/icon.webp`. The native app icon is an opaque 1024×1024 PNG resized from that image; `BrandIcon.imageset` supplies the constant in-app logo. The web preview uses the original artwork for its header and includes Safari shortcut/favicon sizes. Theme changes never recolour the logo. Light and dark appearance use readable accent shades derived from the selected style colour.

## Structure

- `Vocalima/`: SwiftUI app, add/edit form, dictionary and translation requests.
- `VocalimaWidget/`: WidgetKit extension and precomputed daily timeline.
- `Shared/`: shared model, calendar-day rotation, atomic file storage, word-card layout.
- `Config.xcconfig`: shared bundle prefix, App Group, iOS deployment version, signing defaults.
- `Tests/main.swift`: core checks runnable on a Mac without a simulator.

## Validation

The source is edited in a Linux workspace. The native arm64 app and embedded widget **compiled successfully on GitHub’s macos-26-intel runner with Xcode 26.6** in [build #3](https://github.com/AzmiHaider92/Vocalima/actions/runs/50099683310). The core Swift checks passed on that Mac. The packaged IPA was checked for archive integrity, arm64 binaries, widget embedding, and the shared App Group declaration. Device-specific Apple signing, simulator UI execution, VoiceOver checks, and physical-device widget tests have **not** been performed. Swift syntax, the Xcode project structure, file references, shared target membership, plist configuration, and assets were checked. Live dictionary requests returned definitions and examples, and a standalone translation request returned Arabic. A subsequent translation request hit HTTP 429 (rate limiting), so full online flow reliability is not verified. On-device generation has not been run here. The core Swift checks are provided for execution on your Mac:

```sh
swiftc Shared/Word.swift Tests/main.swift -o /tmp/vocalima-checks
/tmp/vocalima-checks
```

They cover calendar-day rotation across both daylight-saving transitions, same-day stability, appending words, editing, deletion, case-insensitive duplicates, and Arabic JSON round trips.

After opening in Xcode, also verify: initial empty widget, adding the first word, a second word preserving today, opening from the widget, editing/removal updating the widget, no-network lookup, an unknown word, no-example results, large text, Arabic display, saved widget preferences, and widget background colour after changing Settings.

## Platform and service references

- [Apple: Generating content with Foundation Models](https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models)
- [Apple: Compatible on-device models](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models)
- [Apple: Keeping a widget up to date](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)
- [Apple: Configuring App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups)
- [Apple: Developer account overview](https://developer.apple.com/help/account/basics/about-your-developer-account)
- [MyMemory API specifications](https://mymemory.translated.net/doc/spec.php)

## Quiz and widget updates

Quiz draws only from saved words. Each question shows an English word and four Arabic meanings, and the first tap is marked straight away. The wrong meanings come from other saved words, with the same part of speech first; built-in meanings fill the gaps while the list is short. Meanings that share a sense with the correct answer are never offered. Show hint reveals the English example before answering.

Colour and vocabulary changes are saved to shared storage before requesting a widget update. Custom colour changes are coalesced, with a final refresh request when the app enters the background. The widget requests a periodic hourly reload as a recovery path while retaining future daily word entries. iOS controls the actual refresh timing; an update request cannot guarantee an immediate redraw.

## Pronunciation

Tap the speaker beside an English word on Home, My Words, or Quiz to hear it using the iPhone’s speech synthesis. The retained player uses an English voice, restarts on repeated taps, and stops when the app goes into the background. iOS manages the speech audio session. The browser preview uses the browser’s speech synthesis where supported; available voices depend on the device.

## Spaced repetition and finite quizzes

Settings → Quiz sets 1–50 words per quiz (default 10); changes apply to the next quiz. Each session uses distinct due or new words, capped at the available eligible count. Overdue reviews come first, then new words. Future cards stay out of normal quizzes; Practice again explicitly permits early practice when caught up.

The app grades each answer: wrong is stored as Forgot, right with the hint as Hard, and right without it as Easy. Forgot is due in 10 minutes and resets its interval; Hard starts at one day and grows by 1.2×, Easy starts at three days and grows by 2.5× (rounded up, maximum 365 days). Calendar arithmetic preserves local review time across daylight-saving changes. The next interval is shown after each answer. A missed word can return in a later quiz after its due time; words never repeat within a single session.

The completion score is the percentage answered correctly, with separate Correct/With hint/Missed counts. The native results screen has pomegranates raining over the whole screen with haptic taps, an animated score ring and completion haptic, respecting Reduce Motion. Preferences, schedules, active question and results are persisted together in a separate atomic learning-state file; existing vocabulary and widget files are unchanged. Deleting pending words adjusts the quiz; completed results retain their original score. A question keeps its answers and its first choice if the app closes, and repeated taps are ignored.

## Daily streak

Home shows a coloured card with “Streak: N days” and the last seven days, ending today, ticking each day that belongs to the active streak. It has an outlined grey flame at zero and a filled orange flame while active. Completing any quiz, including optional practice, counts as a study day regardless of score. Multiple completions on one local calendar day count once. Yesterday’s streak remains active until today ends; missing a full day resets the displayed count to zero, and the next completion starts at one. Calendar day arithmetic handles daylight-saving changes; Home rechecks the count each minute and when the app becomes active.

Streak data is stored with learning progress. Older files without a streak field still load with all existing vocabulary, review schedules, preferences and quiz results; counting starts with the first quiz completion after the update.

## Progress tab

Home contains the streak week and the daily word. The Progress tab holds the overall progress card, the tree families and the orchard. The card shows saved words, lifetime reviews, the tree’s growth stage and reviews to its next milestone. The pomegranate tree gently sways, with moving leaves, then blossoms and coral fruit. Reduce Motion shows a static illustration.

Each answered quiz question adds one review. Growth milestones are 0, 5, 15, 30, 60 and 100 reviews (seedling through flourishing tree), followed by milestones every 50 reviews. Existing per-word review counts seed the garden on upgrade. The lifetime counter is persisted separately from individual word records, so deleting words or breaking a streak never shrinks the tree. New users still start with zero words and zero reviews.

## Endless orchard

The first tree keeps its 0/5/15/30/60/100 review stages. Tree 2 needs 150 additional reviews, tree 3 needs 200, then each next goal rises by 50. Stage thresholds scale in the same proportions, rounded up. At an exact completion total, the Progress tab shows the flourishing tree; the next review starts the next tree. Lifetime reviews are never spent or reset.

The Progress tab lists a paginated collection of completed trees plus the current tree. Each tree has a deterministic design seeded by its number, with richer branch forks, foliage and fruit on later trees. Small-card detail is bounded for legibility and rendering cost, while goals, tree numbers and seeded variation continue. Orchard thumbnails are static; the current tree in the progress card sways unless Reduce Motion is enabled. The orchard derives from the existing lifetime total, so upgrades retain all growth without needing a new stored history format.

### Orchard families

The orchard uses five trees per family in this difficulty order: Upright (1–5), Weeping (6–10), Twisted (11–15), Wide Canopy (16–20), Twin Trunks (21–25), Ancient Roots (26–30). Tree 31 begins the next cycle with new deterministic shape variations. Each tree costs `100 + 50 × (tree number − 1)` additional reviews. Stages stay at 0%, 5%, 15%, 30%, 60%, 100% of that tree’s goal (rounded up). The first tree stays at 0, 5, 15, 30, 60, 100 reviews. Lifetime progress and existing completed trees are retained. Locked families show an eye button beside the lock, which opens a preview of the family’s first tree fully grown without unlocking it.

### Bilingual interface

English interface labels have compact Arabic translations beneath them throughout Home, My words, Quiz, Progress, Settings and the editor. Navigation uses two-line bilingual labels. The medium widget keeps its bilingual heading on one line to preserve space. Arabic text uses its own reading direction without reversing English vocabulary or example sentences. Interface copy and dynamic counters live in `ArabicCopy`; saved word and review data remain unchanged.

### Interface language

The switch at the top of Settings selects English or Arabic. English stays on the left of the control and العربية on the right. Only the selected language appears in interface labels, including navigation, quizzes, forms, progress and widget headings. Arabic uses right-to-left layout; vocabulary words and example sentences remain English, with the Arabic meaning preserved. The preference is saved in the shared widget settings, migrates older files to English without resetting colour, size, words or review progress, and requests a widget refresh.
