#!/usr/bin/env bash
# Generates a tamper-evident SHA-256 manifest of all files in evidence-private/.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PRIV_DIR="${ROOT_DIR}/evidence-private"
MANIFEST="${PRIV_DIR}/MANIFEST.sha256"

if [[ ! -d "$PRIV_DIR" ]]; then
  echo "evidence-private/ not found. Run ./scripts/init_private_evidence.sh first." >&2
  exit 1
fi

TMP_OUT="$(mktemp)"
{
  echo "# OpenSurf Private Evidence SHA-256 Manifest"
  echo "# Generated UTC: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  echo ""
  (
    cd "$PRIV_DIR"
    find . -type f ! -name 'MANIFEST.sha256' ! -name '.DS_Store' | sort | while IFS= read -r f; do
      shasum -a 256 "$f"
    done
  )
} > "$TMP_OUT"

mv "$TMP_OUT" "$MANIFEST"
echo "Wrote SHA-256 manifest to ${MANIFEST}"
