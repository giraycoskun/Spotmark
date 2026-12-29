#!/usr/bin/env bash
# Ad-hoc sign Spotmark.app and its Share Extension with the shared App Group so
# AltStore and SideStore can discover the capability in an otherwise unsigned
# sideload build. The sideloader replaces this ad-hoc signature with the user's
# own identity and renames the group for that team; the app and extension
# resolve the renamed group at runtime.
set -euo pipefail

APP="${1:?usage: prepare-sideload-app.sh <path/to/Spotmark.app> [AppGroupIdentifier]}"
APP_GROUP="${2:-group.dev.giraycoskun.spotmark}"
EXTENSION="$APP/PlugIns/SpotmarkShare.appex"

[[ -d "$APP" ]] || { echo "error: app bundle not found at $APP" >&2; exit 1; }
[[ -d "$EXTENSION" ]] || { echo "error: Share Extension not found at $EXTENSION" >&2; exit 1; }
if [[ -n "$(find "$APP" -name embedded.mobileprovision -print -quit)" ]]; then
  echo "error: archive already contains a provisioning profile; start from an unsigned archive" >&2
  exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/spotmark-sideload.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

ENTITLEMENTS="$WORK/app-group.plist"
cat > "$ENTITLEMENTS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.application-groups</key>
	<array>
		<string>$APP_GROUP</string>
	</array>
</dict>
</plist>
PLIST

verify_bundle() {
  local bundle="$1"
  local label="$2"
  local signed="$WORK/$label-entitlements.plist"
  local signature group

  codesign --verify --strict "$bundle"
  signature="$(codesign -dv "$bundle" 2>&1 | awk -F= '/^Signature=/{print $2; exit}')"
  if [[ "$signature" != "adhoc" ]]; then
    echo "error: $label is not ad-hoc signed (signature: ${signature:-missing})" >&2
    exit 1
  fi
  codesign -d --entitlements :- "$bundle" > "$signed" 2>/dev/null
  group="$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:0' "$signed" 2>/dev/null || true)"
  if [[ "$group" != "$APP_GROUP" ]]; then
    echo "error: $label is missing App Group $APP_GROUP (found: ${group:-none})" >&2
    exit 1
  fi
  echo "Verified $label: ad-hoc signature, App Group $APP_GROUP"
}

# Sign nested code first, then the containing app whose seal covers the extension.
for target in "$EXTENSION|share-extension" "$APP|app"; do
  bundle="${target%%|*}"
  label="${target##*|}"
  codesign --force --sign - --timestamp=none --generate-entitlement-der --entitlements "$ENTITLEMENTS" "$bundle"
  verify_bundle "$bundle" "$label"
done

codesign --verify --deep --strict "$APP"
if [[ -n "$(find "$APP" -name embedded.mobileprovision -print -quit)" ]]; then
  echo "error: ad-hoc signing left a provisioning profile in the app" >&2
  exit 1
fi
echo "Prepared sideload app at $APP"
