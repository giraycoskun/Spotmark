# Spotmark

Spotmark is a local-first tagging and search companion for Google Maps, built as a native iOS app in this repository. Save a place through the system share sheet, bring in Google Takeout Saved lists, organize places with color-coded lists and tags, search locally with typo tolerance, see saved coordinates on a map, and hand navigation to Google Maps. The core workflow works without accounts or paid credentials.

Spotmark is an independent MVP and is not affiliated with Google. It has no live two-way sync with Google Saved Lists, does no scraping, and does not automate private lists. Takeout imports are one-way snapshots that you can repeat whenever you export again.

![Spotmark library on iPhone](screenshots/ios/01-places.jpg)

## What works

### Share to save, with no guessing

- **Native iOS share target:** the `SpotmarkShare` Share Extension appears in the system share sheet and shows a review form with editable name, lists, city, tags and note before saving. It accepts Maps URLs, plain text URLs or text, and MapKit map items. The main app also opens incoming Maps links through `spotmark://share?url=...`. In the app, **Paste Google Maps link** (add menu or empty state) reads a copied Google Maps share link from the clipboard and opens the same review sheet.
- **Public short links:** `maps.app.goo.gl` and `goo.gl/maps` links are expanded through a bounded redirect loop (at most 8 hops) with a Google host allowlist that also lets Google's `consent.google.com` redirect complete. Non-Google redirects and inactive links are rejected. Direct Google Maps links are parsed locally without a network request.
- **Place data:** the readable place name comes from `/maps/place/...`; an explicit place pin (`!3d`, `!4d`) wins over the camera position (`@lat,lng`) and dropped-pin queries. Place IDs come from `query_place_id` or `place_id` when present. The Maps feature ID (`!1s0x...:0x...`), `ftid`, and `cid` are kept separately as a Maps reference, so an absent Place ID is shown as missing instead of being filled with the wrong identifier.
- **Ambiguous links:** list links, contribution/profile pages, directions links, plain searches, and short links that expand to them are marked ambiguous. Spotmark leaves name, coordinates, Place ID and Maps reference empty and asks for a name. A query with text plus `ftid` or `query_place_id` is treated as one place, using the full query text as its name without splitting it by guesswork.
- **Duplicate shares:** saving a place that already exists (matching Place ID, Maps reference, URL, or name with nearby coordinates) updates it and adds new lists, tags, notes or missing metadata.
- **Shared storage:** the app and its share extension both use the App Group container `group.dev.giraycoskun.spotmark`.

### Google Takeout import

- **Saved CSV files:** one CSV per list, as Takeout exports. List names come from the filenames. Headers can be English or localized (`Title,Note,URL,Tags,Comment`, Turkish, Japanese, and others), found by header names or by position around the `URL` column. Personal notes, comments, tags and address columns are imported. Unquoted commas inside dropped-pin URLs are folded back into the URL cell. Current Saved CSVs have no city, address or coordinate columns; Spotmark recovers coordinates offline from dropped-pin URLs and from the S2 cell in a Google Maps feature ID, and never geocodes names.
- **Saved Places.json:** Takeout GeoJSON (`FeatureCollection`) from Maps (your places). Reads `location.name`, `location.address`, `city`, `note`, `tags`, `google_maps_url`, and `[longitude, latitude]` coordinates. Takeout's known `[0,0]` bug is rejected and coordinates are recovered from the URL when it has them, including the S2 cell in a feature ID. Missing geometry falls back to URL coordinates.
- **Generic JSON:** a top-level array or `{ "places": [...] }` with common field names is also accepted; missing coordinates fall back to URL coordinates and feature-ID S2 cells the same way.
- **Duplicate merging:** duplicates are matched by Place ID, Maps reference, URL, or normalized name within 30 meters, with a name-only fallback for rows that have no URL, IDs or coordinates. Existing place IDs stay stable. Lists and tags are unioned, notes are appended only when new, and notes you edited are preserved while the original Takeout notes remain stored.
- **Review before import:** the preview shows how many places will be added or updated, which lists are involved, warnings for missing or ambiguous links, and sample rows. Importing writes everything locally.
- **Synthetic fixtures:** [`fixtures/takeout`](fixtures/takeout) contains 12 rows across two Saved CSVs and one `Saved Places.json` that collapse to 8 unique places with 4 duplicates merged. Edge fixtures cover Turkish-localized headers, `query_place_id`, and ambiguous links. No real account export is included.
- **Deliberate limits:** Saved CSV exports have no city or address columns. Spotmark never geocodes names; it recovers coordinates offline from Maps URLs and feature-ID S2 cells, and missing fields stay blank and editable. Takeout `.zip` archives are not opened directly, so unzip first and choose the CSV/JSON files. The system file picker is not automated in the test suite; the same importer is exercised through the bundled sample preview and unit tests.

### Organize and edit

- Places have one or more color-coded lists, multiple free-form tags, a personal note, city, address, latitude/longitude, Place ID, Maps reference, source link and source label.
- The detail screen shows what is missing and opens an editor for every user-editable field. Saving an edit clears the review flag.
- The original Takeout note stays with the place after you edit the personal note, and both remain searchable.
- Lists can be added, renamed, recolored from an 8-color palette, and deleted. Deleting a list removes it from places and keeps the places.
- A source link and a copy button for the Place ID are available in the detail screen.

### Fuzzy local search

Search covers place name, city, address, tags, list names, personal note, original Takeout note, Place ID and Maps reference. Every query token must match, and results rank by the best matching field, with name weighted highest. Matching is case- and diacritic-insensitive, including Turkish `İ`/`ı`, and tolerates one typo in 4–6 letter words and two in longer words, plus compact subsequences such as `starbks` for `Starbucks Reserve`. The scoring constants are covered by unit tests (`resturant`, `cofee`, `museam`, `belem`, `corner wndow`).

### Map and tag filtering

- The Map tab uses MapKit, so no map API key is needed.
- Pins are colored by the place's first list. A selected pin opens a card with the name, location, lists, tags, a Details button and a Navigate button.
- Tag chips filter the map. Filtering to a single place recenters and zooms to it.
- Saved pins and all local features work offline. Map imagery depends on Apple Maps network availability; offline tile downloading is not included.

### One-tap navigation to Google Maps

- A shared universal-link builder creates Google Maps directions links (`/maps/dir/?api=1&destination=...&travelmode=driving`) and place links (`/maps/search/?api=1&query=...`).
- **Navigate in Google Maps** opens the directions link. If Google Maps is installed, iOS hands the universal link to it; if not, Safari opens the directions page. The simulator does not have the Google Maps app, so the Safari fallback was what was verified there.
- **Open place** opens the universal place link, with coordinates and `query_place_id` when available.

### Optional smart category suggestions

- Off by default. Settings → Smart categories lets you enable an OpenAI-compatible `/chat/completions` provider by entering a base URL, model and API key. Defaults are `https://api.openai.com/v1` and `gpt-4o-mini`.
- When configured, Place Edit shows **Suggest lists with AI**. One tap sends the place's current name, city, address, tags, note and your existing list names, parses the provider's JSON, and adds the suggested lists to the chips for review. You can remove any chip before saving.
- The app never calls this provider while it is disabled, and no provider credentials are included. OpenAI needs a paid API key. Local OpenAI-compatible servers work with an empty key; use `http://localhost:11434/v1` from an iOS simulator (Ollama's default port is 11434). Other endpoints should use HTTPS.
- The request builder and response parser are unit-tested. A live paid provider call was not made, and the iOS UI's HTTP path was not exercised against a live or mock provider in this build.
- The API key is stored in the iOS Keychain.

## Screenshots

All screenshots use the synthetic sample library or the public Tour Eiffel share link.

| Places | Search | Place detail | Edit place |
| --- | --- | --- | --- |
| ![Places](screenshots/ios/01-places.jpg) | ![Search](screenshots/ios/02-search.jpg) | ![Place detail](screenshots/ios/03-place-detail.jpg) | ![Edit place](screenshots/ios/04-edit-place.jpg) |

| Map with tag filter | Import | Import preview | Settings |
| --- | --- | --- | --- |
| ![Map](screenshots/ios/07-map.jpg) | ![Import](screenshots/ios/05-import.jpg) | ![Import preview](screenshots/ios/06-import-preview.jpg) | ![Settings](screenshots/ios/08-settings.jpg) |

| Native share sheet | Spotmark share extension | Google Maps fallback in Safari |
| --- | --- | --- |
| ![Share sheet](screenshots/ios/09-share-sheet.jpg) | ![Share extension](screenshots/ios/10-share-extension.jpg) | ![Google Maps directions in Safari](screenshots/ios/11-google-maps-handoff.jpg) |

## Launch instructions

### Requirements

- macOS with Xcode (built with Xcode 27.3) and an iOS 17+ simulator runtime.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) only if you want to regenerate the project after changing files or `project.yml`. The generated `ios/Spotmark.xcodeproj` is included.
- No CocoaPods, Firebase project, Google Maps API key, or AI provider key is required.

### Run in Xcode

```bash
cd ios
xcodegen generate
open Spotmark.xcodeproj
```

Choose the **Spotmark** scheme and an iPhone simulator, then Run. The scheme builds the app, the `SpotmarkShare` extension, unit tests and UI tests.

### Run from the terminal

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

### First run tour

1. The Places tab opens with starter lists (`Want to go`, `Favorites`, `Food & drink`, `Outdoors`) and no places.
2. Tap **Load sample library** on the empty state, or go to Import → **Preview synthetic sample library** → **Import 8 places**. The sample set has 12 rows and merges to 8 places across `Starred places` and `Want to go`.
3. Search `belem` or `resturant` in Places to see folding and typo tolerance.
4. Open Map and select `#sunset` to see a single tagged place, then select the pin to open its card.
5. Share a public Google Maps place link to Spotmark from any app's system share sheet and choose Spotmark. For a repeatable test link without a real export, use `https://maps.app.goo.gl/CdynKSHT16bufnAp9` (Tour Eiffel, public link observed while building this MVP). Share `https://maps.app.goo.gl/Vx4THqZrKdodVNYx6` to see the ambiguous-link form with Save disabled until you enter a name.
6. Open a place and tap **Navigate in Google Maps**. On a device with Google Maps installed, iOS can hand the universal link to Google Maps; otherwise Safari opens the directions page.

The test launch arguments used for screenshots and QA are documented in [`docs/verification.md`](docs/verification.md).

## Tests and verification

```bash
cd ios
xcodebuild test -project Spotmark.xcodeproj -scheme Spotmark \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -derivedDataPath build/DerivedData
```

The suite contains **54 unit tests** and **5 UI tests**, including a network-dependent native share test that shares the public Eiffel short link through `UIActivityViewController` and saves it with the `SpotmarkShare` extension. If Google changes or retires that link, swap the URL in `ios/SpotmarkUITests/ShareExtensionUITests.swift` for another public `maps.app.goo.gl` link.

Full evidence, commands, observed outputs, public link expansions, and unverified gaps are in [`docs/verification.md`](docs/verification.md).

## Smart category provider setup

1. Open **Settings → Smart categories (optional)** and enable **Suggest lists with AI**.
2. Enter a base URL, model and API key.
   - OpenAI: `https://api.openai.com/v1`, `gpt-4o-mini`, and a paid OpenAI API key.
   - Local OpenAI-compatible server: for example `http://localhost:11434/v1` in the iOS simulator, any model you have pulled, and an empty key.
   - Any other OpenAI-compatible HTTPS endpoint that implements `POST /chat/completions` works the same way.
3. Open a place → **Edit details** → **Suggest lists with AI**. The request uses the current form fields and existing list names. Returned list names (up to 3) are added to the list chips for you to keep or remove before saving.
4. No provider response is cached and no background requests are made when suggestions are disabled.

The app allows local networking through App Transport Security for local provider servers.

## Website and documentation

The public site combines a landing page at `/` (`website/`) and MkDocs Material technical docs at `/docs` (`docs/`, `mkdocs.yml`, `requirements-docs.txt`). One Docker image (`Dockerfile` plus `deploy/nginx.conf`) serves both routes, and `compose.komodo.yaml` defines the single `spotmark` Komodo stack behind Traefik at `spotmark.vps.giraycoskun.dev`.

The public site stays separate from the private repository: it has no repository links and only copies curated synthetic screenshots into its assets. `.github/workflows/website.yml` builds the docs with `--strict`, checks the landing and docs output with `scripts/check-site.py`, builds the container, and smoke-tests routes and docs assets with `scripts/smoke-site.sh`. Native iOS CI and release workflows use separate files (`.github/workflows/ios-ci.yml` and `.github/workflows/ios-release.yml`).

Local combined preview:

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements-docs.txt
.venv/bin/mkdocs build --strict --site-dir dist/site/docs
cp -R website/. dist/site/
python3 scripts/check-site.py --landing website --docs dist/site/docs
# or run the real container:
docker build -t spotmark-site .
docker run --rm -p 8080:80 spotmark-site
./scripts/smoke-site.sh http://127.0.0.1:8080
```

The stack is prepared but not yet deployed. Before production deployment, confirm the `spotmark.vps.giraycoskun.dev` hostname and TLS, create the `spotmark` Komodo stack with build, webhook and force deploy enabled for `main`, and verify `/` and `/docs/` on the public host. See [`docs/website-and-docs.md`](docs/website-and-docs.md) for the full checklist.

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
├── fixtures/
│   ├── takeout/                     Synthetic Saved CSVs, Saved Places.json, edge cases
│   └── share_examples.json          Public maps.app.goo.gl examples and observed expansions
├── screenshots/ios/                 Curated iOS screenshots
├── website/                         Static landing page sources (index.html, assets/)
├── docs/                            MkDocs Material technical docs and verification.md
├── deploy/nginx.conf                nginx config serving / and /docs/
├── mkdocs.yml                       MkDocs Material site config
├── requirements-docs.txt            Pinned mkdocs and mkdocs-material
├── Dockerfile                       Multi-stage docs build and nginx runtime
├── compose.komodo.yaml              Single Komodo stack behind Traefik
├── scripts/run-ios.sh               Build, install and launch on a simulator
├── scripts/check-site.py            Landing and docs asset/link/privacy checks
├── scripts/smoke-site.sh            HTTP route, docs asset and header checks
└── .github/workflows/website.yml    Website and docs build checks
```

## Data and privacy

- **Catalog:** `spotmark-catalog.json` in the App Group container `group.dev.giraycoskun.spotmark`, readable by the app and its share extension.
- **Import files:** read locally through the system file picker; nothing is uploaded.
- **Outbound requests:** public Google Maps short-link redirects when resolving a shared short link; Google Maps links you explicitly open; optional AI provider calls when you tap Suggest; Apple Maps map imagery. There is no analytics, telemetry, account system or cloud sync.

## Limits and gaps

- Built and verified on the iPhone 18 Pro simulator (iOS 27.2) only. No physical device testing, release signing, TestFlight/App Store packaging or production release was done. The app is version `0.1.1` with a warm light theme and portrait orientation.
- **Google Maps app on iOS:** not installed on the simulator. The universal-link fallback opened Safari with the correct Lisbon destination; direct handoff to an installed Google Maps app on a real iPhone was not exercised.
- **Share source:** the native share flow was exercised with a real `UIActivityViewController` share sheet from the UI-test runner, not from the Google Maps app itself, which is not installed on the simulator. LiveContainer cannot register app extensions, so the native `SpotmarkShare` extension only appears when Spotmark is installed natively; inside LiveContainer, copy the Google Maps share link and use **Paste Google Maps link** in Spotmark, or open a `spotmark://share` link.
- **Takeout file picker:** not automated in the committed test suite. The bundled sample preview and import button were driven through the UI, the Pick Files flow was exercised manually in the simulator with a Saved CSV whose links carry Google Maps feature IDs, and the CSV/GeoJSON parser and merge logic are covered by unit tests. Real Google account exports were not used; the synthetic fixtures follow the documented Takeout shapes.
- **Inactive or expired short links:** error handling exists and is listed in `fixtures/share_examples.json`, but only ambiguous links and valid single-place links were exercised in the app UI.
- **Smart category suggestions:** no live paid provider call was made, and the iOS UI's HTTP path was not driven against a provider. Request construction, response parsing and error handling are unit-tested.
- **Google sync:** none. Takeout imports do not update or read live Google Saved Lists, and there is no background sync.
