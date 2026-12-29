#!/usr/bin/env bash
# Build and launch Spotmark on a connected Android emulator or device.
# Requires ANDROID_HOME/ANDROID_SDK_ROOT (or android/local.properties with sdk.dir)
# and a JDK 17-20 (Gradle 8.9 does not support JDK 27).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/android"

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$SDK" ] && [ -f local.properties ]; then
  SDK="$(sed -n 's/^sdk.dir=//p' local.properties | head -1)"
fi
if [ -z "$SDK" ] || [ ! -d "$SDK" ]; then
  echo "Android SDK not found. Set ANDROID_HOME or create android/local.properties with sdk.dir=/path/to/android-sdk." >&2
  exit 1
fi
export ANDROID_HOME="$SDK"
export ANDROID_SDK_ROOT="$SDK"
export PATH="$SDK/platform-tools:$PATH"

if [ -z "${JAVA_HOME:-}" ]; then
  for candidate in "$HOME"/Library/Java/JavaVirtualMachines/corretto-20*/Contents/Home \
                   "$HOME"/Library/Java/JavaVirtualMachines/temurin-17*/Contents/Home \
                   "$HOME"/Library/Java/JavaVirtualMachines/temurin-20*/Contents/Home; do
    if [ -x "$candidate/bin/java" ]; then
      export JAVA_HOME="$candidate"
      break
    fi
  done
fi
if [ -z "${JAVA_HOME:-}" ]; then
  echo "Set JAVA_HOME to JDK 17, 18, 19, or 20 before running this script (the default JDK 27 is too new for Gradle 8.9)." >&2
  exit 1
fi

if ! adb get-state >/dev/null 2>&1; then
  echo "No Android device or emulator is connected. Start one (for example: emulator -avd spotmark_api35) and retry." >&2
  exit 1
fi

./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am force-stop dev.giraycoskun.spotmark
adb shell am start -f 0x10008000 -n dev.giraycoskun.spotmark/.MainActivity "$@"
echo "Spotmark is running on the connected Android device."
