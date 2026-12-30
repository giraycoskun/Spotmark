# Website and docs

The public Spotmark site combines a static landing page at `/` with MkDocs Material technical docs at `/docs`. One Docker image serves both routes, and one Komodo stack named `spotmark` runs it behind the existing Traefik proxy.

## Site architecture

| Part | Source | Output route |
| --- | --- | --- |
| Landing page | `website/index.html`, `website/assets/` | `/` |
| AltStore source and IPA | `website/altstore.json`, `website/altstore/Spotmark-<version>.ipa` | `/altstore.json`, `/altstore/` |
| Technical docs | `docs/`, `mkdocs.yml`, `requirements-docs.txt` | `/docs/` (with `/docs` redirecting to `/docs/`) |
| Runtime | `deploy/nginx.conf`, nginx Alpine image | Port 80 inside the container |
| Stack | `compose.komodo.yaml` | Traefik on the external `proxy` network |

The landing page is plain HTML and CSS with no JavaScript, remote fonts or third-party requests. The docs use Material for MkDocs with `font: false`, a local logo/favicon and `strict: true`. Because the repository is private, `mkdocs.yml` has no `repo_url`, `edit_uri` or social repository icon, and the landing page does not link to the repository.

The public AltStore source at `https://spotmark.vps.giraycoskun.dev/altstore.json` is generated from `ios/altstore.json` by `ios/scripts/sync-site-altstore.py`, which rewrites the icon, screenshot and download URLs to the public site. Because the GitHub repository and its release assets are private and return 404 to unauthenticated clients, `ios-release.yml` also copies each built IPA to `website/altstore/Spotmark-<version>.ipa` and commits the refreshed source to `main`; AltStore and SideStore can then fetch both files from the public site. The landing page's AltStore install card opens `altstore-classic://source?url=...` on an iPhone and shows the source URL and IPA links for SideStore or manual install.

The Dockerfile is multi-stage:

1. `python:3.12-slim` installs `requirements-docs.txt` and runs `mkdocs build --strict --site-dir /docs-site`.
2. `nginx:1.30.9-alpine` copies `deploy/nginx.conf`, `website/` to `/usr/share/nginx/html/` and the built docs to `/usr/share/nginx/html/docs/`.

The container exposes `/healthz` for health checks and serves `/docs/` from the built docs directory. `nginx -t` and the container health check validate the config and both routes.

## Local preview

Install the docs dependencies once:

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements-docs.txt
```

Serve live docs while editing:

```bash
.venv/bin/mkdocs serve
```

Build the combined site that matches the container layout:

```bash
.venv/bin/mkdocs build --strict --site-dir dist/site/docs
cp -R website/. dist/site/
python3 scripts/check-site.py --landing website --docs dist/site/docs
```

Run the combined stack locally with Docker when Docker is available:

```bash
docker build -t spotmark-site .
docker run --rm -p 8080:80 spotmark-site
./scripts/smoke-site.sh http://127.0.0.1:8080
```

`scripts/smoke-site.sh` checks:

- `/` returns 200 HTML with the Spotmark title, version/install links and landing assets load.
- `/altstore.json` returns 200 and the versioned `/altstore/Spotmark-<version>.ipa` matches the file in the repository.
- `/docs` redirects to `/docs/`.
- `/docs/` returns 200 with the docs title, a docs stylesheet loads, `assets/logo.svg` loads and `search/search_index.json` contains Spotmark.
- A nested docs page (`/docs/getting-started/`) returns 200.
- Missing landing and docs routes return 404 and security headers are present.

`dist/` and `site/` are ignored by Git.

## Website build checks

`.github/workflows/website.yml` is a separate workflow file from the native iOS CI and release workflows (`.github/workflows/ios-ci.yml` and `.github/workflows/ios-release.yml`). It runs on pushes and pull requests for `main` and `dev`, plus manual dispatch:

1. Check out the repository and install Python 3.12 with pip caching keyed on `requirements-docs.txt`.
2. Build docs with `mkdocs build --strict`.
3. Assemble the combined site in `dist/site` and run `python3 scripts/check-site.py`.
4. Build the Docker image, start it on port 8080, wait for `/healthz`, run `scripts/smoke-site.sh`, and print container logs on failure.

`scripts/check-site.py` uses only the Python standard library. It verifies:

- The landing page has a title, description, viewport meta, `/docs/` link and local asset references that all exist.
- The landing header version badge shows the `MARKETING_VERSION` from `ios/Version.xcconfig` marked `pre-release`, and the hero shows the "Pre-release software" warning naming that version. Pass `--version-file` to check a different version config.
- The landing page has an `altstore-classic://source?url=...` install link, and the public `website/altstore.json` latest version matches `ios/Version.xcconfig`, its icon and screenshot URLs resolve to local files, and every listed IPA exists in `website/altstore/` with the declared size.
- Every `src` and stylesheet/script reference on the landing page is local.
- The public output contains no links to the private repository, no local agent scratch paths, no Android screenshot paths and no private key markers.
- Every Markdown page in `docs/` produced an HTML page in the built docs, `search/search_index.json` exists and the docs HTML references resolve to built assets.

## Komodo stack and Traefik

`compose.komodo.yaml` defines one service:

```yaml
services:
  spotmark:
    build: .
    restart: unless-stopped
    networks:
      - proxy
    labels:
      - "traefik.enable=true"
      - "traefik.http.routers.spotmark.rule=Host(`spotmark.vps.giraycoskun.dev`)"
      - "traefik.http.routers.spotmark.entrypoints=websecure"
      - "traefik.http.routers.spotmark.tls.certresolver=letsencrypt"
      - "traefik.http.services.spotmark.loadbalancer.server.port=80"

networks:
  proxy:
    external: true
```

The stack needs no environment file, host volume, secrets or database. The default hostname is `spotmark.vps.giraycoskun.dev`, whose DNS record currently points to the VPS; `spotmark.giraycoskun.dev` currently resolves through Cloudflare and is not used by the default stack.

Expected Komodo configuration, following the same conventions as the Hubblarr stack:

| Setting | Value |
| --- | --- |
| Repository | private Spotmark repository (configured in Komodo; not linked from the public site) |
| Branch | `main` |
| Compose file | `compose.komodo.yaml` |
| Builds | enabled |
| Webhooks | enabled for signed pushes to `main` |
| Force deploy | enabled so source-only pushes rebuild the static image |
| Automatic pulls, polling, auto updates | disabled |
| External network | `proxy` already present on the host |
| Host path | none; static image only |

The image has a `HEALTHCHECK` that calls `http://127.0.0.1/healthz` and `http://127.0.0.1/docs/`. Traefik terminates TLS with the `letsencrypt` resolver and forwards to port 80.

## First production deployment checklist

The stack is prepared and verified locally, but it has not been deployed to the VPS. Before production deployment:

1. Confirm the hostname `spotmark.vps.giraycoskun.dev` with the DNS record, or choose a different hostname and update the Traefik `Host` rule, the landing page canonical/Open Graph URLs and `MKDOCS_SITE_URL` / `site_url` if needed.
2. Confirm the VPS can obtain a Let's Encrypt certificate for that hostname and that the external `proxy` network is present.
3. Create the `spotmark` stack in Komodo pointing at the private Spotmark repository with the settings above. Because the repository is private, confirm Komodo has Git credentials that can clone it.
4. Configure the GitHub webhook (`https://vps.giraycoskun.dev/hooks/spotmark`, following the repository's Komodo webhook convention) or trigger the first deploy from Komodo.
5. Merge the website change into `main` (after review) and verify `/`, `/docs/`, `/docs/getting-started/`, `/docs/assets/logo.svg`, `/docs/search/search_index.json` and the `/docs` redirect on the public hostname.
6. Only then keep or adjust the landing page's canonical/Open Graph URLs and any public docs links.

No GitHub Pages deployment is configured for this repository. The public site is served from the private repository's built container image, so the source and Git history stay private.
