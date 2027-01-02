# Spotmark

**A local-first tagging and search companion for Google Maps, built as a native iOS app.**

Spotmark saves places from the iOS share sheet, imports Google Takeout Saved lists and Saved Places exports, organizes places with color-coded lists and tags, searches locally with typo tolerance, shows saved coordinates on a MapKit map, and hands navigation to Google Maps. The core workflow works without an account, a backend or paid credentials.

[Getting started](getting-started.md){ .md-button .md-button--primary }
[Read the features](features.md){ .md-button }

!!! info "Independent project"

    Spotmark is an independent MVP and is not affiliated with Google. It has no live two-way sync with Google Saved Lists, does no scraping, and does not automate private lists. Takeout imports are one-way snapshots that you can repeat whenever you export again.

![Spotmark Places screen](screenshots/01-places.jpg){ width="280" }

## What works today

| Area | What works |
| --- | --- |
| Share to save | The native `SpotmarkShare` extension appears in the iOS share sheet with an editable review form. It accepts Maps URLs, plain text URLs or text, and MapKit map items. Public `maps.app.goo.gl` and `goo.gl/maps` links are expanded through a bounded redirect loop with a Google host allowlist (including Google's consent redirect); direct Google Maps links are parsed locally. Ambiguous links ask for a name and leave guessed fields empty. The app also opens incoming Maps links through `spotmark://share?url=...` and can paste a copied Google Maps link from the add menu or empty state. |
| Takeout import | One CSV per saved list, `Saved Places.json` GeoJSON and generic JSON arrays or `{ "places": [...] }` are accepted. List names come from CSV filenames, headers can be localized, and duplicates are merged by Place ID, Maps reference, URL or normalized name within 30 meters. Coordinates are recovered offline from Maps URLs and from the S2 cell in a Google Maps feature ID; names are never geocoded. |
| Organize and edit | Places have multiple color-coded lists, free-form tags, a personal note, city, address, coordinates, Place ID, Maps reference and source link. The detail view shows missing metadata and opens an editor for every user-editable field. |
| Fuzzy local search | Search covers place name, city, address, tags, list names, personal note, original Takeout note, Place ID and Maps reference. Every query token must match, results rank by the best field, and matching folds case and diacritics, including Turkish `İ`/`ı`. |
| Map and tag filtering | The Map tab uses MapKit and needs no map API key. Pins are colored by the place's first list, tag chips filter the map, and selecting a pin opens a card with Details and Navigate actions. |
| Google Maps handoff | One-tap navigation opens a Google Maps directions universal link; opening a place uses the place universal link with coordinates and `query_place_id` when available. iOS hands the link to the Google Maps app when installed and falls back to Safari. |
| Optional smart categories | Off by default. When enabled, Place Edit sends the current form fields and existing list names to an OpenAI-compatible `/chat/completions` endpoint and adds up to three suggested list chips for review. The API key is stored in the iOS Keychain. |
| Privacy | No accounts, no backend, no analytics or telemetry. The catalog is a JSON file in the shared App Group container, and import files stay on the device. |

## Documentation map

- [Getting started](getting-started.md): requirements, Xcode and terminal launch, first-run tour, deterministic launch arguments and physical-device signing notes.
- [Features](features.md): share extension behavior, place editing, lists, notes, optional smart categories and the edge cases each feature deliberately handles.
- [Takeout import](takeout-import.md): export steps, supported CSV and GeoJSON shapes, duplicate merge rules, preview behavior, limits and the synthetic fixtures.
- [Search and map](search-and-map.md): fuzzy search scoring, folding rules, MapKit pins and tag filters, and Google Maps navigation URL builders.
- [Native iOS](native-ios.md): targets, SwiftUI structure, App Group storage, data models, link parsing, import pipeline and smart suggestion client.
- [Privacy and security](privacy-and-security.md): trust boundaries, outbound requests, redirect allowlists, Keychain usage and the static website hardening.
- [Verification record](verification.md): the full iOS MVP test and screenshot verification log, commands, observed results and unverified gaps.
- [Website and docs](website-and-docs.md): how the landing page at `/` and these docs at `/docs` are built, checked and hosted in one Komodo stack.

## Current limits

- Spotmark is iOS-only (iOS 17+) and was built and verified on the iPhone 18 Pro simulator (iOS 27.2). The v0.1.1 pre-release can be sideloaded through AltStore or SideStore using the public source on the [Spotmark site](https://spotmark.vps.giraycoskun.dev/altstore.json). There is no physical-device verification, App Store packaging or production release yet.
- There is no Google sign-in, live two-way sync, scraping or private-list automation. Takeout `.zip` archives are not opened directly; unzip first and choose the CSV/JSON files.
- Saved CSV exports have no city or address columns. Spotmark never geocodes names; it recovers coordinates offline from Maps URLs and feature-ID S2 cells, and missing fields stay blank and editable.
- LiveContainer cannot register app extensions, so the native Share Extension only appears when Spotmark is installed natively. Inside LiveContainer, copy the Google Maps share link and use **Paste Google Maps link** in Spotmark's add menu or empty state, or open a `spotmark://share` link.
- Saved pins and local features work offline. Apple Maps imagery needs network, and offline tile downloading is not included.
- Smart category request and response handling is unit-tested. No live paid provider call was driven through the app UI in the verification run.
- MapKit pins and tags work without an API key; direct handoff to an installed Google Maps app was not exercised because the simulator has no Google Maps app. The Safari universal-link fallback was verified.

The evidence for each of these points is in the [verification record](verification.md).
