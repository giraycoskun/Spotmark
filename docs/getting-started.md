# Getting started

This page covers requirements, running Spotmark on an iOS simulator, the first-run tour and the launch arguments used for repeatable QA and screenshots.

## Requirements

- macOS with Xcode (Spotmark was built with Xcode 27.3) and an iOS 17+ simulator runtime.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) only when you want to regenerate the project after changing files or `ios/project.yml`. The generated `ios/Spotmark.xcodeproj` is committed.
- No CocoaPods, Firebase project, Google Maps API key or AI provider key is required for the core app.

## Run in Xcode

```bash
cd ios
xcodegen generate
open Spotmark.xcodeproj
```

Choose the **Spotmark** scheme and an iPhone simulator, then Run. The scheme builds the app, the `SpotmarkShare` extension, unit tests and UI tests.

## Run from the terminal

```bash
./scripts/run-ios.sh
# start with the synthetic sample library reset and loaded
./scripts/run-ios.sh --uitesting-reset --seed-sample
```

The script boots `iPhone 18 Pro` by default when no simulator is booted. Set `SIMULATOR_NAME` to use another device:

```bash
SIMULATOR_NAME="iPhone 17 Pro" ./scripts/run-ios.sh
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

## Physical iPhone requirements

A physical iPhone needs your own development team and an App Group named `group.dev.giraycoskun.spotmark` registered for both bundle IDs, or your own replacement ID in:

- `ios/project.yml` (`PRODUCT_BUNDLE_IDENTIFIER` and `SPOTMARK_APP_GROUP_ID`)
- `ios/Spotmark/Resources/Spotmark.entitlements`
- `ios/SpotmarkShare/SpotmarkShare.entitlements`

Bundle IDs in the project are `dev.giraycoskun.spotmark` for the app and `dev.giraycoskun.spotmark.share` for the share extension. Both targets use the shared App Group so the extension can write places the app reads. The app and extension resolve the granted group at runtime through `SpotmarkAppGroup`, which also handles renamed groups in AltStore/SideStore sideload builds. App version and build number are set in `ios/Version.xcconfig`.

## Install on iPhone with AltStore or SideStore

The v0.1.1 pre-release is published as an ad-hoc signed sideload IPA for **AltStore Classic** and **SideStore**. No paid Apple Developer account is required. The public source and IPA are hosted on the Spotmark site because the GitHub repository and its release assets are private:

- AltStore / SideStore source: `https://spotmark.vps.giraycoskun.dev/altstore.json`
- Direct IPA download: `https://spotmark.vps.giraycoskun.dev/altstore/Spotmark-0.1.1.ipa`

1. Install [AltStore Classic](https://faq.altstore.io/altstore-classic/your-altstore) with AltServer, or [SideStore](https://sidestore.io/) with its pairing setup, and keep it available for 7-day refresh.
2. Add `https://spotmark.vps.giraycoskun.dev/altstore.json` in **Sources** and choose Spotmark, or download `Spotmark-0.1.1.ipa` and open it in AltStore or SideStore. On an iPhone with AltStore Classic installed, the landing page's **Add to AltStore** button opens AltStore with the source ready to add.
3. Sign in with your own Apple ID. Keep the **Save to Spotmark** Share Extension enabled when signing; removing it removes Spotmark from the system share sheet.
4. Keep Background App Refresh enabled so the signature can be refreshed before it expires. Free Apple IDs can sign at most three sideloaded apps at a time.

The app and Share Extension use separate App IDs and share the App Group provisioned by the sideloader; `SpotmarkAppGroup` resolves the granted group at runtime. v0.1.1 is a pre-release build: expect breaking changes and incomplete flows, and keep backups of anything you import. Physical-device installation and refresh through AltStore or SideStore have not been verified as part of the repository's verification run.

## First-run tour

1. The Places tab opens with starter lists (`Want to go`, `Favorites`, `Food & drink`, `Outdoors`) and no places.
2. Tap **Load sample library** on the empty state, or go to **Import → Preview synthetic sample library → Import 8 places**. The sample set has 12 rows and merges to 8 places across `Starred places` and `Want to go`.
3. Search `belem` or `resturant` in Places to see folding and typo tolerance.
4. Open Map and select `#sunset` to see a single tagged place, then select the pin to open its card.
5. Share a public Google Maps place link to Spotmark from any app's system share sheet and choose Spotmark. For a repeatable test link without a real export, use `https://maps.app.goo.gl/CdynKSHT16bufnAp9` (Tour Eiffel). Share `https://maps.app.goo.gl/Vx4THqZrKdodVNYx6` to see the ambiguous-link form with Save disabled until you enter a name.
6. Open a place and tap **Navigate in Google Maps**. On a device with Google Maps installed, iOS can hand the universal link to Google Maps; otherwise Safari opens the directions page.

## Repeatable launch arguments

`LaunchOptions` reads these arguments for deterministic QA and screenshots:

```bash
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample --search belem
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample --open-place "Time Out Market Lisboa"
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample --tab map --map-tag sunset --map-place "Miradouro da Senhora do Monte"
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --seed-sample --tab settings
xcrun simctl launch booted dev.giraycoskun.spotmark --uitesting-reset --tab import
```

Adding `--seed-edge-cases` with `--seed-sample` also loads the Turkish CSV and ambiguous-link CSV used by the needs-review UI test.

## Sample data and tests

The bundled sample library is synthetic. It contains 12 rows across two Saved CSVs and one Saved Places GeoJSON file that collapse to 8 unique places with 4 duplicates merged. No real Google account export is included.

Run the full iOS suite:

```bash
cd ios
xcodebuild test -project Spotmark.xcodeproj -scheme Spotmark \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -derivedDataPath build/DerivedData
```

The suite contains 54 unit tests and 5 UI tests. The share-sheet UI test resolves a public Google Maps short link over the network, so it needs internet access. Results and known gaps are recorded in the [verification record](verification.md).

## Next steps

- [Features](features.md) explains what each screen does.
- [Takeout import](takeout-import.md) covers real exports and merge behavior.
- [Native iOS](native-ios.md) maps the source layout and storage model.
