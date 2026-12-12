#!/usr/bin/env bash
# Initializes the local, gitignored private legal/evidence dossier structure.
# Kept strictly out of git to respect Apple Addendum LYL232 §6 (Confidentiality).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PRIV_DIR="${ROOT_DIR}/evidence-private"

mkdir -p \
  "${PRIV_DIR}/01-account" \
  "${PRIV_DIR}/02-appstore-v1" \
  "${PRIV_DIR}/03-default-browser-entitlement" \
  "${PRIV_DIR}/04-bke-testing-entitlement" \
  "${PRIV_DIR}/05-bke-distribution-entitlement" \
  "${PRIV_DIR}/06-hardware-parity-reports"

if [[ ! -f "${PRIV_DIR}/LOG.md" ]]; then
  cat > "${PRIV_DIR}/LOG.md" <<'EOF'
# Private Evidence & Correspondence Log (CONFIDENTIAL — DO NOT COMMIT)

> **CONFIDENTIALITY NOTICE**: Under Section 6 of Apple's *Web Browser Engine Entitlement Addendum for Apps in the EU* (`LYL232`, Dec 17, 2025), non-public information regarding the Alternative Web Browser Engine APIs or Entitlement Profile is treated as "Apple Confidential Information".
>
> Store verbatim Apple portal screenshots, submission confirmations, App Review messages, and entitlement correspondence ONLY inside this gitignored folder (`evidence-private/`). Review with legal counsel prior to any external disclosure (including regulatory disclosures to the European Commission under DMA Articles 6(7) / 8(1)).

## Chronological Event Log

| # | UTC Timestamp | Stage | Portal / Channel | Action Taken | Apple Response / Outcome | Wait (Days) | Evidence File(s) |
|---|---|---|---|---|---|---|---|
| 1 | YYYY-MM-DD HH:MM UTC | 01-account | developer.apple.com | Verified EU Individual Developer Program membership | Active | 0 | `01-account/...` |

## Detailed Entries

### Entry 1 — Template
- **UTC Timestamp**:
- **Stage**:
- **URL / Case ID**:
- **Exact Submitted Text / Screenshot**:
- **Exact Apple Response**:
- **Observed Blocker / Structural Friction (DMA Art. 6(7) / 8(1))**:
- **Saved Files**:
EOF
fi

echo "Initialized private evidence dossier at: ${PRIV_DIR}"
echo "Run ./scripts/hash_evidence.sh after adding screenshots, PDFs, or emails."
