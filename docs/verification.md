# Spotmark iOS MVP verification record

Verified on 29 December 2026 (Europe/Istanbul) on the user's Mac. This file records what was exercised, the observed results, and what was not verified. Commands are written for reproduction.

## Result at a glance

| Check | Result | Evidence |
| --- | --- | --- |
| iOS unit tests | 54 passed, 0 failed | `SpotmarkTests`: link parsing, resolver guard helpers, Takeout CSV/GeoJSON import, fuzzy search, navigation URLs, App Group store, AI request/response parsing |
| iOS UI tests | 5 passed, 0 failed | Search/detail, needs-review edit, map/import preview, Navigate handoff to Safari, and a full native share-sheet save of a public short link |
| iOS native share extension | Verified end to end on simulator | Public `maps.app.goo.gl` link resolved to Tour Eiffel, saved from the system share sheet, read back by the app from the App Group catalog |
| iOS Google Maps handoff | Verified fallback to Safari | Simulator has no Google Maps app; Navigate opened the correct Google Maps directions URL in Safari |
| Google Takeout sample import | Verified through the UI and unit tests | 12 rows from 3 files become 8 unique places with 4 duplicates merged |
| Optional AI suggestions | Request and response logic unit-tested; no live provider call driven through the UI | `SmartSuggestionsTests` covers endpoint normalization, request shape, parsing and errors |

## Environment

- macOS 27.2.1 (26B131), arm64.
- Xcode 27.3 (27C47), Swift 6.4.4 compiler in Swift 5 language mode, deployment target iOS 17.0.
- iPhone 18 Pro simulator, iOS 27.2 (`AB1C51D3-DB32-419C-A6BB-977A01B93003`).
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

## Synthetic Takeout fixture results

`fixtures/takeout` is synthetic. Main sample files:

- `Saved/Starred places.csv`: 3 rows, unquoted commas in URLs, notes, tags, comments.
- `Saved/Want to go.csv`: 4 rows, including one row with a duplicate of a starred place, a dropped pin, and a row with no URL.
- `Maps (your places)/Saved Places.json`: 5 GeoJSON features, including zeroed `[0,0]` coordinates, missing geometry, a duplicate place, and a place with no URL or Place ID.

Result in the iOS importer tests and bundled preview: **12 raw rows become 8 unique places**, **4 duplicates merged**, 2 lists (`Starred places`, `Want to go`), 0 skipped.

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
| `https://maps.app.goo.gl/CdynKSHT16bufnAp9` | `https://www.google.com/maps/place/Tour+Eiffel/@48.8579431,2.292255,812m/data=...!1s0x47e66e2964e34e2d:0x8ddca9ee380ef7e0!8m2!3d48.8583701!4d2.2944813...` | Single place; name, pin coordinates, feature ID. Saved from the iOS share sheet. |
| `https://maps.app.goo.gl/5kXBsWLDbmMsxt6R8` | Redirect chain to `https://www.google.com/maps?q=56+Circular+Rd,+Molly+Malone's+Irish+Pub,+Singapore+049411&ftid=0x31da190bc81cca9f:0xa85074372f62d00a...` | Single place by `ftid`; full query text is used as the name, feature key `a85074372f62d00a`, no coordinates. Unit-tested; not saved in the app UI. |
| `https://maps.app.goo.gl/Vx4THqZrKdodVNYx6` | `https://www.google.com/maps/contrib/102857274193873601347/place/ChIJVxO1O5msuEcRB6LE9zTfeWs/@51.194868,6.4340959...` | Contribution page, ambiguous. Unit-tested; the share review requires a name and prefills nothing for ambiguous links. |
| `https://maps.app.goo.gl/cBTwYoeA1SYb141h8` | `https://www.google.com/maps/@/data=!3m1!4b1!4m3!11m2!2s...` | Map view without a single place, ambiguous. Unit-tested. |
| `https://maps.app.goo.gl/8mVTX8tK7qJ2` | HTTP 404 | Treated as inactive/expired with an error message and no place data. Listed as an example; not separately driven through the app UI. |
| `https://maps.app.goo.gl/9ivZQ71CKMqRPDtQA` | HTTP 302 to `https://preview.app.goo.gl/maps.app.goo.gl/9ivZQ71CKMqRPDtQA` (HTTP 200) | Outside the Google Maps redirect allowlist; Spotmark stops instead of following. Not used as a demo link. |

## Screenshot index

`screenshots/ios/01-places.jpg` through `screenshots/ios/11-google-maps-handoff.jpg`: places, search, detail, edit, import, import preview, map, settings, native share sheet, share extension, and Safari handoff. The curated screenshots are committed under `screenshots/ios/` and copied into the public documentation and landing page assets.

## Reproducing the screenshot and QA states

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

## What remains unverified or limited

- No physical iPhone testing. iOS App Group signing on a real device needs the user's development team and a registered App Group.
- No release builds, App Store/TestFlight signing or packaging were done as part of this verification run; native iOS CI and release workflows are managed separately.
- The simulator has no Google Maps app, so direct handoff to an installed Google Maps app was not exercised; the Safari universal-link fallback was verified instead.
- The native share flow was exercised from a real `UIActivityViewController` share sheet presented by the UI-test runner, not from the Google Maps app.
- Real Takeout picks through the system file picker were not automated. Synthetic fixtures and bundled sample preview were exercised; parser and merge code are covered by unit tests.
- Inactive or expired short-link errors are implemented and listed in the fixtures, but only ambiguous links and valid single-place links were exercised through the UI.
- No live paid AI provider call was made, and the iOS UI's HTTP path was not driven against a live or mock provider. Request construction and response parsing are unit-tested.
- Map imagery depends on Apple Maps network availability; offline tile downloading is not implemented.
- There is no live Google sign-in, two-way Google Saved Lists sync, scraping, or private-list automation, by design.
