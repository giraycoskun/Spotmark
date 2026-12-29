# Privacy and security

Spotmark has no backend, no account system and no analytics. This page lists where data lives, when the app makes network requests and what the hosted website exposes.

## App data

- **Catalog:** `spotmark-catalog.json` in the App Group container `group.dev.giraycoskun.spotmark`, readable by the app and its share extension. The file contains places, lists, tags, notes, coordinates, Place IDs, Maps references and source links. Sideloaded AltStore/SideStore builds may be re-signed with a renamed group; `SpotmarkAppGroup` resolves the granted group at runtime so both processes use the same container.
- **Import files:** read locally through the system file picker; nothing is uploaded. The bundled sample library is synthetic and lives in the app resources.
- **Smart category settings:** the enabled flag, endpoint and model are stored in `UserDefaults`. The provider API key is stored in the iOS Keychain under service `dev.giraycoskun.spotmark.ai` with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
- **No telemetry:** there is no analytics SDK, crash reporting service, advertising identifier or account identifier.

## Outbound requests

Spotmark only makes these network requests:

| When | Destination | Purpose |
| --- | --- | --- |
| Sharing a public short link | `maps.app.goo.gl` or `goo.gl/maps`, then Google redirect targets | Resolve the place link and read its metadata |
| Tapping Navigate or Open place | `www.google.com` universal link | Hand off to Google Maps or Safari |
| Viewing the map | Apple Maps | Map imagery; local pins and tags still work offline |
| Tapping **Suggest lists with AI** | The OpenAI-compatible endpoint you configured | Optional list suggestions |

Direct Google Maps links and Takeout files are parsed locally and do not trigger a request.

## Short link resolver controls

The resolver follows redirects itself instead of relying on an unrestricted HTTP client:

- Only `https://maps.app.goo.gl/<code>` and `https://goo.gl/maps/<code>` are accepted as short links, with an alphanumeric/underscore/hyphen allowlist for the code.
- Every redirect hop must resolve to an allowed Google host, including Google country domains. A redirect to any other host fails.
- The loop stops after at most 8 hops.
- HTTP failures such as 404 are reported as inactive/expired links with no place data.
- `http` and `https` are the only accepted URL schemes, and non-Google links are rejected as not Google Maps links.

The observed public link cases and their outcomes are recorded in the [verification record](verification.md).

## Smart suggestions privacy

- The feature is off by default. No provider request is made while it is disabled.
- A request is only sent when you tap **Suggest lists with AI** in Edit place.
- The request sends the place's current name, city, address, tags, personal note and your existing list names. It does not send the full catalog.
- Responses are not cached, and no background requests are made.
- The provider API key is stored only in the Keychain. No provider credentials are included in the repository or app bundle.
- OpenAI requires a paid key. Local OpenAI-compatible servers can run with an empty key. The app enables `NSAllowsLocalNetworking` for local servers; other endpoints should use HTTPS.
- Request construction, endpoint normalization, response parsing and error handling are unit-tested. A live paid provider call was not made in the verification run.

## Local storage integrity

- Writes use atomic file replacement so a crash does not leave a partially written catalog.
- A corrupt catalog is moved aside as `spotmark-catalog.corrupt-<timestamp>.json` before starting fresh, and the app surfaces an error message.
- List references are sanitized on load so deleted lists do not linger on places.
- The share extension and app both use the same App Group file; the app reloads on foreground so saved items appear.

## Repository and fixtures

- `fixtures/takeout/` is synthetic and contains no real Google account export.
- `fixtures/share_examples.json` contains public `maps.app.goo.gl` links observed during development; they may expire or change upstream.
- Screenshots in `screenshots/ios/` and the documentation site use the synthetic sample library or public links only.
- No `.env` files, API keys, signing certificates or provisioning profiles are stored in the repository.

## Hosted website and docs

The public site is static: a landing page at `/` (`website/`) and MkDocs Material docs at `/docs`, served together by nginx from a single container built from this repository.

- No backend, form processing, cookies, accounts or analytics run on the site.
- The landing page uses system fonts and local CSS only. There are no CDN scripts, remote fonts, trackers or remote images.
- The docs theme sets `font: false`, uses local assets and has no repository link or edit link because the source repository is private.
- The container only copies `website/`, the built docs output and `deploy/nginx.conf`. A `.dockerignore` excludes Git metadata, agent scratch folders, iOS sources/build output, fixtures, root screenshots and scripts from the build context.
- nginx sends `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`, a restrictive `Permissions-Policy` and a self-only `Content-Security-Policy` (`img-src 'self' data:`, inline styles and scripts only where Material needs them).
- `scripts/check-site.py` fails the build if the public site links to the private repository or references private local paths, and verifies every local asset resolves.

See [Website and docs](website-and-docs.md) for build commands and deployment details.
