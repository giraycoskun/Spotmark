# Spotmark MVP verification record

Verified on 29 December 2026 (Europe/Istanbul) on the user's Mac. This file records what was exercised, the observed results, and what was not verified. Commands are written for reproduction.

## Result at a glance

| Check | Result | Evidence |
| --- | --- | --- |
| iOS unit tests | 54 passed, 0 failed | `SpotmarkTests`: link parsing, resolver guard helpers, Takeout CSV/GeoJSON import, fuzzy search, navigation URLs, App Group store, AI request/response parsing |
| iOS UI tests | 5 passed, 0 failed | Search/detail, needs-review edit, map/import preview, Navigate handoff to Safari, and a full native share-sheet save of a public short link |
| Android JVM unit tests | 50 passed, 0 failed | Same core contracts as iOS, ported to Kotlin and tested against the same fixtures |
| iOS native share extension | Verified end to end on simulator | Public `maps.app.goo.gl` link resolved to Tour Eiffel, saved from the system share sheet, read back by the app from the App Group catalog |
| Android share target | Verified end to end on emulator | `ACTION_SEND` text target registered and exercised with the same payload; Eiffel link saved with coordinates and feature ID |
| Android Google Maps handoff | Verified turn-by-turn launch | Emulator with Google Maps installed and GPS set to Lisbon opened Maps navigation with a 6 min / 950 m route |
| iOS Google Maps handoff | Verified fallback to Safari | Simulator has no Google Maps app; Navigate opened the correct Google Maps directions URL in Safari |
| Google Takeout sample import | Verified through both UIs and tests | 12 rows from 3 files become 8 unique places with 4 duplicates merged |
| Optional AI suggestions | Verified on Android against a local mock provider; unit-tested on both platforms; no live paid provider call | Android Edit place sent the configured request, added suggested lists, persisted a new list; iOS uses the same tested request/response code |

## Environment

- macOS 27.2.1 (26B131), arm64.
- Xcode 27.3 (27C47), Swift 6.4.4 compiler in Swift 5 language mode, deployment target iOS 17.0.
- iPhone 18 Pro simulator, iOS 27.2 (`AB1C51D3-DB32-419C-A6BB-977A01B93003`).
- Android SDK command-line tools at `/opt/homebrew/share/android-commandlinetools`; platforms `android-35`; build-tools `35.0.0`; Google Play arm64 system image `android-35`.
- Android emulator AVD `spotmark_api35` (Pixel 6 profile, 1080 x 2400, Android 15 / API 35, Google Play image, Google Maps installed).
- JDK 20.0.2 (Amazon Corretto) for Gradle. The Homebrew default JDK 27 is too new for Gradle 8.9.
- Gradle 8.9, Android Gradle Plugin 8.7.3, Kotlin 2.0.21, Compose BOM 2024.12.01, osmdroid 6.1.20.
- XcodeGen 2.49.1.

## iOS automated verification

Command used for the full suite:

```bash
cd ios
xcodebuild test -project Spotmark.xcodeproj -scheme Spotmark \
  -configuration Debug \
  -destination 'platform=iOS Simulator,id=AB1C51D3-DB32-419C-A6BB-977A01B93003' \
  -derivedDataPath build/DerivedData
```

Results:

- `SpotmarkTests`: **54 tests, 0 failures**.
  - `MapsLinkParserTests` (12): Eiffel pin-versus-camera precedence, ftid + address query, `query_place_id` kept separate from feature key, dropped pins, ambiguous searches, list/contribution/directions links, short links, non-Google links, cid conversion, Unicode/country domains, zero coordinates.
  - `TakeoutImporterTests` (7): main 12-rows-to-8-places batch, Turkish localized CSV headers and notes, ambiguous links, generic JSON arrays, malformed/empty files, RFC 4180 CSV, 4-column Address export.
  - `FuzzySearchTests` (9): accent/Turkish folding, typos, subsequences, multi-token fields, all-token requirement, tags/lists/notes, imported notes, ranking, empty query, short-token boundaries, Damerau transposition.
  - `MapsNavigationTests` (7): coordinates and Place ID, name/city fallback, city not repeated, place query links, empty/address-only places, null-island rejection.
  - `SpotmarkStoreTests` (8): persistence and reload, category/tag/note merging, re-import without duplication, edited-note preservation, manual validation and category deletion, delete/reset, shared-place add-then-merge, ambiguous share review clearing, starter lists/palette determinism.
  - `SmartSuggestionsTests` (9): endpoint normalization, request body/auth/context, keyless local provider, response cleaning, bullet fallback, empty/unusable output errors, provider error surfacing, malformed envelope, configuration flag.
- `SpotmarkUITests`: **4 tests, 0 failures**.
  - `testLibrarySearchAndDetail`: seeded 8 places; `resturant lisboa` shows the empty state; `belem` finds `Pastéis de Belém`; detail shows the note and Navigate button.
  - `testPlaceNeedsReviewAndEditingClearsBanner`: edge-case fixtures make `Ambiguous coffee search` require review; editing name and city clears the banner and persists the changes.
  - `testNavigateOpensGoogleMapsLinkInBrowserOnSimulator`: tapping Navigate puts Safari in the foreground. The captured Safari screen shows the Google Maps directions page with destination `38.706920, -9.145850` (`screenshots/ios/11-google-maps-handoff.jpg`).
  - `testMapShowsPinnedPlaceAndImportPreview`: `--map-tag sunset --map-place "Miradouro da Senhora do Monte"` shows one tagged pin and its card; Import preview shows 8 places ready; importing reports `Added 0 places · Updated 8 existing places`.
- `ShareExtensionUITests`: **1 test, 0 failures**, about 47 seconds, network-dependent.
  - `testShareShortLinkThroughNativeShareSheet`: resets the catalog, activates the UI-test runner, presents a real `UIActivityViewController` share sheet with the raw URL `https://maps.app.goo.gl/CdynKSHT16bufnAp9`, verifies the Spotmark cell is present, taps it, waits for the `SpotmarkShare` extension form, asserts the name field equals `Tour Eiffel`, taps Save, relaunches the main app, opens the `Tour Eiffel` card, and asserts the coordinates `48.858370, 2.294481` appear and `Needs review` does not.
  - Captured share sheet: `screenshots/ios/09-share-sheet.jpg` (Eiffel link preview, Spotmark app icon in the share sheet).
  - Captured extension UI: `screenshots/ios/10-share-extension.jpg` (`Save to Spotmark`, `Tour Eiffel`, `Coordinates`, `Maps reference`, `Name`, list chips, Save place).
  - App Group catalog after the test contained one place: `Tour Eiffel`, latitude `48.8583701`, longitude `2.2944813`, feature ID `0x47e66e2964e34e2d:0x8ddca9ee380ef7e0`, feature key `8ddca9ee380ef7e0`, source `share`, city empty, `needsReview=false`.
  - This is a real iOS system share sheet hosted by the UI-test runner, not the Google Maps app itself. Google Maps is not installed on the simulator. The link is a third-party public link and may expire; the test is network-dependent by design.

### iOS share extension loading fix found during verification

The first native share test saved successfully, but the captured extension sheet was blank for several seconds while the controller waited for all item providers before adding its SwiftUI view. The controller now embeds the hosting view immediately with a loading state, loads the URL first, and only asks the same provider for plain text when no URL was loaded. The rerun showed the populated form immediately and passed.

## Android automated verification

```bash
cd android
JAVA_HOME="$HOME/Library/Java/JavaVirtualMachines/corretto-20.0.2.1/Contents/Home" \
  ./gradlew testDebugUnitTest
```

Result: **50 tests, 0 failures** across `MapsLinkParserTest` (12), `TakeoutImporterTest` (7), `FuzzySearchTest` (9), `SpotmarkRepositoryTest` (8), `MapsNavigationTest` (7), and `SmartSuggestionsTest` (7). Both the local Gradle 8.9 binary and the generated `./gradlew` wrapper ran the suite.

## Android emulator verification

APK: `android/app/build/outputs/apk/debug/app-debug.apk`, installed on `emulator-5554`.

### Native share target and short-link resolution

1. Registered handlers for a plain-text share:

```bash
adb shell cmd package query-activities --brief -a android.intent.action.SEND -t text/plain
```

The listing included `dev.giraycoskun.spotmark/.MainActivity`.

2. Delivered the Google Maps share payload (same MIME type and extra):

```bash
adb shell am start -a android.intent.action.SEND -t text/plain \
  --es android.intent.extra.TEXT "https://maps.app.goo.gl/CdynKSHT16bufnAp9" \
  -n dev.giraycoskun.spotmark/.MainActivity
```

Observed in the app: the review screen resolved the short link to `Tour Eiffel` and showed success pills `Coordinates`, `Maps reference`, `Name`. See `screenshots/android/08-share-eiffel.jpg`.

3. Tapped Save. The private catalog grew from 8 to 9 places. The saved record:

```json
{
  "name": "Tour Eiffel",
  "city": "",
  "latitude": 48.8583701,
  "longitude": 2.2944813,
  "placeId": "",
  "featureId": "0x47e66e2964e34e2d:0x8ddca9ee380ef7e0",
  "featureKey": "8ddca9ee380ef7e0",
  "sourceURL": "https://maps.app.goo.gl/CdynKSHT16bufnAp9",
  "needsReview": false,
  "source": "SHARE",
  "tags": []
}
```

4. Ambiguous link check: shared `https://maps.app.goo.gl/Vx4THqZrKdodVNYx6`. The review screen showed: `This link opens a list or contribution page, not one place. Add a place manually instead of guessing.` The name field was empty, Save was disabled, and no coordinates or IDs were prefilled. See `screenshots/android/09-share-ambiguous.jpg`.

The target was exercised by sending the `ACTION_SEND` intent directly, not by tapping Share inside the Google Maps emulator app. The intent shape matches the text payload Google Maps shares.

### Takeout sample import and search

1. Reset to an empty library, opened the Import tab, scrolled and tapped **Preview synthetic sample library**.
2. Preview showed: **8 places ready**, **12 rows from 3 files**, **8 new**, **0 will update**, **4 merged in files**, lists `Starred places` (6) and `Want to go` (4). See `screenshots/android/05-import-preview.jpg`.
3. Tapped **Import 8 places**. The Import tab showed **Last import complete**, `Added 8 places · Updated 0 existing places`, and the saved-file label `Saved Places.json · Starred places.csv · Want to go.csv`. See `screenshots/android/06-import-complete.jpg`.
4. Catalog check: 8 places and categories `Want to go`, `Favorites`, `Food & drink`, `Outdoors`, `Starred places`.
5. Opened Places with the `belem` search argument. UI hierarchy showed `1 result`, `fuzzy search`, `Pastéis de Belém`, `Want to go`, `#food`, `#classic`, and the note `Warm custard tart, cinnamon on top`. See `screenshots/android/02-search.jpg`.

Real Google account exports and the Android Storage Access Framework file picker were not exercised. The picker button launches `OpenMultipleDocuments` for CSV/JSON; the importer behind it is the same code covered by the sample flow and unit tests.

### Google Maps navigation handoff

- The Play Store system image includes `com.google.android.apps.maps`.
- Opened the detail screen for `Time Out Market Lisboa` and tapped **Navigate in Google Maps**.
- Android code builds `google.navigation:q=38.706920,-9.145850&mode=d` when Google Maps is installed and coordinates exist (asserted in `MapsNavigationTest`). Logcat showed an `ACTION_VIEW` for `google.navigation:` targeting `com.google.android.apps.maps/com.google.android.maps.MapsActivity`, and `dumpsys activity activities` showed `MapsActivity` as the top resumed activity.
- The emulator was initially at its default location (Mountain View), and Google Maps reported `Can't seem to find a way there` for the Lisbon destination. After setting the emulator GPS near Lisbon with `adb emu geo fix -9.1400 38.7100` and repeating the tap, Google Maps showed an active driving route: **6 min, 950 m**, first turn `toward R. Capelo`. See `screenshots/android/11-google-maps-navigation.jpg`.
- The Android map inside Spotmark uses OpenStreetMap tiles. Its tag-filtered pin and selected-place card are in `screenshots/android/07-map.jpg`.

### Optional AI suggestions against a local OpenAI-compatible mock

This was a local wiring check, not a paid-provider test.

1. Started a throwaway Python HTTP server on port 18765 that accepted `POST /v1/chat/completions`, logged the request, and returned `{"categories":["Starred places","Food & drink","Lisbon favorites"]}`.
2. Wrote app preferences through `run-as` with: enabled `true`, endpoint `http://10.0.2.2:18765/v1`, model `mock-model`, key `test-key`. The Android network security config allows cleartext to `10.0.2.2`.
3. Opened `Time Out Market Lisboa` → Edit → scrolled to Smart categories → tapped **Suggest lists with AI** after the screen showed `Uses mock-model at 10.0.2.2`.
4. Observed request: path `/v1/chat/completions`, `Authorization: Bearer test-key`, model `mock-model`, system prompt requiring JSON list names, user prompt containing the place fields and existing lists.
5. Observed UI: the `Food & drink` and `Lisbon favorites` chips were selected and the message read `Added: Food & drink, Lisbon favorites. Remove any chip above if you do not want it.` The new `Lisbon favorites` category was persisted in the catalog. See `screenshots/android/12-smart-suggestions.jpg`.
6. Removed the mock preferences and stopped the mock server afterwards.

The iOS Smart suggestions UI calls the same `SmartSuggestions` request/parser code covered by its 9 unit tests, but no live or mock HTTP provider call was driven through the iOS UI. No paid provider credentials were available or used.

## Synthetic Takeout fixture results (both platforms)

`fixtures/takeout` is synthetic. Main sample files:

- `Saved/Starred places.csv`: 3 rows, unquoted commas in URLs, notes, tags, comments.
- `Saved/Want to go.csv`: 4 rows, including one row with a duplicate of a starred place, a dropped pin, and a row with no URL.
- `Maps (your places)/Saved Places.json`: 5 GeoJSON features, including zeroed `[0,0]` coordinates, missing geometry, a duplicate place, and a place with no URL or Place ID.

Result on both platforms: **12 raw rows → 8 unique places**, **4 duplicates merged**, 2 lists (`Starred places`, `Want to go`), 0 skipped.

- `Time Out Market Lisboa` merges three sources, gets both lists, tags `food`, `market`, `friends`, and keeps all four note/comment lines.
- `Jardim Botânico da Ajuda` merges the CSV and GeoJSON records, keeps its note/comment lines, gets city `Lisboa`, and keeps coordinates.
- `Dropped pin near Alfama` has `[0,0]` rejected in GeoJSON and recovers coordinates `38.7115, -9.1290` from its Maps URL.
- `Museu Nacional do Azulejo` has null geometry and recovers `38.7246, -9.1149` from its Maps URL.
- `No URL place` and `Mystery stop` are imported without invention; missing fields stay visible and editable.
- Edge case `İstanbul Trip.csv` uses Turkish headers (`Başlık,Not,URL,Etiketler,Yorum`) and loads 3 places with Turkish notes and tags.
- Edge case `Ambiguous links.csv` loads a `query_place_id` place correctly and marks the two search/list links `Needs review` with no guessed coordinates or IDs.

## Public share link observations

Observed with `curl` on 29 December 2026 and recorded in `fixtures/share_examples.json`:

| Short link | Observed first redirect / result | Spotmark behavior |
| --- | --- | --- |
| `https://maps.app.goo.gl/CdynKSHT16bufnAp9` | `https://www.google.com/maps/place/Tour+Eiffel/@48.8579431,2.292255,812m/data=...!1s0x47e66e2964e34e2d:0x8ddca9ee380ef7e0!8m2!3d48.8583701!4d2.2944813...` | Single place; name, pin coordinates, feature ID. Saved from the iOS share sheet and Android share target. |
| `https://maps.app.goo.gl/5kXBsWLDbmMsxt6R8` | Redirect chain to `https://www.google.com/maps?q=56+Circular+Rd,+Molly+Malone's+Irish+Pub,+Singapore+049411&ftid=0x31da190bc81cca9f:0xa85074372f62d00a...` | Single place by `ftid`; full query text is used as the name, feature key `a85074372f62d00a`, no coordinates. Unit-tested; not saved in the app UI. |
| `https://maps.app.goo.gl/Vx4THqZrKdodVNYx6` | `https://www.google.com/maps/contrib/102857274193873601347/place/ChIJVxO1O5msuEcRB6LE9zTfeWs/@51.194868,6.4340959...` | Contribution page, ambiguous. Android share review required a name and prefilled nothing. |
| `https://maps.app.goo.gl/cBTwYoeA1SYb141h8` | `https://www.google.com/maps/@/data=!3m1!4b1!4m3!11m2!2s...` | Map view without a single place, ambiguous. Unit-tested. |
| `https://maps.app.goo.gl/8mVTX8tK7qJ2` | HTTP 404 | Treated as inactive/expired with an error message and no place data. Listed as an example; not separately driven through the app UIs. |
| `https://maps.app.goo.gl/9ivZQ71CKMqRPDtQA` | HTTP 302 to `https://preview.app.goo.gl/maps.app.goo.gl/9ivZQ71CKMqRPDtQA` (HTTP 200) | Outside the Google Maps redirect allowlist; Spotmark stops instead of following. Not used as a demo link. |

## Screenshot index

- iOS: `screenshots/ios/01-places.jpg` through `screenshots/ios/11-google-maps-handoff.jpg` (places, search, detail, edit, import, import preview, map, settings, share sheet, share extension, Safari handoff).
- Android: `screenshots/android/01-places.jpg` through `screenshots/android/12-smart-suggestions.jpg` (places, search, detail, edit, import preview, import complete, map, share review, ambiguous share, settings, Google Maps navigation, mock AI suggestion).
- Original full-resolution captures and logs from this session are under `.amp/in/screens/` and `.amp/in/*.log`; that folder is excluded from Git.

## Reproducing the screenshot and QA states

### iOS launch arguments

These launch arguments are read by `LaunchOptions` and are only used for deterministic QA and screenshots:

```bash
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample --search belem
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample --open-place "Time Out Market Lisboa"
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample --tab map --map-tag sunset --map-place "Miradouro da Senhora do Monte"
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample --tab settings
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --tab import
```

`--seed-edge-cases` together with `--seed-sample` also loads the Turkish CSV and ambiguous-link CSV for the needs-review UI test.

### Android launch extras

`0x10008000` clears the task so new extras are applied on a fresh `onCreate`:

```bash
adb shell am start -f 0x10008000 -n dev.giraycoskun.spotmark/.MainActivity \
  --ez uitesting_reset true --ez seed_sample true --es tab map \
  --es map_tag sunset --es map_place "Miradouro da Senhora do Monte"

adb shell am start -f 0x10008000 -n dev.giraycoskun.spotmark/.MainActivity \
  --es open_place "Time Out Market Lisboa"

adb shell am start -f 0x10008000 -n dev.giraycoskun.spotmark/.MainActivity \
  --es tab places --es search belem

adb shell am start -f 0x10008000 -n dev.giraycoskun.spotmark/.MainActivity --es tab settings
adb shell am start -f 0x10008000 -n dev.giraycoskun.spotmark/.MainActivity --ez uitesting_reset true --es tab import
```

Share payload:

```bash
adb shell am start -a android.intent.action.SEND -t text/plain \
  --es android.intent.extra.TEXT "https://maps.app.goo.gl/CdynKSHT16bufnAp9" \
  -n dev.giraycoskun.spotmark/.MainActivity
```

## What remains unverified or limited

- No physical iOS or Android device testing. iOS App Group signing on a real device needs the user's development team and registered App Group.
- No release builds, store signing/notarization, TestFlight, Play Console packaging, or CI setup.
- iOS Google Maps app handoff was not exercised because the simulator has no Google Maps app; the universal link fallback to Safari was verified instead.
- Android share was exercised as a registered `ACTION_SEND` handler and with a direct text-share intent, not by tapping Share inside the Google Maps emulator app.
- Real Takeout picks through the system file pickers were not automated on either platform. Synthetic fixtures and bundled sample preview were exercised; parser and merge code are covered by unit tests on both platforms.
- No live paid AI provider call was made. Android was exercised against a local OpenAI-compatible mock; iOS provider HTTP UI wiring was not driven.
- Android map tiles come from OpenStreetMap and need network access for new imagery; offline tile download is not implemented.
- The Android AI key is stored in private SharedPreferences without hardware-backed encryption.
- There is no live Google sign-in, two-way Google Saved Lists sync, scraping, or private-list automation, by design.
- iOS and Android are separate native apps with parity in behavior; they do not share a catalog or sync with each other.
