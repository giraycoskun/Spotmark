# Spotmark test fixtures

All data in `takeout/` is synthetic and written for this repository. No real Google account export is included.

- `takeout/Saved/*.csv` follow Google Takeout's **Saved** export: one CSV per saved list, with the list name taken from the filename. Headers are English or localized around a `URL` column; rows can contain commas inside unquoted URLs (for example dropped-pin coordinates), personal notes, extra tags, and comments.
- `takeout/Maps (your places)/Saved Places.json` follows Google Takeout's **Maps (your places)** GeoJSON export (`Starred places`): coordinates are `[longitude, latitude]`, some are missing or zeroed, and `google_maps_url` may be the only source of coordinates.
- `takeout/Edge cases/` covers a Turkish-localized CSV, `query_place_id`, and links that do not identify one place.
- `share_examples.json` lists public `maps.app.goo.gl` links observed while building Spotmark. They are not personal data and can expire or change upstream.

Expected behavior for the main sample set: 12 raw rows collapse to 8 places. `Time Out Market Lisboa` belongs to both `Starred places` and `Want to go`; the dropped pin and `Jardim Botânico da Ajuda` merge across CSV and JSON exports; the dropped pin and the azulejo museum recover coordinates from their URLs; `No URL place` and `Mystery stop` remain saved with missing metadata.
