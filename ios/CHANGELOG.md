# Changelog

All notable changes to the native Spotmark iOS app are recorded here. The app
uses semantic versioning and publishes releases from tags named
`ios-v<major>.<minor>.<patch>`.

## [Unreleased]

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
