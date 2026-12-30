#!/usr/bin/env bash
# Smoke-test routes, docs assets and headers on a running Spotmark site.
# Usage: ./scripts/smoke-site.sh [BASE_URL]
set -euo pipefail

BASE_URL="${1:-http://127.0.0.1:8080}"
BASE_URL="${BASE_URL%/}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

pass() {
  printf 'ok   %s\n' "$*"
}

expect_status() {
  local path="$1" expected="$2" output="$3"
  local status
  status="$(curl -sS --max-time 15 -o "$output" -w '%{http_code}' "$BASE_URL$path")"
  if [[ "$status" != "$expected" ]]; then
    fail "GET $path returned $status, expected $expected"
  fi
}

# Landing page
expect_status / 200 "$TMP_DIR/home.html"
grep -q '<title>Spotmark |' "$TMP_DIR/home.html" || fail "landing title missing"
grep -q 'href="/docs/"' "$TMP_DIR/home.html" || fail "landing docs link missing"
grep -q '<meta name="viewport"' "$TMP_DIR/home.html" || fail "landing viewport meta missing"
version="$(awk -F= '/^MARKETING_VERSION[[:space:]]*=/ {gsub(/[[:space:]]/, "", $2); print $2}' "$(dirname "$0")/../ios/Version.xcconfig")"
[[ -n "$version" ]] || fail "could not read MARKETING_VERSION from ios/Version.xcconfig"
grep -q "v${version}" "$TMP_DIR/home.html" || fail "landing version badge missing v${version}"
grep -q '<em>pre-release</em>' "$TMP_DIR/home.html" || fail "landing pre-release marker missing"
grep -q 'altstore-classic://source?url=' "$TMP_DIR/home.html" || fail "landing AltStore install link missing"
grep -q "Spotmark-${version}.ipa" "$TMP_DIR/home.html" || fail "landing IPA link missing"
pass "GET / returns Spotmark landing HTML"

for asset in /assets/styles.css /assets/logo.svg /assets/app-icon.png /assets/altstore-icon.png /assets/screenshots/01-places.jpg; do
  expect_status "$asset" 200 "$TMP_DIR/asset"
  pass "GET $asset returns 200"
done

expect_status /altstore.json 200 "$TMP_DIR/altstore.json"
grep -q "\"version\": \"${version}\"" "$TMP_DIR/altstore.json" || fail "AltStore source does not list version ${version}"
grep -q "altstore/Spotmark-${version}.ipa" "$TMP_DIR/altstore.json" || fail "AltStore source does not point at the versioned IPA"
expect_status "/altstore/Spotmark-${version}.ipa" 200 "$TMP_DIR/Spotmark.ipa"
cmp -s "$TMP_DIR/Spotmark.ipa" "$(dirname "$0")/../website/altstore/Spotmark-${version}.ipa" || fail "served IPA differs from the repository file"
pass "AltStore source and IPA are served"

# Docs redirect and page
headers="$TMP_DIR/docs-headers.txt"
status="$(curl -sS --max-time 15 -o /dev/null -D "$headers" -w '%{http_code}' "$BASE_URL/docs")"
if [[ "$status" != "301" && "$status" != "302" ]]; then
  fail "GET /docs returned $status, expected redirect"
fi
grep -qiE '^location:[[:space:]]*/docs/' "$headers" || fail "GET /docs did not redirect to /docs/"
pass "GET /docs redirects to /docs/"

expect_status /docs/ 200 "$TMP_DIR/docs.html"
grep -q 'Spotmark' "$TMP_DIR/docs.html" || fail "docs index does not mention Spotmark"

css_path="$(grep -o 'href="assets/stylesheets/[^"]*\.css"' "$TMP_DIR/docs.html" | head -n 1 | sed 's/^href="//; s/"$//')"
[[ -n "$css_path" ]] || fail "docs index has no stylesheet link"
expect_status "/docs/$css_path" 200 "$TMP_DIR/docs.css"
pass "GET /docs/ and its stylesheet return 200"

expect_status /docs/assets/logo.svg 200 "$TMP_DIR/docs-logo.svg"
expect_status /docs/search/search_index.json 200 "$TMP_DIR/search.json"
grep -q 'Spotmark' "$TMP_DIR/search.json" || fail "docs search index has no Spotmark content"
pass "GET /docs assets and search index return 200"

expect_status /docs/getting-started/ 200 "$TMP_DIR/getting-started.html"
grep -q 'Getting started' "$TMP_DIR/getting-started.html" || fail "getting started page missing heading"
grep -q 'Install on iPhone with AltStore or SideStore' "$TMP_DIR/getting-started.html" || fail "getting started page missing AltStore install guide"
pass "GET /docs/getting-started/ returns 200"

# Missing routes and headers
expect_status /missing-route 404 "$TMP_DIR/404-landing.html"
expect_status /docs/missing-page/ 404 "$TMP_DIR/404-docs.html"
pass "Missing landing and docs routes return 404"

home_headers="$TMP_DIR/home-headers.txt"
curl -sS --max-time 15 -o /dev/null -D "$home_headers" "$BASE_URL/"
grep -qi '^x-content-type-options: nosniff' "$home_headers" || fail "X-Content-Type-Options header missing"
grep -qi '^x-frame-options: DENY' "$home_headers" || fail "X-Frame-Options header missing"
grep -qi '^content-security-policy:' "$home_headers" || fail "Content-Security-Policy header missing"
pass "Security headers present"

expect_status /healthz 200 "$TMP_DIR/healthz"
grep -q 'ok' "$TMP_DIR/healthz" || fail "/healthz did not return ok"
pass "GET /healthz returns ok"

printf 'Smoke checks passed for %s\n' "$BASE_URL"
