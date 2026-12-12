#!/usr/bin/env bash
# One-command Phase 1 EU App Store launcher for OpenSurf:
#   1. Unlocks macOS login keychain for codesign
#   2. Registers OpenSurf in App Store Connect (fastlane produce)
#   3. Programmatically locks territory availability to EU-27 ONLY (ASC API v2)
#   4. Builds, signs, audits (zero UIWebView), and uploads to TestFlight
#   5. Uploads metadata, iPhone 6.9" & iPad 13" screenshots, and build to App Store Connect
#   6. Hashes all captured private evidence (SHA-256)
#
# Usage:
#   ./scripts/ship_phase1.sh            # uploads everything, stops before clicking Submit for Review
#   ./scripts/ship_phase1.sh --submit   # uploads everything AND submits v1.0.0 for App Review
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

SUBMIT_ARG=""
if [[ "${1:-}" == "--submit" ]]; then
  SUBMIT_ARG="submit:true"
fi

if [[ ! -f "fastlane/.env" || ! -f "Config/Local.xcconfig" ]]; then
  echo "ERROR: Missing fastlane/.env or Config/Local.xcconfig." >&2
  echo "Copy from .example templates and fill in your Team ID & ASC API Key details." >&2
  exit 1
fi

LOG_DIR="${ROOT_DIR}/evidence-private/02-appstore-v1"
mkdir -p "$LOG_DIR"
STAMP="$(date -u '+%Y%m%dT%H%M%SZ')"
LOG_FILE="${LOG_DIR}/phase1_run_${STAMP}.log"

step() {
  echo ""
  echo "=================================================================="
  echo ">>> $1"
  echo "=================================================================="
}

step "1/6 Unlocking macOS login keychain for codesign"
security unlock-keychain "${HOME}/Library/Keychains/login.keychain-db"

# Keep register_app directly on the interactive TTY so Apple ID / 2FA prompts work cleanly
step "2/6 Registering OpenSurf in App Store Connect (fastlane produce)"
fastlane ios register_app

{
  step "3/6 Locking App Store availability strictly to EU-27 ONLY (ASC API v2)"
  fastlane ios set_eu_only_availability

  step "4/6 Building, signing, auditing (zero UIWebView) & uploading to TestFlight"
  fastlane ios beta

  step "5/6 Uploading metadata, iPhone 6.9\" & iPad 13\" screenshots & build to App Store Connect"
  if [[ -n "$SUBMIT_ARG" ]]; then
    fastlane ios release "$SUBMIT_ARG"
  else
    fastlane ios release
  fi

  step "6/6 Updating SHA-256 evidence manifest"
  ./scripts/hash_evidence.sh
} 2>&1 | tee "$LOG_FILE"

echo ""
echo "DONE! Full transcript saved to: ${LOG_FILE}"
echo "Next: check App Store Connect (Pricing & Availability -> EU-27 ONLY, App Privacy -> Data Not Collected), then submit v1.0.0!"
