# Spotmark

Spotmark is a local-first tagging and search companion for Google Maps, built as native iOS and Android apps in this repository. Save a place through the system share sheet, bring in Google Takeout Saved lists, organize places with color-coded lists and tags, search locally with typo tolerance, see saved coordinates on a map, and hand navigation to Google Maps. The core workflow works without accounts or paid credentials.

Spotmark is an independent MVP and is not affiliated with Google. It has no live two-way sync with Google Saved Lists, does no scraping, and does not automate private lists. Takeout imports are one-way snapshots that you can repeat whenever you export again.

| iOS | Android |
| --- | --- |
| ![Spotmark library on iPhone](screenshots/ios/01-places.jpg) | ![Spotmark library on Android](screenshots/android/01-places.jpg) |

## What works

### Share to save, with no guessing

- **Native share targets:** an iOS Share Extension (`SpotmarkShare`) and an Android `ACTION_SEND` text target (`MainActivity`). Both show a review form with editable name, lists, city, tags and note before saving.
- **Public short links:** `maps.app.goo.gl` and `goo.gl/maps` links are expanded through a bounded redirect loop (at most 8 hops) with a Google host allowlist. Non-Google redirects and inactive links are rejected. Direct Google Maps links are parsed locally without a network request.
- **Place data:** the readable place name comes from `/maps/place/...`; an explicit place pin (`!3d`, `!4d`) wins over the camera position (`@lat,lng`) and dropped-pin queries. Place IDs come from `query_place_id` or `place_id` when present. The Maps feature ID (`!1s0x...:0x...`), `ftid`, and `cid` are kept separately as a Maps reference, so an absent Place ID is shown as missing instead of being filled with the wrong identifier.
- **Ambiguous links:** list links, contribution/profile pages, directions links, plain searches, and short links that expand to them are marked ambiguous. Spotmark leaves name, coordinates, Place ID and Maps reference empty and asks for a name. A query with text plus `ftid` or `query_place_id` is treated as one place, using the full query text as its name without splitting it by guesswork.
- **Duplicate shares:** saving a place that already exists (matching Place ID, Maps reference, URL, or name with nearby coordinates) updates it and adds new lists, tags, notes or missing metadata.
- **Shared storage:** both iOS targets use the App Group container `group.dev.giraycoskun.spotmark`. The Android app writes its catalog in private app storage.

### Google Takeout import

- **Saved CSV files:** one CSV per list, as Takeout exports. List names come from the filenames. Headers can be English or localized (`Title,Note,URL,Tags,Comment`, Turkish, Japanese, and others), found by header names or by position around the `URL` column. Personal notes, comments, tags and address columns are imported. Unquoted commas inside dropped-pin URLs are folded back into the URL cell.
- **Saved Places.json:** Takeout GeoJSON (`FeatureCollection`) from Maps (your places). Reads `location.name`, `location.address`, `city`, `note`, `tags`, `google_maps_url`, and `[longitude, latitude]` coordinates. Takeout's known `[0,0]` bug is rejected and coordinates are recovered from the URL when it has them. Missing geometry falls back to URL coordinates.
- **Generic JSON:** a top-level array or `{ "places": [...] }` with common field names is also accepted.
- **Duplicate merging:** shared matching logic on both platforms merges duplicates by Place ID, Maps reference, URL, or normalized name within 30 meters, with a name-only fallback for rows that have no URL, IDs or coordinates. Existing place IDs stay stable. Lists and tags are unioned, notes are appended only when new, and notes you edited are preserved while the original Takeout notes remain stored.
- **Review before import:** the preview shows how many places will be added or updated, which lists are involved, warnings for missing or ambiguous links, and sample rows. Importing writes everything locally.
- **Synthetic fixtures:** [`fixtures/takeout`](fixtures/takeout) contains 12 rows across two Saved CSVs and one `Saved Places.json` that collapse to 8 unique places with 4 duplicates merged. Edge fixtures cover Turkish-localized headers, `query_place_id`, and ambiguous links. No real account export is included.
- **Deliberate limits:** CSV exports usually lack coordinates. Spotmark does not geocode or guess them; the fields stay blank and editable. Takeout `.zip` archives are not opened directly, so unzip first and choose the CSV/JSON files. The system file picker is not automated in the test suite; the same importer is exercised through the bundled sample preview and unit tests.

### Organize and edit

- Places have one or more color-coded lists, multiple free-form tags, a personal note, city, address, latitude/longitude, Place ID, Maps reference, source link and source label.
- The detail screen shows what is missing and opens an editor for every user-editable field. Saving an edit clears the review flag.
- The original Takeout note stays with the place after you edit the personal note, and both remain searchable.
- Lists can be added, renamed, recolored from an 8-color palette, and deleted. Deleting a list removes it from places and keeps the places.
- A searchable source link and a copy button for the Place ID are available in the detail screen.

### Fuzzy local search

Search covers place name, city, address, tags, list names, personal note, original Takeout note, Place ID and Maps reference. Every query token must match, and results rank by the best matching field, with name weighted highest. Matching is case- and diacritic-insensitive, including Turkish `İ`/`ı`, and tolerates one typo in 4–6 letter words and two in longer words, plus compact subsequences such as `starbks` for `Starbucks Reserve`. Both platforms use the same scoring constants and are tested with the same cases (`resturant`, `cofee`, `museam`, `belem`, `corner wndow`).

### Map and tag filtering

- iOS uses MapKit. Android uses OpenStreetMap tiles through osmdroid, with visible attribution. No map API key is needed on either platform.
- Pins are colored by the place's first list. A selected pin opens a card with the name, location, lists, tags, a Details button and a Navigate button.
- Tag chips filter the map. Filtering to a single place recenters and zooms to it.
- Pins and all other features work offline. Android map imagery needs a network connection; map tiles are not bundled for offline use.

### One-tap navigation to Google Maps

- Both platforms share a universal-link builder for Google Maps directions (`/maps/dir/?api=1&destination=...&travelmode=driving`) and place links (`/maps/search/?api=1&query=...`).
- **Android:** when Google Maps is installed and the place has coordinates, Navigate fires `google.navigation:q=<lat>,<lng>&mode=d` straight to the Maps package, and Open place fires a `geo:` URI. Otherwise it falls back to the universal link in the browser. On the API 35 emulator with Google Maps installed, tapping Navigate opened Google Maps turn-by-turn navigation for the Lisbon place. See the screenshot below.
- **iOS:** Navigate opens the Google Maps universal link. If Google Maps is installed, iOS hands universal links to it; if not, Safari opens the directions page. The simulator has no Google Maps app, so the Safari fallback is what was verified there.

### Optional smart category suggestions

- Off by default. Settings → Smart categories lets you enable an OpenAI-compatible `/chat/completions` provider by entering a base URL, model and API key. Defaults are `https://api.openai.com/v1` and `gpt-4o-mini`.
- When configured, Place Edit shows **Suggest lists with AI**. One tap sends the place's current name, city, address, tags, note and your existing list names, parses the provider's JSON, and adds the suggested lists to the chips for review. You can remove any chip before saving.
- The core app never calls this provider while it is disabled, and no provider credentials are included. OpenAI needs a paid API key. Local OpenAI-compatible servers work with an empty key; use `http://localhost:11434/v1` from an iOS simulator or `http://10.0.2.2:11434/v1` from an Android emulator (Ollama's default port is 11434).
- The provider request and response parser are unit-tested on both platforms. A live paid provider call was not made. The Android emulator wiring was exercised against a local OpenAI-compatible mock server as described in [`docs/VERIFICATION.md`](docs/VERIFICATION.md), and the iOS view is wired to the same tested code.
- Key storage: iOS stores the key in the Keychain. Android stores it in the app's private SharedPreferences, which is local to the app but not hardware-encrypted in this MVP.

## Screenshots

All screenshots use the synthetic sample library or the public Tour Eiffel share link.

### iOS

| Places | Search | Place detail | Edit place |
| --- | --- | --- | --- |
| ![Places](screenshots/ios/01-places.jpg) | ![Search](screenshots/ios/02-search.jpg) | ![Place detail](screenshots/ios/03-place-detail.jpg) | ![Edit place](screenshots/ios/04-edit-place.jpg) |

| Map with tag filter | Import | Import preview | Settings |
| --- | --- | --- | --- |
| ![Map](screenshots/ios/07-map.jpg) | ![Import](screenshots/ios/05-import.jpg) | ![Import preview](screenshots/ios/06-import-preview.jpg) | ![Settings](screenshots/ios/08-settings.jpg) |

| Native share sheet | Spotmark share extension | Google Maps fallback in Safari |
| --- | --- | --- |
| ![Share sheet](screenshots/ios/09-share-sheet.jpg) | ![Share extension](screenshots/ios/10-share-extension.jpg) | ![Google Maps directions in Safari](screenshots/ios/11-google-maps-handoff.jpg) |

### Android

| Places | Search | Place detail | Edit place |
| --- | --- | --- | --- |
| ![Places](screenshots/android/01-places.jpg) | ![Search](screenshots/android/02-search.jpg) | ![Place detail](screenshots/android/03-place-detail.jpg) | ![Edit place](screenshots/android/04-edit-place.jpg) |

| Map with tag filter | Import preview | Import complete | Settings |
| --- | --- | --- | --- |
| ![Map](screenshots/android/07-map.jpg) | ![Import preview](screenshots/android/05-import-preview.jpg) | ![Import complete](screenshots/android/06-import-complete.jpg) | ![Settings](screenshots/android/10-settings.jpg) |

| Share review from short link | Ambiguous short link | Google Maps navigation | Smart suggestions with local mock |
| --- | --- | --- | --- |
| ![Share review](screenshots/android/08-share-eiffel.jpg) | ![Ambiguous share](screenshots/android/09-share-ambiguous.jpg) | ![Google Maps navigation](screenshots/android/11-google-maps-navigation.jpg) | ![Smart suggestions from a local mock provider](screenshots/android/12-smart-suggestions.jpg) |

## Launch instructions

### Requirements

- **iOS:** macOS with Xcode (built with Xcode 27.3), an iOS 17+ simulator runtime, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). The generated `ios/Spotmark.xcodeproj` is included.
- **Android:** Android SDK with `platforms;android-35`, `build-tools;35.0.0`, platform tools and an emulator or device running API 26+. Gradle 8.9 and Android Gradle Plugin 8.7.3 need a JDK from 17 through 20. The shell used to verify this MVP has Corretto 20 at `~/Library/Java/JavaVirtualMachines/corretto-20.0.2.1/Contents/Home`; the Homebrew default JDK 27 is too new for Gradle 8.9.
- No Node, CocoaPods, Firebase project, Google Maps API key, or AI provider key is required.

### iOS in Xcode or from the terminal

```bash
cd ios
xcodegen generate
open Spotmark.xcodeproj
```

Choose the **Spotmark** scheme and an iPhone simulator, then Run. The scheme builds the app, the `SpotmarkShare` extension, unit tests and UI tests.

Or use the helper script:

```bash
./scripts/run-ios.sh
# optional: start with the synthetic sample library
./scripts/run-ios.sh --uitesting-reset --seed-sample
```

Manual simulator commands:

```bash
xcodebuild -project ios/Spotmark.xcodeproj -scheme Spotmark \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath ios/build/DerivedData build
xcrun simctl boot "iPhone 18 Pro" 2>/dev/null || true
open -a Simulator
xcrun simctl install booted ios/build/DerivedData/Build/Products/Debug-iphonesimulator/Spotmark.app
xcrun simctl launch booted dev.giraycoskun.spotmark
```

For a physical iPhone you need your own development team and an App Group named `group.dev.giraycoskun.spotmark` registered for both bundle IDs, or your own replacement ID in `project.yml`, `Resources/Spotmark.entitlements` and `SpotmarkShare/SpotmarkShare.entitlements`.

### Android in Android Studio or from the terminal

Set the SDK location in `ANDROID_HOME`/`ANDROID_SDK_ROOT` or in `android/local.properties` (`sdk.dir=/path/to/android-sdk`), and point `JAVA_HOME` at JDK 17–20:

```bash
export JAVA_HOME="$HOME/Library/Java/JavaVirtualMachines/corretto-20.0.2.1/Contents/Home"
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools   # adjust to your SDK
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$PATH"
cd android
./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n dev.giraycoskun.spotmark/.MainActivity
```

Or with the helper script (it finds the SDK from the environment or `local.properties`, picks a Corretto 20 or Temurin 17/20 JDK when `JAVA_HOME` is unset, builds, installs and launches):

```bash
./scripts/run-android.sh
# optional: start with the synthetic sample library
./scripts/run-android.sh --ez uitesting_reset true --ez seed_sample true
```

Android Studio can open the `android/` folder directly. Make sure its Gradle JDK is set to JDK 17–20.

### First run tour

1. The Places tab opens with starter lists (`Want to go`, `Favorites`, `Food & drink`, `Outdoors`) and no places.
2. Tap **Load sample library** on the empty state, or go to Import → **Preview synthetic sample library** → **Import 8 places**. The sample set has 12 rows and merges to 8 places across `Starred places` and `Want to go`.
3. Search `belem` or `resturant` in Places to see folding and typo tolerance.
4. Open Map and select `#sunset` to see a single tagged place, then select the pin to open its card.
5. Share a public Google Maps place link to Spotmark from the system share sheet. On iOS use any app's Share action and choose Spotmark; on Android use Share → Spotmark. For a repeatable test link without a real export, use `https://maps.app.goo.gl/CdynKSHT16bufnAp9` (Tour Eiffel, public link observed while building this MVP). Share `https://maps.app.goo.gl/Vx4THqZrKdodVNYx6` to see the ambiguous-link form with Save disabled until you enter a name.
6. Open a place and tap **Navigate in Google Maps**. On Android with Google Maps installed it opens turn-by-turn navigation directly when coordinates exist; otherwise the universal link opens in a browser.

The test launch extras used for screenshots and QA are documented in [`docs/VERIFICATION.md`](docs/VERIFICATION.md).

## Tests and verification

```bash
# iOS: 54 unit tests + 5 UI tests, including the native share extension flow
cd ios
xcodebuild test -project Spotmark.xcodeproj -scheme Spotmark \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -derivedDataPath build/DerivedData

# Android: 50 JVM unit tests
cd android
JAVA_HOME="$HOME/Library/Java/JavaVirtualMachines/corretto-20.0.2.1/Contents/Home" \
  ./gradlew testDebugUnitTest
```

The iOS UI suite includes a network-dependent native share test that shares the public Eiffel short link through `UIActivityViewController` and saves it with the `SpotmarkShare` extension. If Google changes or retires that link, swap the URL in `ios/SpotmarkUITests/ShareExtensionUITests.swift` for another public `maps.app.goo.gl` link.

Full evidence, commands, observed outputs, public link expansions, and unverified gaps are in [`docs/VERIFICATION.md`](docs/VERIFICATION.md).

## Smart category provider setup

1. Open **Settings → Smart categories (optional)** and enable **Suggest lists with AI**.
2. Enter a base URL, model and API key.
   - OpenAI: `https://api.openai.com/v1`, `gpt-4o-mini`, and a paid OpenAI API key.
   - Local OpenAI-compatible server: for example `http://localhost:11434/v1` on the iOS simulator or `http://10.0.2.2:11434/v1` on the Android emulator, any model you have pulled, and an empty key.
   - Any other OpenAI-compatible endpoint that implements `POST /chat/completions` works the same way.
3. Open a place → **Edit details** → **Suggest lists with AI**. The request uses the current form fields and existing list names. Returned list names (up to 3) are added to the list chips for you to keep or remove before saving.
4. No provider response is cached and no background requests are made.

Android's network security config allows cleartext traffic only for `localhost`, `127.0.0.1` and the emulator host alias `10.0.2.2`; other endpoints must use HTTPS. iOS allows local networking through App Transport Security.

## Project layout

```text
.
├── ios/
│   ├── project.yml                  XcodeGen definition
│   ├── Shared/                      Models, link parser/resolver, CSV/GeoJSON importer, fuzzy search, navigation URLs, App Group store, theme
│   ├── Spotmark/                    SwiftUI app (Places, Detail, Edit, MapKit map, Import, Settings, optional AI client)
│   ├── SpotmarkShare/               iOS Share Extension UI and item-provider loading
│   ├── SpotmarkTests/               54 unit tests
│   ├── SpotmarkUITests/             4 app UI tests + 1 native share-sheet test
│   └── Spotmark.xcodeproj/          Generated Xcode project
├── android/
│   ├── app/src/main/java/dev/giraycoskun/spotmark/
│   │   ├── core/                    Kotlin port of models, link parser/resolver, importer, fuzzy search, navigation URLs, repository, AI request/response
│   │   ├── ui/                      Jetpack Compose screens, theme, map pin and Maps launcher, ViewModel
│   │   └── MainActivity.kt          Edge-to-edge host and ACTION_SEND share target
│   ├── app/src/main/assets/         Fixtures copied from ../../fixtures at build time
│   └── app/src/test/                50 JVM unit tests
├── fixtures/
│   ├── takeout/                     Synthetic Saved CSVs, Saved Places.json, edge cases
│   └── share_examples.json          Public maps.app.goo.gl examples and observed expansions
├── screenshots/                     Curated iOS and Android screenshots
├── scripts/                         run-ios.sh, run-android.sh
└── docs/VERIFICATION.md             Detailed verification record and gaps
```

## Data and privacy

- **iOS catalog:** `spotmark-catalog.json` in the App Group container `group.dev.giraycoskun.spotmark`, readable by the app and its share extension.
- **Android catalog:** `spotmark-catalog.json` under the app's private `files/spotmark/` directory.
- **Import files:** read locally through the system file picker; nothing is uploaded.
- **Outbound requests:** public Google Maps short-link redirects when resolving a shared short link; Google Maps links you explicitly open; optional AI provider calls when you tap Suggest; OpenStreetMap tile requests on the Android map. There is no analytics, telemetry, account system or cloud sync.

## Limits and gaps

- Built and verified on Mac simulators and emulators only: iPhone 18 Pro (iOS 27.2) and a Pixel 6 profile API 35 Google Play arm64 emulator. No physical device testing, release signing, store packaging or production release was done. Both apps are version `0.1.0` debug builds with a warm light theme and portrait orientation.
- **iOS Google Maps app:** not installed on the simulator. The universal-link fallback opened Safari with the correct Lisbon destination; direct handoff to the installed Google Maps app on a real iPhone was not exercised.
- **Android share source:** the `ACTION_SEND` text target was verified as a registered handler and exercised with the same text payload Google Maps sends, but the share button inside the Google Maps emulator app was not driven.
- **Takeout file pickers:** not automated on either platform. The bundled sample preview and import buttons were driven through the UI, and the CSV/GeoJSON parser and merge logic are covered by unit tests on both platforms. Real Google account exports were not used; the synthetic fixtures follow the documented Takeout shapes.
- **Inactive or expired short links:** error handling exists and is listed in `fixtures/share_examples.json`, but only ambiguous links and valid single-place links were exercised in the app UIs.
- **Smart category suggestions:** no live paid provider call was made. Request construction, response parsing and error handling are unit-tested on both platforms. See the verification doc for the local mock-provider check.
- **Android AI key storage:** private SharedPreferences, without hardware-backed encryption.
- **Android map:** OpenStreetMap tiles require network access for new imagery; no offline tile download manager is included.
- **Google sync:** none. Takeout imports do not update or read live Google Saved Lists, and there is no background sync between the iOS and Android apps.
