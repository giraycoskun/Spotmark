# Features

Spotmark is built around one loop: save a place, organize it, find it again, and hand it back to Google Maps when it is time to go. This page describes each part of that loop and the behavior it guarantees.

## Share to save

The `SpotmarkShare` Share Extension appears in the iOS system share sheet. It shows a review form with editable name, lists, city, tags and note before saving, so nothing is written silently. It accepts Google Maps links and plain text shared as a URL or text item, plus MapKit map items. The main app also accepts incoming Maps links through `spotmark://share?url=...` and its web-link handler, and **Paste Google Maps link** in the add menu or empty state reads a copied share link from the clipboard and shows the same review form.

- **Public short links:** `maps.app.goo.gl` and `goo.gl/maps` links are expanded through a bounded redirect loop (at most 8 hops) with a Google host allowlist that also lets Google's `consent.google.com` redirect complete. Non-Google redirects and inactive links are rejected.
- **Direct links:** Google Maps links are parsed locally without a network request.
- **Place data:** the readable name comes from `/maps/place/...`. An explicit place pin (`!3d`, `!4d`) wins over the camera position (`@lat,lng`) and dropped-pin queries. Place IDs come from `query_place_id` or `place_id` when present. The Maps feature ID (`!1s0x...:0x...`), `ftid` and `cid` are kept separately as a Maps reference, so an absent Place ID is shown as missing instead of being filled with the wrong identifier.
- **Ambiguous links:** list links, contribution/profile pages, directions links, plain searches and short links that expand to them are marked ambiguous. Spotmark leaves name, coordinates, Place ID and Maps reference empty and asks for a name. A query with text plus `ftid` or `query_place_id` is treated as one place, using the full query text as its name without splitting it by guesswork.
- **Duplicate shares:** saving a place that already exists (matching Place ID, Maps reference, URL, or name with nearby coordinates) updates it and adds new lists, tags, notes or missing metadata.
- **Shared storage:** the app and its share extension both use the App Group container `group.dev.giraycoskun.spotmark`.

![Spotmark share sheet](screenshots/09-share-sheet.jpg){ width="230" }
![Spotmark share extension](screenshots/10-share-extension.jpg){ width="230" }

## Organize and edit

Places have one or more color-coded lists, multiple free-form tags, a personal note, city, address, latitude/longitude, Place ID, Maps reference, source link and source label.

- The detail screen shows what is missing and opens an editor for every user-editable field. Saving an edit clears the review flag.
- The original Takeout note stays with the place after you edit the personal note, and both remain searchable.
- Lists can be added, renamed, recolored from an 8-color palette and deleted. Deleting a list removes it from places and keeps the places.
- A source link and a copy button for the Place ID are available in the detail screen.

![Place detail](screenshots/03-place-detail.jpg){ width="230" }
![Edit place](screenshots/04-edit-place.jpg){ width="230" }
![Settings](screenshots/08-settings.jpg){ width="230" }

## Fuzzy local search

Search covers place name, city, address, tags, list names, personal note, original Takeout note, Place ID and Maps reference. Every query token must match, and results rank by the best matching field, with name weighted highest. Matching is case- and diacritic-insensitive, including Turkish `İ`/`ı`, tolerates one typo in 4–6 letter words and two in longer words, and accepts compact subsequences such as `starbks` for `Starbucks Reserve`.

The scoring constants are covered by unit tests (`resturant`, `cofee`, `museam`, `belem`, `corner wndow`). See [Search and map](search-and-map.md) for the matching rules and field weights.

![Fuzzy search](screenshots/02-search.jpg){ width="230" }

## Map and tag filtering

- The Map tab uses MapKit, so no map API key is needed.
- Pins are colored by the place's first list. A selected pin opens a card with the name, location, lists, tags, a Details button and a Navigate button.
- Tag chips filter the map. Filtering to a single place recenters and zooms to it.
- Saved pins and all local features work offline. Map imagery depends on Apple Maps network availability; offline tile downloading is not included.

![Map with tag filter](screenshots/07-map.jpg){ width="230" }

## One-tap navigation to Google Maps

A shared universal-link builder creates Google Maps directions links (`/maps/dir/?api=1&destination=...&travelmode=driving`) and place links (`/maps/search/?api=1&query=...`).

- **Navigate in Google Maps** opens the directions link. If Google Maps is installed, iOS hands the universal link to it; if not, Safari opens the directions page.
- **Open place** opens the universal place link, with coordinates and `query_place_id` when available.

The simulator does not have the Google Maps app, so the Safari fallback was verified there. See [Search and map](search-and-map.md) for URL construction details.

## Optional smart category suggestions

Smart categories are off by default. Settings → Smart categories lets you enable an OpenAI-compatible `/chat/completions` provider by entering a base URL, model and API key. Defaults are `https://api.openai.com/v1` and `gpt-4o-mini`.

When configured, Place Edit shows **Suggest lists with AI**. One tap sends the place's current name, city, address, tags, note and your existing list names, parses the provider's JSON, and adds up to three suggested lists to the chips for review. You can remove any chip before saving.

- The app never calls the provider while it is disabled, and no provider credentials are included.
- OpenAI needs a paid API key. Local OpenAI-compatible servers work with an empty key; use `http://localhost:11434/v1` from an iOS simulator (Ollama's default port is 11434). Other endpoints should use HTTPS.
- The request builder and response parser are unit-tested. A live paid provider call was not made, and the iOS UI's HTTP path was not exercised against a live or mock provider in the verified build.
- The API key is stored in the iOS Keychain.

## Takeout import

Import supports Google Takeout Saved list CSVs, `Saved Places.json` GeoJSON and generic JSON exports. The preview shows how many places will be added or updated, which lists are involved, warnings for missing or ambiguous links, and sample rows. Importing writes everything locally. See [Takeout import](takeout-import.md) for formats and merge rules.

![Import](screenshots/05-import.jpg){ width="230" }
![Import preview](screenshots/06-import-preview.jpg){ width="230" }

## Limits by design

Spotmark is an independent MVP and is not affiliated with Google. It has no Google sign-in, live two-way sync, scraping or private-list automation. Takeout imports are one-way snapshots. The app never geocodes missing coordinates: it recovers them offline from coordinates in Maps URLs and the S2 cell in a Google Maps feature ID, and leaves city/address empty when Takeout omits them. Takeout `.zip` archives are not opened directly. LiveContainer cannot register app extensions, so the native Share Extension only appears when Spotmark is installed as a native app; inside LiveContainer, copy a Google Maps link and use **Paste Google Maps link**, or open a `spotmark://share` link. The [verification record](verification.md) lists the remaining gaps.
