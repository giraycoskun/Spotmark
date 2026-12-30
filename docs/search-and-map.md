# Search and map

Spotmark keeps search, map pins and navigation links on-device. This page documents the matching rules, MapKit behavior and Google Maps URL builders so the behavior is predictable when you edit or extend the app.

## Fuzzy search

The search engine is `FuzzySearch` in `ios/Shared/FuzzySearch.swift`. It is deterministic and local: no embeddings, no network calls and no external search service.

### Searchable fields and weights

Each query token is matched against every field of a place. The best field score for a token is multiplied by that field's weight, then averaged across all query tokens.

| Field | Weight |
| --- | --- |
| Place name | 4.0 |
| Tags | 3.0 |
| City | 2.6 |
| List names | 2.2 |
| Personal note | 1.6 |
| Address | 1.5 |
| Imported Takeout note | 1.2 |
| Place ID | 0.9 |
| Maps feature ID | 0.5 |

Every query token must match at least one field, so extra words narrow the result instead of broadening it. When scores tie, results sort by normalized place name, then by most recently updated.

### Folding and token matching

Text is folded with POSIX locale, case-insensitive, diacritic-insensitive and width-insensitive folding, then extra replacements handle `ı`/`İ` to `i`, `ß` to `ss`, `æ` to `ae`, `œ` to `oe`, `ø` to `o`, `đ` to `d` and `ł` to `l`. Punctuation and whitespace split tokens.

Within a field, a token scores:

| Match type | Score |
| --- | --- |
| Whole field equals token | 1.5 |
| Any whole word equals token | 1.4 |
| Field starts with token | 1.25 |
| Any word starts with token | 1.2 |
| Field contains token | 1.0 |
| Typo match | `0.95 - distance / (token.count + 1)` |
| Compact subsequence | `0.55 + 0.2 * density`, when density is at least 0.65 |

Tokens shorter than 4 characters only match by substring or prefix. Tokens of 4–6 characters tolerate one Damerau-Levenshtein edit; tokens of 7 or more characters tolerate two edits, and only against words within that distance in length. Subsequence matching catches compact queries such as `starbks` for `Starbucks Reserve`.

The scoring constants are locked down by `FuzzySearchTests`, including `resturant`, `cofee`, `museam`, `belem`, `corner wndow`, Turkish folding, transpositions and short-token boundaries.

## Map and tag filters

The Map tab (`ios/Spotmark/Features/Map/PlaceMapView.swift`) uses MapKit and requires no map API key.

- Pins are rendered for places with valid coordinates. Pins are colored by the place's first list.
- Selecting a pin opens a card with the place name, location, list and tag chips, a **Details** button and a **Navigate** button.
- Tag chips across the top filter the pins. Choosing a tag with one matching place recenters and zooms the map to that place.
- Saved places, lists, tags and search work offline. Map imagery depends on Apple Maps network availability, and offline tile downloading is not implemented.

Invalid coordinates such as null-island `[0,0]` values are rejected by the coordinate validator and are not plotted.

![Map with tag filter](screenshots/07-map.jpg){ width="260" }

## Google Maps navigation links

`GoogleMapsNavigation` in `ios/Shared/MapsNavigation.swift` builds HTTPS universal links on `www.google.com`. No Google Maps SDK or API key is bundled.

### Directions link

`GoogleMapsNavigation.navigationURL(for:)` builds:

```text
https://www.google.com/maps/dir/?api=1&destination=<lat>,<lng>&destination_place_id=<placeId>&travelmode=driving
```

- Coordinates use six decimal places in the POSIX locale when the place has valid coordinates.
- Without coordinates, the destination falls back to a name and city (without repeating the city when the name already contains it), then the address, then the Place ID.
- `destination_place_id` is included only when a Place ID is present.
- An empty destination returns `nil`, so the button has nothing to open.

### Place link

`GoogleMapsNavigation.placeURL(for:)` builds:

```text
https://www.google.com/maps/search/?api=1&query=<lat>,<lng>&query_place_id=<placeId>
```

It uses the same coordinate and fallback rules as the directions link, with `query` and `query_place_id` parameters.

### Handoff behavior

Tapping **Navigate in Google Maps** opens the directions link, and **Open place** opens the place link. iOS hands a Google Maps universal link to the installed Google Maps app when present; otherwise Safari opens the Google Maps page. The simulator has no Google Maps app, so verification covered the Safari fallback with the correct Lisbon destination coordinates.

![Google Maps fallback in Safari](screenshots/11-google-maps-handoff.jpg){ width="260" }
