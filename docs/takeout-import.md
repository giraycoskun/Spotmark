# Takeout import

Spotmark imports your saved places from Google Takeout as one-way snapshots. Import as often as you like: existing places keep their IDs, duplicate rows merge, and new lists, tags, notes or missing fields are folded into your library.

## Export from Google Takeout

1. Open [takeout.google.com](https://takeout.google.com) and deselect everything, then choose **Saved** for one CSV per list and/or **Maps (your places)** for `Saved Places.json`.
2. Download and unzip the archive. Spotmark does not open `.zip` archives directly, so unzip first.
3. In Spotmark, open the **Import** tab and tap **Choose Takeout files**. You can select several CSV and JSON files at once, or preview the synthetic sample library first.

Keep CSV and JSON files together when importing in one batch if you want cross-file duplicate merging to happen before review.

## Supported formats

### Saved list CSV files

- One CSV per list, as Takeout exports. List names come from the filenames.
- Headers can be English or localized (`Title,Note,URL,Tags,Comment`, Turkish, Japanese and others). They are found by header names or by position around the `URL` column.
- Personal notes, comments, tags and address columns are imported.
- Unquoted commas inside dropped-pin URLs are folded back into the URL cell.
- A four-column export such as `Title,Note,URL,Address` is also supported.
- Current Saved CSVs usually contain only `Title,Note,URL,Tags,Comment`: no city, address or coordinate columns. Spotmark recovers coordinates offline from the Maps URL when it can: dropped-pin URLs carry coordinates directly, and place links carry a Google Maps feature ID whose first S2 cell encodes the location. Names are never geocoded.

### Saved Places.json

- Takeout GeoJSON (`FeatureCollection`) from **Maps (your places)**.
- Reads `location.name`, `location.address`, `city`, `note`, `tags`, `google_maps_url`, and `[longitude, latitude]` coordinates.
- Takeout's known `[0,0]` bug is rejected and coordinates are recovered from the URL when it has them, including the S2 cell in a feature ID.
- Missing geometry falls back to URL coordinates.
- `Saved Places.json` becomes the `Starred places` list unless the file names a list.

### Generic JSON

A top-level array or `{ "places": [...] }` with common field names is also accepted. Missing coordinates fall back to URL coordinates and feature-ID S2 cells the same way.

## Duplicate matching and merging

Duplicates are matched by:

1. Place ID
2. Maps reference (`featureId` or `featureKey`)
3. Source URL
4. Normalized name within 30 meters of the other place's coordinates
5. Name-only fallback for rows that have no URL, IDs or coordinates

When two records merge:

- The existing place's ID stays stable.
- Lists and tags are unioned.
- Missing fields are filled from the incoming record, without overwriting values you already have.
- Notes are appended only when new and not already present case-insensitively. Notes you edited are preserved, while the original Takeout note remains stored separately as `importedNote`.

## Review before import

The preview shows how many places will be added or updated, which lists are involved, warnings for missing or ambiguous links, rows merged inside the batch, skipped rows and sample rows. Importing writes everything locally to the App Group catalog.

![Import preview](screenshots/06-import-preview.jpg){ width="260" }

In the main synthetic sample:

- **12 raw rows** from two Saved CSVs and one `Saved Places.json` become **8 unique places**.
- **4 duplicates are merged** in the batch.
- Two lists are created or reused: `Starred places` and `Want to go`.
- Zero rows are skipped.
- `Time Out Market Lisboa` merges three sources and gets both lists, tags `food`, `market`, `friends`, and all four note/comment lines.
- `Jardim Botânico da Ajuda` merges across CSV and JSON, keeps its notes, gets city `Lisboa` and keeps coordinates.
- `Dropped pin near Alfama` rejects the `[0,0]` GeoJSON coordinate and recovers `38.7115, -9.1290` from its Maps URL.
- `Museu Nacional do Azulejo` has null geometry and recovers `38.7246, -9.1149` from its Maps URL.
- `No URL place` and `Mystery stop` import without invention; missing fields stay visible and editable.

## Deliberate limits

- Saved CSV exports have no city or address columns. Spotmark never geocodes names, so city and address stay empty unless an `Address` column or `Saved Places.json` supplies them. Coordinates are recovered offline from dropped-pin URLs and from the S2 cell in a Google Maps feature ID; places whose URL carries neither stay without coordinates, editable by hand.
- Takeout `.zip` archives are not opened directly; unzip first and choose the CSV/JSON files.
- The system file picker is not automated in the test suite. The same importer is exercised through the bundled sample preview and unit tests.
- There is no live sync with Google Saved Lists. Re-export and import again whenever you want a fresh snapshot.

## Synthetic fixtures

All data in `fixtures/takeout/` is synthetic and written for this repository. No real Google account export is included.

| Fixture | Purpose |
| --- | --- |
| `Saved/Starred places.csv` | 3 rows with unquoted commas in URLs, notes, tags and comments |
| `Saved/Want to go.csv` | 4 rows including a duplicate of a starred place, a dropped pin and a row with no URL |
| `Maps (your places)/Saved Places.json` | 5 GeoJSON features including `[0,0]` coordinates, missing geometry, a duplicate and a place with no URL or Place ID |
| `Edge cases/İstanbul Trip.csv` | Turkish-localized headers (`Başlık,Not,URL,Etiketler,Yorum`) loading 3 places with Turkish notes and tags |
| `Edge cases/Ambiguous links.csv` | A `query_place_id` place plus two search/list links marked needs review with no guessed coordinates or IDs |

`fixtures/share_examples.json` records public `maps.app.goo.gl` links observed while building Spotmark. They are not personal data and may expire or change upstream.
