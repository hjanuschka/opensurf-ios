#!/usr/bin/env bash
# Captures crisp App Store Connect screenshots for required iPhone 6.9" and iPad 13" displays
# directly into fastlane/screenshots/en-US/ using OpenSurfUITests.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHOT_DIR="${ROOT_DIR}/fastlane/screenshots/en-US"
mkdir -p "$SHOT_DIR"
rm -f "$SHOT_DIR"/*.png

capture_device() {
  local device_name="$1"
  local prefix="$2"
  echo ">>> Capturing App Store screenshots on: ${device_name} (${prefix})..."

  # Ensure fresh UserDefaults / starter bookmarks on Simulator before capture
  xcrun simctl boot "$device_name" 2>/dev/null || true
  xcrun simctl uninstall "$device_name" io.github.hjanuschka.opensurf 2>/dev/null || true

  set -o pipefail
  OPENSURF_SCREENSHOT_DIR="$SHOT_DIR" \
  OPENSURF_SCREENSHOT_PREFIX="$prefix" \
  TEST_RUNNER_OPENSURF_SCREENSHOT_DIR="$SHOT_DIR" \
  TEST_RUNNER_OPENSURF_SCREENSHOT_PREFIX="$prefix" \
  xcodebuild test \
    -project "${ROOT_DIR}/OpenSurf.xcodeproj" \
    -scheme OpenSurfUI \
    -destination "platform=iOS Simulator,name=${device_name},OS=27.2" \
    -only-testing:OpenSurfUITests/OpenSurfUITests/testCaptureAppStoreScreenshots \
    -derivedDataPath "${ROOT_DIR}/build/DerivedData" \
    CODE_SIGNING_ALLOWED=NO \
    2>&1 | grep -E 'Test Case|TEST SUCCEEDED|TEST FAILED|error:'
}

cd "$ROOT_DIR"
xcodegen generate >/dev/null

# Required App Store Connect display families:
# - 6.9" iPhone (iPhone 18 Pro Max)
# - 13" iPad (iPad Pro 13-inch M5)
capture_device "iPhone 18 Pro Max" "iPhone_6_9"
capture_device "iPad Pro 13-inch (M5)" "iPad_13"

echo ">>> Captured screenshots:"
for f in "$SHOT_DIR"/*.png; do
  if [[ -f "$f" ]]; then
    dims="$(sips -g pixelWidth -g pixelHeight "$f" 2>/dev/null | awk '/pixel/{printf "%s ", $2}')"
    echo "  $(basename "$f") — ${dims}"
  fi
done
