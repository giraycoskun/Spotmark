#!/usr/bin/env bash
# Build and launch Spotmark on an iOS Simulator.
# Optional: SIMULATOR_NAME="iPhone 18 Pro" ./scripts/run-ios.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/ios"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "xcodegen is required. Install it with: brew install xcodegen" >&2
  exit 1
fi

SIMULATOR_NAME="${SIMULATOR_NAME:-iPhone 18 Pro}"

if ! xcrun simctl list devices booted | grep -q "Booted"; then
  echo "No booted simulator. Booting $SIMULATOR_NAME..."
  xcrun simctl boot "$SIMULATOR_NAME" >/dev/null 2>&1 || true
  open -a Simulator
  xcrun simctl bootstatus "$SIMULATOR_NAME" -b
fi

xcodegen generate >/dev/null
xcodebuild \
  -project Spotmark.xcodeproj \
  -scheme Spotmark \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData \
  build

APP="build/DerivedData/Build/Products/Debug-iphonesimulator/Spotmark.app"
xcrun simctl install booted "$APP"
xcrun simctl terminate booted dev.giraycoskun.spotmark >/dev/null 2>&1 || true
xcrun simctl launch booted dev.giraycoskun.spotmark "$@"
echo "Spotmark is running on the booted simulator."
