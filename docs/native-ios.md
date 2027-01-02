# Native iOS

Spotmark is a native SwiftUI app for iPhone with an embedded Share Extension. This page maps the repository, targets, storage model and core Swift modules.

## Repository layout

```text
.
├── ios/
│   ├── project.yml                  XcodeGen definition
│   ├── Version.xcconfig             Marketing version and build number
│   ├── altstore.json                AltStore/SideStore source for iOS releases
│   ├── Shared/                      Models, link parser/resolver, CSV/GeoJSON importer,
│   │                                fuzzy search, navigation URLs, App Group store/resolver, theme
│   ├── Spotmark/                    SwiftUI app
│   │   ├── App/                     SpotmarkApp, RootView, LaunchOptions
│   │   ├── Core/                    SmartSuggestions and APIKeyStore
│   │   ├── Design/                  AppComponents, PlaceCard
│   │   ├── Features/                Places, Detail, Edit, Map, Import, Settings
│   │   └── Resources/               Assets.xcassets, Info.plist, Spotmark.entitlements
│   ├── SpotmarkShare/               Share Extension controller and review form
│   ├── SpotmarkTests/               54 unit tests
│   ├── SpotmarkUITests/             4 app UI tests + 1 share-sheet UI test
│   └── Spotmark.xcodeproj/          Generated Xcode project (committed)
├── fixtures/takeout/                Synthetic Saved CSVs, Saved Places.json, edge cases
├── screenshots/ios/                 Curated screenshots from synthetic or public data
├── scripts/run-ios.sh               Build, install and launch on a simulator
└── docs/                            MkDocs Material documentation sources
```

## Targets and build settings

`ios/project.yml` defines four targets:

| Target | Kind | Purpose |
| --- | --- | --- |
| `Spotmark` | iOS app | Places, Map, Import and Settings tabs |
| `SpotmarkShare` | App extension | Share sheet review form and place save |
| `SpotmarkTests` | Unit test bundle | Link parsing, import, search, storage and smart suggestions |
| `SpotmarkUITests` | UI test bundle | Places/search/detail, review edit, map/import preview, navigation handoff and share sheet |

Shared settings:

- Swift 5 language mode, deployment target iOS 17.0.
- iPhone only (`TARGETED_DEVICE_FAMILY: 1`), portrait orientation, Mac Catalyst and Mac Designed for iPhone disabled.
- `MARKETING_VERSION` `0.1.2` and `CURRENT_PROJECT_VERSION` `3` live in `ios/Version.xcconfig`, loaded by `project.yml` through `configFiles`.
- Bundle IDs: `dev.giraycoskun.spotmark`, `dev.giraycoskun.spotmark.share`, `dev.giraycoskun.spotmark.tests` and `dev.giraycoskun.spotmark.uitests`.
- Both app and extension enable the App Group `group.dev.giraycoskun.spotmark`; `SPOTMARK_APP_GROUP_ID` in `project.yml` feeds the entitlements and Info.plist values.
- `fixtures/takeout` is bundled into the app and unit test targets as `TakeoutSamples` resources, powering the sample preview.
- Regenerate the project with `cd ios && xcodegen generate` after changing `project.yml` or adding files.

## App structure

`SpotmarkApp` creates `SpotmarkStore.shared` and passes `LaunchOptions` into `RootView`. `RootView` is a `TabView` with four tabs:

| Tab | View | Role |
| --- | --- | --- |
| Places | `PlacesView` | Search, list filters, place cards, empty state and sample loading |
| Map | `PlaceMapView` | MapKit pins, tag filters and selected place card |
| Import | `ImportView` / `ImportPreviewView` | File picker, sample preview and batch review |
| Settings | `SettingsView` | Smart categories, list management and local data controls |

`LaunchOptions` parses the QA arguments documented in [Getting started](getting-started.md) so UI tests and screenshots can reset the catalog, load sample data, open a place, filter tags or select a tab.

The app uses a warm light theme defined in `ios/Shared/Theme.swift` (`SpotmarkTheme`): background `#F7F3EA`, surface `#FFFDF8`, muted surface `#EFE8DA`, ink `#1D2B26`, secondary ink `#5F6F67`, accent `#D9552A`, teal `#1F6F63` and hairline `#E4DCCD`.

## Data model and storage

### App Group catalog

`SpotmarkStore` is a `@MainActor ObservableObject` that owns a `Catalog` and persists it as `spotmark-catalog.json` in the App Group container `group.dev.giraycoskun.spotmark`.

`SpotmarkAppGroup` in `ios/Shared/SpotmarkAppGroup.swift` resolves the granted container at runtime. Xcode and paid-account builds grant the canonical group; AltStore and SideStore re-sign sideloaded builds under the user's team and may rename the group (usually by appending `.<TEAMID>`). The resolver checks `ALTAppGroups` and the embedded provisioning profile, prefers the canonical group and derived names deterministically, and returns the same identifier for the app and its share extension.

- Encoding is JSON with ISO-8601 dates, pretty-printed and sorted keys, written atomically.
- When the App Group container is unavailable (for example an unsigned preview), it falls back to Application Support.
- On load, if the catalog cannot be decoded, the corrupt file is moved to `spotmark-catalog.corrupt-<timestamp>.json` and the store starts fresh with an error message.
- Starter lists (`Want to go`, `Favorites`, `Food & drink`, `Outdoors`) are seeded when the catalog is first created.
- Sanitizing on load deduplicates list names and tags, drops references to deleted lists, and preserves the original imported note when a personal note was edited.

### Models

| Type | Main fields |
| --- | --- |
| `Place` | `id`, `name`, `city`, `address`, `latitude`, `longitude`, `placeId`, `featureId`, `featureKey`, `sourceURL`, `note`, `importedNote`, `tags`, `categoryIds`, `source`, `needsReview`, timestamps |
| `Category` | `id`, `name`, `colorHex`, `createdAt` |
| `Catalog` | `places` and `categories` arrays |
| `PlaceSource` | `manual`, `share`, `takeoutCSV`, `takeoutJSON`, `sample` |
| `ImportedPlace` / `ImportBatch` | Parsed import rows, merge logic, issues, file names and raw row counts |

`TextNormalizer` provides the folded text and token helpers shared by search, duplicate checks and list name matching. `Place.missingMetadataLabels` drives the "Some details are missing" banner in the detail screen.

### Shared container between app and extension

The share extension runs in its own process and creates its own `SpotmarkStore` pointing at the same App Group file. When the main app returns to the foreground it reloads the catalog so places saved from the extension appear without a restart.

## Maps link parsing and resolution

`MapsLinkParser` handles direct Google Maps URLs locally. `MapsLinkResolver.resolve(text:)` runs the network path only for public short links.

- Extraction accepts full `http(s)` URLs, bare `maps.app.goo.gl/<code>` links, `goo.gl/maps/<code>` links and Google Maps URLs embedded in shared text. Trailing sentence punctuation is stripped, while apostrophes inside URLs are kept.
- Short links are canonicalized to `https://maps.app.goo.gl/<code>` or `https://goo.gl/maps/<code>` with a character allowlist before any network request.
- The resolver follows redirects manually for at most 8 hops. Every hop must stay on an allowed Google host (`maps.app.goo.gl`, `goo.gl` or a Google country domain). Non-Google redirects fail the resolve, and HTTP errors such as 404 become an inactive-link error.
- Direct links are classified as `place`, `ambiguous`, `notMaps` or `error`. Place links read the place name from `/maps/place/...`, prefer explicit `!3d`/`!4d` pin coordinates over the `@lat,lng` camera position, read Place IDs from `query_place_id` or `place_id`, and keep the feature ID (`!1s0x...:0x...`), `ftid` and `cid` separately as `featureId` / `featureKey`.
- Ambiguous links leave name, coordinates, Place ID and Maps reference empty and set `needsReview`; the share review form requires a name before saving.

## Takeout importer

`TakeoutImporter` parses a batch of `ImportFile` values (filename plus data) and returns an `ImportBatch`.

- CSV detection handles RFC 4180 quoting, unquoted commas inside dropped-pin URLs, localized headers and list names taken from filenames.
- GeoJSON detection reads `Saved Places.json` features, rejects `[0,0]` coordinates, recovers coordinates from `google_maps_url` and handles missing geometry.
- Generic JSON accepts a top-level array or an object with `places`.
- `ImportedPlace.matches` implements Place ID, Maps reference, URL and normalized-name-within-30-meters duplicate detection, plus the name-only fallback for records with no IDs, URLs or coordinates.
- `ImportedPlace.merge` unions lists and tags, fills missing fields, appends only new notes and keeps the review flag only when every merged row still needs review.

The app previews the batch before writing to the store, showing added, merged and skipped counts, lists, warnings and sample rows. The same import and merge logic is exercised through the bundled sample preview and `TakeoutImporterTests`.

## Smart suggestions client

`SmartSuggestions` in `ios/Spotmark/Core/SmartSuggestions.swift` contains the optional AI feature.

| Setting | Default | Storage |
| --- | --- | --- |
| Enabled | `false` | `UserDefaults` key `aiSuggestionsEnabled` |
| Base URL | `https://api.openai.com/v1` | `UserDefaults` key `aiEndpoint` |
| Model | `gpt-4o-mini` | `UserDefaults` key `aiModel` |
| API key | empty | iOS Keychain, service `dev.giraycoskun.spotmark.ai`, account `provider-api-key` |

Endpoint normalization adds `/v1` or `/chat/completions` only when needed to reach a chat completions URL. The request body sends the place's current name, city, address, tags, note and existing list names as context, and asks for at most three list names. The response parser accepts a JSON array or a fenced JSON block inside the assistant message and falls back to cleaning bullet lines. No provider request is made while the feature is disabled.

The API key is stored with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and is never written to the catalog, logs or exports. The app's `Info.plist` enables `NSAllowsLocalNetworking` so local OpenAI-compatible servers such as Ollama on `http://localhost:11434/v1` work from the simulator.

## Verification and CI boundaries

- Unit coverage lives in `ios/SpotmarkTests/`: `MapsLinkParserTests` (12), `TakeoutImporterTests` (7), `FuzzySearchTests` (9), `MapsNavigationTests` (7), `SpotmarkStoreTests` (8) and `SmartSuggestionsTests` (9).
- UI coverage lives in `ios/SpotmarkUITests/`: four app tests and one network-dependent share-sheet test.
- The complete verification log is in the [verification record](verification.md).
- Website and docs checks live in `.github/workflows/website.yml`. Native iOS CI and release workflows are separate files and are not part of the website workflow.
