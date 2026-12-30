#!/usr/bin/env python3
"""Validate the Spotmark landing page and built MkDocs site before deploy.

Uses only the Python standard library so it runs in CI and locally without
installing additional packages.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlsplit

PRIVATE_MARKERS = (
    "github.com/giraycoskun/Sportmark",
    ".amp/in",
    "screenshots/android",
    "BEGIN PRIVATE KEY",
    "BEGIN RSA PRIVATE KEY",
    "OPENAI_API_KEY=",
)

EXTERNAL_SCHEMES = {"http", "https", "mailto", "tel"}
INSTALL_SCHEMES = {"altstore", "altstore-classic", "sidestore"}
ASSET_TAGS = {"img", "script", "source", "link", "video", "audio", "iframe"}
SPOTMARK_BUNDLE_ID = "dev.giraycoskun.spotmark"


class RefCollector(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.title = ""
        self.meta: dict[str, str] = {}
        self.refs: list[tuple[str, str, str, dict[str, str]]] = []
        self._in_title = False

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        attributes = {name: value or "" for name, value in attrs}
        if tag == "title":
            self._in_title = True
        if tag == "meta":
            key = attributes.get("name") or attributes.get("property")
            if key and "content" in attributes:
                self.meta[key] = attributes["content"]
        for attr in ("href", "src"):
            value = attributes.get(attr)
            if value:
                self.refs.append((tag, attr, value, attributes))

    def handle_endtag(self, tag: str) -> None:
        if tag == "title":
            self._in_title = False

    def handle_data(self, data: str) -> None:
        if self._in_title:
            self.title += data


def collect(path: Path) -> RefCollector:
    parser = RefCollector()
    parser.feed(path.read_text(encoding="utf-8"))
    return parser


def fail(message: str) -> None:
    print(f"FAIL: {message}", file=sys.stderr)
    sys.exit(1)


def inside(base: Path, target: Path, label: str) -> None:
    try:
        target.resolve().relative_to(base.resolve())
    except ValueError:
        fail(f"{label} escapes {base}: {target}")


def resolve_relative(page_dir: Path, allowed_root: Path, ref: str, label: str) -> Path:
    clean = unquote(urlsplit(ref).path)
    if not clean:
        return allowed_root / "index.html"
    if clean.startswith("/"):
        candidate = allowed_root / clean.lstrip("/")
    else:
        candidate = page_dir / clean
    if clean.endswith("/"):
        candidate = candidate / "index.html"
    inside(allowed_root, candidate, label)
    if candidate.is_dir():
        candidate = candidate / "index.html"
    return candidate


def resolve_docs_target(docs: Path, ref: str) -> Path:
    clean = unquote(urlsplit(ref).path)
    if clean in ("/docs", "/docs/"):
        return docs / "index.html"
    rest = clean[len("/docs/"):]
    if rest.endswith("/") or rest == "":
        return docs / rest / "index.html"
    candidate = docs / rest
    inside(docs, candidate, "landing docs link")
    if candidate.is_dir():
        return candidate / "index.html"
    return candidate


def read_marketing_version(version_file: Path) -> str:
    if not version_file.is_file():
        fail(f"missing iOS version file: {version_file}")
    match = re.search(
        r"^[ \t]*MARKETING_VERSION[ \t]*=[ \t]*([^ \t\r\n]+)",
        version_file.read_text(encoding="utf-8"),
        re.MULTILINE,
    )
    if not match:
        fail(f"no MARKETING_VERSION in {version_file}")
    return match.group(1)


def check_public_asset(landing: Path, origin: str, url: str, label: str) -> Path:
    parsed = urlsplit(url)
    if f"{parsed.scheme}://{parsed.netloc}" != origin:
        fail(f"{label} should use {origin}: {url}")
    rel = unquote(parsed.path).lstrip("/")
    if not rel:
        fail(f"{label} has no path: {url}")
    target = landing / rel
    inside(landing, target, label)
    if not target.is_file() or target.stat().st_size == 0:
        fail(f"{label} does not resolve to a non-empty file: {url} ({target})")
    return target


def check_altstore(landing: Path, version: str, origin: str) -> None:
    source_path = landing / "altstore.json"
    if not source_path.is_file():
        fail(f"missing public AltStore source: {source_path}")
    try:
        source = json.loads(source_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        fail(f"invalid public AltStore source {source_path}: {error}")
    if not isinstance(source, dict):
        fail("public AltStore source should be a JSON object")
    if source.get("website") != f"{origin}/":
        fail(f"public AltStore source website should be {origin}/, got {source.get('website')!r}")
    icon = source.get("iconURL")
    if not isinstance(icon, str):
        fail("public AltStore source is missing iconURL")
    check_public_asset(landing, origin, icon, "AltStore iconURL")

    apps = source.get("apps")
    if not isinstance(apps, list) or not apps:
        fail("public AltStore source has no apps")
    app = next(
        (item for item in apps if isinstance(item, dict) and item.get("bundleIdentifier") == SPOTMARK_BUNDLE_ID),
        None,
    )
    if app is None:
        fail(f"public AltStore source is missing {SPOTMARK_BUNDLE_ID}")
    app_icon = app.get("iconURL")
    if not isinstance(app_icon, str):
        fail("public AltStore source app is missing iconURL")
    check_public_asset(landing, origin, app_icon, "AltStore app iconURL")

    screenshots = app.get("screenshots")
    if not isinstance(screenshots, list) or not screenshots:
        fail("public AltStore source app has no screenshots")
    for shot in screenshots:
        if not isinstance(shot, str):
            fail("public AltStore source screenshot entry is not a URL")
        check_public_asset(landing, origin, shot, "AltStore screenshot")

    versions = app.get("versions")
    if not isinstance(versions, list) or not versions:
        fail("public AltStore source app has no versions")
    latest = versions[0]
    latest_version = latest.get("version") if isinstance(latest, dict) else latest
    if str(latest_version).lstrip("v") != version:
        fail(f"public AltStore source latest version {latest_version!r} does not match {version}")

    checked = 0
    for entry in versions:
        if not isinstance(entry, dict):
            fail("public AltStore source has a non-object version entry")
        entry_version = str(entry.get("version", "")).lstrip("v")
        if not entry_version:
            fail("public AltStore source has a version entry without a version")
        url = entry.get("downloadURL")
        if not isinstance(url, str):
            fail(f"public AltStore source version {entry_version} is missing downloadURL")
        expected_path = f"/altstore/Spotmark-{entry_version}.ipa"
        parsed = urlsplit(url)
        if f"{parsed.scheme}://{parsed.netloc}" != origin or parsed.path != expected_path:
            fail(f"public AltStore source downloadURL should be {origin}{expected_path}, got {url}")
        target = landing / expected_path.lstrip("/")
        inside(landing, target, "AltStore IPA")
        if not target.is_file() or target.stat().st_size == 0:
            fail(f"public AltStore source IPA does not exist: {target}")
        size = entry.get("size")
        actual = target.stat().st_size
        if not isinstance(size, int) or size != actual:
            fail(f"public AltStore source says version {entry_version} is {size!r} bytes but {target.name} is {actual} bytes")
        checked += 1

    print(f"OK altstore: v{version} source, {checked} IPA(s) and public assets matched")


def check_landing(landing: Path, docs: Path, version_file: Path) -> str:
    index = landing / "index.html"
    if not index.is_file():
        fail(f"missing landing page: {index}")

    html = index.read_text(encoding="utf-8")
    parser = collect(index)

    if not parser.title.strip().startswith("Spotmark"):
        fail(f"landing title should start with Spotmark, got {parser.title!r}")
    for meta in ("viewport", "description", "theme-color"):
        if not parser.meta.get(meta):
            fail(f"landing page missing meta {meta!r}")
    if 'lang="en"' not in html:
        fail("landing page should declare lang=\"en\"")

    canonical = next(
        (value for tag, attr, value, attributes in parser.refs if tag == "link" and attributes.get("rel") == "canonical"),
        "",
    )
    canonical_url = urlsplit(canonical)
    if canonical_url.scheme != "https" or not canonical_url.netloc:
        fail(f"landing canonical URL should be an https URL, got {canonical!r}")
    origin = f"{canonical_url.scheme}://{canonical_url.netloc}"

    version = read_marketing_version(version_file)
    badge_match = re.search(r'<span class="landing-version">(.*?)</span>', html, re.DOTALL)
    if not badge_match:
        fail("landing page is missing the header version badge")
    badge_text = " ".join(re.sub(r"<[^>]+>", " ", badge_match.group(1)).split())
    if f"v{version}" not in badge_text:
        fail(f"landing version badge {badge_text!r} does not show v{version} from {version_file.name}")
    if "pre-release" not in badge_text.lower():
        fail("landing version badge does not mark the build as pre-release")
    if not re.search(r'class="[^"]*\bnotice-warn\b[^"]*\blanding-warning\b', html):
        fail("landing page is missing the pre-release warning card")
    landing_text = " ".join(re.sub(r"<[^>]+>", " ", html).split())
    if "Pre-release software" not in landing_text:
        fail("landing pre-release warning card has no heading")
    if f"Spotmark {version} is an early build." not in landing_text:
        fail(f"landing pre-release warning does not name Spotmark {version} as an early build")

    public_source = f"{origin}/altstore.json"
    docs_links = 0
    install_links = 0
    local_paths: set[str] = set()
    checked = 0
    for tag, attr, value, attributes in parser.refs:
        if value.startswith("#"):
            continue
        parsed = urlsplit(value)
        scheme = parsed.scheme.lower()
        if scheme in INSTALL_SCHEMES:
            if parsed.netloc != "source":
                fail(f"landing {tag} uses {scheme} link without the source host: {value}")
            targets = parse_qs(parsed.query).get("url")
            if not targets or targets[0] != public_source:
                fail(f"landing {scheme} link should add {public_source}, got {value}")
            install_links += 1
            checked += 1
            continue
        if scheme in EXTERNAL_SCHEMES:
            if tag == "link" and attributes.get("rel") == "canonical":
                checked += 1
                continue
            if tag in ASSET_TAGS:
                fail(f"landing {tag} should not load external asset: {value}")
            if "giraycoskun/Sportmark" in value or "github.com/giraycoskun/Sportmark" in value:
                fail(f"landing links to private repository: {value}")
            checked += 1
            continue
        if scheme == "data":
            if tag == "img":
                checked += 1
                continue
            fail(f"landing {tag} uses unexpected data URI")
        if value.startswith("/docs") or value.startswith("/docs/"):
            docs_links += 1
            target = resolve_docs_target(docs, value)
        else:
            local_paths.add(unquote(parsed.path))
            target = resolve_relative(index.parent, landing, value, "landing reference")
        if not target.is_file() or target.stat().st_size == 0:
            fail(f"landing {tag}[{attr}]={value!r} does not resolve to a non-empty file ({target})")
        checked += 1

    if docs_links == 0:
        fail("landing page does not link to /docs/")
    if install_links == 0:
        fail("landing page has no AltStore install link")
    for required in ("/altstore.json", f"/altstore/Spotmark-{version}.ipa"):
        if required not in local_paths:
            fail(f"landing page does not link to {required}")
    if not (docs / "index.html").is_file():
        fail(f"missing docs index: {docs / 'index.html'}")

    css_file = landing / "assets" / "styles.css"
    if not css_file.is_file():
        fail(f"missing landing stylesheet: {css_file}")
    css = css_file.read_text(encoding="utf-8")
    for match in re.finditer(r"url\((['\"]?)([^)'\"]+)\1\)", css):
        ref = match.group(2).strip()
        if ref.startswith(("data:", "http://", "https://", "#")):
            continue
        target = resolve_relative(css_file.parent, css_file.parent, ref, "landing css url")
        if not target.is_file():
            fail(f"landing CSS url({ref!r}) does not resolve ({target})")

    check_altstore(landing, version, origin)
    print(
        f"OK landing: {checked} references verified, {docs_links} links into /docs, "
        f"version v{version} matches {version_file.name}"
    )
    return version


def check_docs(docs: Path, docs_source: Path) -> int:
    index = docs / "index.html"
    if not index.is_file():
        fail(f"missing docs index: {index}")

    parser = collect(index)
    if "Spotmark" not in parser.title:
        fail(f"docs title does not mention Spotmark: {parser.title!r}")

    required = [
        docs / "assets" / "logo.svg",
        docs / "search" / "search_index.json",
    ]
    for path in required:
        if not path.is_file() or path.stat().st_size == 0:
            fail(f"missing docs asset: {path}")

    search_index = (docs / "search" / "search_index.json").read_text(encoding="utf-8")
    if "Spotmark" not in search_index:
        fail("docs search index has no Spotmark content")

    md_files = sorted(docs_source.glob("*.md"))
    if not md_files:
        fail(f"no Markdown pages found in {docs_source}")
    for md in md_files:
        if md.name == "index.md":
            expected = docs / "index.html"
        else:
            expected = docs / md.stem.lower() / "index.html"
            if not expected.is_file():
                expected = docs / md.stem / "index.html"
            if not expected.is_file():
                expected = docs / f"{md.stem.lower()}.html"
        if not expected.is_file():
            fail(f"docs page {md.name} has no built HTML (expected {expected})")

    html_files = sorted(docs.rglob("*.html"))
    checked = 0
    for page in html_files:
        page_parser = collect(page)
        for tag, attr, value, attributes in page_parser.refs:
            if value.startswith("#") or value == "":
                continue
            parsed = urlsplit(value)
            scheme = parsed.scheme.lower()
            if scheme in EXTERNAL_SCHEMES:
                if tag == "link" and attributes.get("rel") == "canonical":
                    checked += 1
                    continue
                if tag in ASSET_TAGS:
                    fail(f"docs {page.relative_to(docs)} loads external asset: {value}")
                checked += 1
                continue
            if scheme == "data":
                if tag == "img":
                    checked += 1
                    continue
                fail(f"docs {page.relative_to(docs)} {tag} uses unexpected data URI")
            if value.startswith("/docs/") or value == "/docs":
                target = resolve_docs_target(docs, value)
            else:
                target = resolve_relative(page.parent, docs, value.split("#")[0], f"docs reference in {page.name}")
            if not target.is_file() or target.stat().st_size == 0:
                fail(f"docs {page.relative_to(docs)} {tag}[{attr}]={value!r} is missing ({target})")
            checked += 1

    print(f"OK docs: {len(md_files)} source pages, {len(html_files)} HTML pages, {checked} references verified")
    return checked


def scan_private_markers(roots: list[Path]) -> None:
    checked = 0
    for root in roots:
        for path in sorted(root.rglob("*")):
            if not path.is_file() or path.suffix.lower() not in {".html", ".css", ".js", ".json", ".svg", ".txt", ".xml"}:
                continue
            text = path.read_text(encoding="utf-8", errors="ignore")
            for marker in PRIVATE_MARKERS:
                if marker in text:
                    fail(f"private marker {marker!r} found in {path}")
            checked += 1
    print(f"OK privacy: {checked} public text assets contain no private markers")


def main() -> None:
    default_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--landing", type=Path, default=default_root / "website")
    parser.add_argument("--docs", type=Path, default=default_root / "dist" / "site" / "docs")
    parser.add_argument(
        "--docs-source",
        type=Path,
        default=default_root / "docs",
        help="Markdown sources to compare with the built docs output",
    )
    parser.add_argument(
        "--version-file",
        type=Path,
        default=default_root / "ios" / "Version.xcconfig",
        help="iOS version config providing the MARKETING_VERSION shown on the landing page",
    )
    args = parser.parse_args()

    landing = args.landing.resolve()
    docs = args.docs.resolve()
    docs_source = args.docs_source.resolve()
    version_file = args.version_file.resolve()
    if not landing.is_dir():
        fail(f"landing directory not found: {landing}")
    if not docs.is_dir():
        fail(f"docs build directory not found: {docs}")

    check_landing(landing, docs, version_file)
    check_docs(docs, docs_source)
    scan_private_markers([landing, docs])
    print("Site checks passed")


if __name__ == "__main__":
    main()
