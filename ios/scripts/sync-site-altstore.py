#!/usr/bin/env python3
"""Mirror the private AltStore source into the public Spotmark website.

The Spotmark repository and its GitHub release assets are private, so AltStore
and SideStore cannot fetch ios/altstore.json or the GitHub IPA URL. This script
writes website/altstore.json from ios/altstore.json with every asset and
download URL rewritten to the public Spotmark site, where the release workflow
also copies each IPA.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import sys
from urllib.parse import urlsplit

APP_NAME = "Spotmark"
DEFAULT_ORIGIN = "https://spotmark.vps.giraycoskun.dev"
DEFAULT_ICON = "/assets/altstore-icon.png"
DEFAULT_SCREENSHOTS = (
    "/assets/screenshots/01-places.jpg",
    "/assets/screenshots/07-map.jpg",
    "/assets/screenshots/10-share-extension.jpg",
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=pathlib.Path, default=pathlib.Path("ios/altstore.json"))
    parser.add_argument("--output", type=pathlib.Path, default=pathlib.Path("website/altstore.json"))
    parser.add_argument("--origin", default=DEFAULT_ORIGIN, help="Public site origin")
    parser.add_argument("--ipa-dir", type=pathlib.Path, default=pathlib.Path("website/altstore"))
    parser.add_argument("--icon", default=DEFAULT_ICON, help="Public icon path on the site")
    parser.add_argument(
        "--screenshots",
        default=",".join(DEFAULT_SCREENSHOTS),
        help="Comma-separated public screenshot paths on the site",
    )
    return parser.parse_args()


def fail(message: str) -> int:
    print(f"error: {message}", file=sys.stderr)
    return 1


def public_path(value: str) -> str:
    stripped = value.strip()
    if not stripped:
        return ""
    return stripped if stripped.startswith("/") else f"/{stripped}"


def main() -> int:
    args = parse_args()
    origin = args.origin.rstrip("/")
    parsed = urlsplit(origin)
    if parsed.scheme != "https" or not parsed.netloc or parsed.path:
        return fail(f"--origin must be an https origin, got {args.origin!r}")
    icon = public_path(args.icon)
    if not icon:
        return fail("--icon must not be empty")
    screenshots = [public_path(shot) for shot in args.screenshots.split(",") if shot.strip()]
    if not screenshots:
        return fail("--screenshots must list at least one path")

    try:
        source = json.loads(args.source.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"could not read {args.source}: {error}")

    apps = source.get("apps")
    if not isinstance(apps, list) or not apps:
        return fail("source has no apps array")
    source["iconURL"] = f"{origin}{icon}"
    source["website"] = f"{origin}/"

    checked_ipas = 0
    for app in apps:
        if not isinstance(app, dict):
            continue
        app["iconURL"] = f"{origin}{icon}"
        app["screenshots"] = [f"{origin}{shot}" for shot in screenshots]
        for entry in app.get("versions", []):
            if not isinstance(entry, dict):
                continue
            version = str(entry.get("version", "")).lstrip("v")
            if not version:
                return fail("a version entry is missing its version number")
            ipa_name = f"{APP_NAME}-{version}.ipa"
            entry["downloadURL"] = f"{origin}/altstore/{ipa_name}"
            ipa_path = args.ipa_dir / ipa_name
            if not ipa_path.is_file():
                return fail(f"missing {ipa_path} for version {version}")
            expected = entry.get("size")
            actual = ipa_path.stat().st_size
            if not isinstance(expected, int) or expected != actual:
                return fail(f"{ipa_path} is {actual} bytes but the source says {expected}")
            checked_ipas += 1

    args.output.write_text(json.dumps(source, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"wrote {args.output}: {len(apps)} app(s), {checked_ipas} IPA checked, origin {origin}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
