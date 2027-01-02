# Changelog

All notable changes to the native Spotmark iOS app are recorded here. The app
uses semantic versioning and publishes releases from tags named
`ios-v<major>.<minor>.<patch>`.

## [Unreleased]

## [0.1.2] - 2027-01-02

### Added

- Places now offers **Paste Google Maps link** in the add menu and empty state. It reads
  a copied Google Maps share link and opens the same save-review sheet as the Share
  Extension, so LiveContainer users can save places without a share-sheet entry.

### Fixed

- Takeout Saved CSV, GeoJSON and generic JSON imports recover coordinates offline from
  Google Maps feature IDs (`!1s0x<cell>:0x<place>`) when no explicit coordinates or
  geometry are present, so names-only Saved CSV exports place pins on the map.
- Places without city or address now show their coordinates in location text instead
  of a blank location.
- Public `maps.app.goo.gl` short links that redirect through Google's consent page now
  resolve instead of failing with a redirect loop.
- The Share Extension activation rule now accepts URLs, plain text and MapKit map
  items shared as URL, text or map-item attachments, and decodes URL data payloads.
- The app now opens incoming Maps links shared through `spotmark://share?url=...` or
  as a web link into the same save-review sheet.

## [0.1.1] - 2026-12-31

### Fixed

- Takeout CSV and GeoJSON imports now request file copies inside LiveContainer
  guests, so choosing files in the Files picker and tapping Open returns the
  selection instead of stalling.
- Picked files are read through `NSFileCoordinator` off the main thread, so
  Files and iCloud Drive URLs load correctly, with a reading indicator while
  selected files are processed.

## [0.1.0] - 2026-12-29

### Added

- Local-first iOS place library with Google Takeout CSV/GeoJSON import, fuzzy
  search, list and tag filtering, map pins and Google Maps navigation handoff.
- `SpotmarkShare` Share Extension in the system share sheet with a review form
  that saves places through the shared App Group container.
- Native iOS CI and tag-driven sideload release workflow with Share Extension
  packaging, ad-hoc App Group signing, IPA verification and AltStore source.
