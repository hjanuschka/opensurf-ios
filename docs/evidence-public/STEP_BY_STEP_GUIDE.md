# Step-by-Step Execution & Evidence Capture Guide

This runbook takes you from our tested local build all the way through App Store v1.0, Default Browser Entitlement (`v1.1`), and the EU Web Browser Engine Entitlement (`BrowserEngineKit` / Chromium Blink), while maintaining a tamper-evident, legally clean evidence trail.

> **Confidentiality Reminder (Addendum `LYL232` §6):** Save all portal screenshots, Apple emails, and review replies **only** inside `evidence-private/` (gitignored + pre-commit hook blocked). After saving files, always run `./scripts/hash_evidence.sh` and add a row to `evidence-private/LOG.md`.

---

## Gate 1 — Local Account & Fastlane One-Time Setup

1. Find your 10-character **Team ID** at `https://developer.apple.com/account` &rarr; *Membership details* (logged in as `hjanuschka@gmail.com`).
2. Create an **App Store Connect API Key** (recommended — avoids interactive 2FA loops):
   - Go to `https://appstoreconnect.apple.com/access/integrations/api`
   - Click **Generate API Key** (Name: `OpenSurf Fastlane`, Access: `App Manager` or `Admin`)
   - Download `AuthKey_XXXXXXXXXX.p8` into `evidence-private/01-account/` (gitignored!)
3. Configure local signing & Fastlane env (both gitignored):
   ```bash
   cp Config/Local.xcconfig.example Config/Local.xcconfig
   # Edit Config/Local.xcconfig -> set DEVELOPMENT_TEAM = <YOUR_TEAM_ID>

   cp fastlane/.env.example fastlane/.env
   # Edit fastlane/.env -> set APPLE_TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_FILEPATH
   ```
4. Verify local tests & project generation via Fastlane:
   ```bash
   fastlane ios test
   ```

---

## Gate 2 — Register App, Lock to EU-27 ONLY, Ship v1.0 (`WKWebView`)

1. Register the explicit App ID (`io.github.hjanuschka.opensurf`) and App Store Connect record:
   ```bash
   fastlane ios register_app
   ```
2. **CRITICAL — Restrict Availability to EU-27 ONLY (Addendum §2.2)**:
   - Open App Store Connect &rarr; **OpenSurf** &rarr; **Pricing and Availability** &rarr; **Availability** &rarr; **Edit**.
   - Deselect all countries, then select **ONLY the 27 EU Member States**:
     Austria, Belgium, Bulgaria, Croatia, Cyprus, Czechia, Denmark, Estonia, Finland, France, Germany, Greece, Hungary, Ireland, Italy, Latvia, Lithuania, Luxembourg, Malta, Netherlands, Poland, Portugal, Romania, Slovakia, Slovenia, Spain, Sweden.
   - Save a full-page screenshot to `evidence-private/02-appstore-v1/eu27-availability.png`.
3. Capture iOS Simulator screenshots (iPhone 6.7"/6.9" + iPad 13") and place in `fastlane/screenshots/en-US/` (or upload in App Store Connect).
4. Upload to TestFlight first and test on a real EU iPhone/iPad:
   ```bash
   fastlane ios beta
   ```
   - Enable a **TestFlight External Testing public link** (useful for the Default Browser Entitlement form!).
5. Upload metadata & release binary to App Store Connect:
   ```bash
   fastlane ios release
   ```
   - Inspect App Store Connect (verify Privacy Policy URL, Support URL, EU-27-only availability, "Data Not Collected" App Privacy label), screenshot into `evidence-private/02-appstore-v1/`, and submit **v1.0.0** for App Review.
   - Log every App Review reply or rejection verbatim into `evidence-private/LOG.md` and run `./scripts/hash_evidence.sh`.

---

## Gate 3 — Request Default Browser Entitlement (`com.apple.developer.web-browser`)

1. Once TestFlight beta (or App Store v1.0) is live, open:
   `https://developer.apple.com/contact/request/default-browser-entitlement/`
2. Paste the prepared response from `docs/evidence-public/FORM_RESPONSES_DRAFT.md` (Form 1).
3. Save PDF/screenshot of the filled form + confirmation page into `evidence-private/03-default-browser-entitlement/`.
4. **When approved**:
   - In Apple Developer Portal &rarr; Identifiers &rarr; `io.github.hjanuschka.opensurf` &rarr; Additional Capabilities, verify **Default Browser** is checked.
   - Update `App/Resources/OpenSurf.entitlements` with `com.apple.developer.web-browser = true` (copy from `App/Resources/OpenSurf-DefaultBrowser.entitlements`).
   - Bump `MARKETING_VERSION = 1.1.0` in `Config/Base.xcconfig`, regenerate via `xcodegen generate`, and ship `v1.1.0` via `fastlane ios release`.
   - Verify on a physical iOS device that **Settings &rarr; Apps &rarr; Default Apps &rarr; Browser App** lists **OpenSurf**!

---

## Gate 4 — Request Web Browser Engine Entitlement (Testing & Development Profile)

1. Run the benchmark collector to refresh `docs/evidence-public/benchmarks/latest_benchmark_summary.md` and verify Test262 (`--jitless` + JIT) on Apple Silicon via `~/chromium/src`:
   ```bash
   ./scripts/verify_benchmarks.sh
   ```
2. Verify all public GitHub Pages compliance URLs return HTTP 200:
   - `https://www.januschka.com/opensurf-ios/privacy.html`
   - `https://www.januschka.com/opensurf-ios/security.html`
   - `https://www.januschka.com/opensurf-ios/.well-known/security.txt`
   - `https://www.januschka.com/opensurf-ios/advisories.html`
   - `https://www.januschka.com/opensurf-ios/threat-model.html`
3. Open `https://developer.apple.com/contact/request/web-browser-engine/` and submit Form 2 using `docs/evidence-public/FORM_RESPONSES_DRAFT.md`.
4. Save full-page screenshots/PDFs of the form, addendum acceptance, confirmation email, and every subsequent Apple response into `evidence-private/04-bke-testing-entitlement/` and run `./scripts/hash_evidence.sh`.

---

## Gate 5 — Branch A (Granted) vs. Branch B (Rejected / Stalled)

- **Branch A (Testing Profile Granted)**:
  - Follow `docs/PHASE2_CHROMIUM_BLINK_BEK.md` to build Chromium/Blink (`use_blink = true`) from `~/chromium/src` using Franken-RBE, sign with the Testing Entitlement Profile, and test on physical EU iOS hardware.
  - Apply for the **Distribution Entitlement Profile** (Addendum §2.8 — separate second approval!), documenting everything in `evidence-private/05-bke-distribution-entitlement/`.
  - Export JSON reports from OpenSurf's **Engine Diagnostics** view on Phase 1 (`WKWebView`), Phase 2 (`Blink/BEK`), and Safari to compare real-device web platform & engine parity live.
- **Branch B (Rejected, Indefinitely Stalled, or Impractical Conditions)**:
  - Record exact wait times, verbatim Apple responses, and specific criteria cited (or missing/arbitrary reasons) in `evidence-private/LOG.md`.
  - Run `./scripts/hash_evidence.sh` to lock cryptographic integrity.
  - Review the private dossier with your legal counsel before sharing findings with Rick Byers, Open Web Advocacy, or the European Commission under **DMA Articles 6(7) and 8(1)**.
