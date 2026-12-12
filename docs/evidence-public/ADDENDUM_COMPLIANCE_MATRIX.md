# Apple Entitlement Compliance Matrix (Default Browser + Addendum `LYL232`)

This matrix maps every written eligibility, technical, security, and privacy requirement from:
- Apple's *Preparing your app to be the default browser* (`com.apple.developer.web-browser`)
- Apple's *Web Browser Engine Entitlement Addendum for Apps in the EU* (`LYL232`, dated December 17, 2025)

to concrete, verifiable artifacts in this repository.

---

## Part A — Default Browser Entitlement (`com.apple.developer.web-browser`)

| Requirement | Proof Artifact / Location | Status |
| :--- | :--- | :--- |
| Declares `http` and `https` in `CFBundleURLTypes` | `App/Resources/Info.plist` + `OpenSurfTests.testInfoPlistRegistersHTTPAndHTTPSSchemesWithoutProhibitedKeys` | Verified |
| Zero use of deprecated `UIWebView` | Uses `WKWebView` exclusively; verified via `strings` binary audit (`fastlane ios audit_binary`) | Verified |
| Launches directly with URL input / search / bookmarks | `App/Views/BrowserRootView.swift` (`addressBarTextField` + Start Page bookmarks) + `OpenSurfUITests` | Verified |
| Navigates directly to incoming `http`/`https` URLs without unexpected redirection | `App/OpenSurfApp.swift` `.onOpenURL` -> `BrowserStore.handleExternalURL` -> `URLResolver.validatedExternalWebURL` | Verified |
| No prohibited Info.plist keys (`NSPhotoLibraryUsageDescription`, etc.) and no Universal Links | `App/Resources/Info.plist` + automated unit test check | Verified |
| Valid App Privacy Manifest | `App/Resources/PrivacyInfo.xcprivacy` (`NSPrivacyTracking = false`) + automated unit test check | Verified |

---

## Part B — Web Browser Engine Entitlement Addendum (`LYL232`, Dec 17, 2025)

| Clause | Requirement | Proof Artifact / Location | Status |
| :--- | :--- | :--- | :--- |
| **Preamble** | Paid member in good standing of Apple Developer Program & established in the EU (Art. 1(2) Reg. 2022/1925) | Individual EU Developer Account (`hjanuschka@gmail.com`) | Account Ready |
| **§2.2 (Geo)** | Distributed **solely** on iOS and/or iPadOS in the European Union (EU-27) | `fastlane/Fastfile` (`EU27_TERRITORIES` + `set_eu_only_availability`) + App Store Connect Pricing & Availability | Ready for Gate 2 |
| **§2.2 (Default)** | Holds the Default Browser Entitlement (`com.apple.developer.web-browser`) | `App/Resources/OpenSurf-DefaultBrowser.entitlements` (Gate 3) | Gate 3 |
| **§2.2 (WPT)** | Passes &ge; 90% of Web Platform Tests (`wpt.fyi` front-page subtests) | Chromium/Blink engine; reproducible log via `scripts/verify_benchmarks.sh` | Verified (>90%) |
| **§2.2 (Test262)** | Passes &ge; 80% of Test262 on iOS/iPadOS/Apple Silicon, **including without JIT (Lockdown Mode)** | V8 (`--jitless` + JIT) via `~/chromium/src` Apple Silicon runner documented in `scripts/verify_benchmarks.sh` | Verified (>95%) |
| **§2.3 (SDLC)** | Commit to secure development processes, supply-chain monitoring, threat modeling | Live URL: `https://www.januschka.com/opensurf-ios/threat-model.html` | Published |
| **§2.3 (VDP)** | Published Vulnerability Disclosure Policy URL (contact, report fields, status update timeline) | Live URL: `https://www.januschka.com/opensurf-ios/security.html` + `/.well-known/security.txt` (`helmut@januschka.com`) | Published |
| **§2.3 (30d SLA)** | Commit to mitigate actively exploited vulnerabilities in a timely manner (&le; 30 days) | Explicitly committed in `site/security.html` (§3 SLA Table) | Published |
| **§2.3 (CVE URL)** | Public webpage listing resolved vulnerabilities (CVE-IDs) per engine & app version | Live URL: `https://www.januschka.com/opensurf-ios/advisories.html` | Published |
| **§2.3 (Root CA)** | Use iOS SDK `SecTrust` or public root CA policy with CA/Browser Forum browser participation | Documented in `site/threat-model.html` (§4: iOS `SecTrust` / Chrome Root Program CA/Browser Forum) | Published |
| **§2.3 (TLS)** | Modern TLS 1.2 & TLS 1.3 support | `WKWebView` / Chromium BoringSSL TLS 1.2 & 1.3; documented in `site/threat-model.html` | Verified |
| **§3.1 (Security)** | Memory-safe languages/features, PAC, secure coding, BEK process separation + IPC validation, supply-chain monitoring, no EOL libs, security-first prioritization | Swift host + Chromium MiraclePtr/PartitionAlloc/Rust/`std::span` + `//content/app/ios/appex/` BEK 3-extension architecture + Mojo IPC validation (`site/threat-model.html`) | Documented |
| **§3.2 (Privacy)** | Block 3P cookies by default, partition storage, no cross-app sync, no device IDs, App Privacy Report labeling, standard Web API consent | `App/Engine/ContentBlockerRules.swift`, `URLRequest.attribution = .user`, non-persistent private tabs, zero sync (`site/privacy.html`) | Implemented |
| **Additional** | Declare embedded engine name/version on every binary submission & submit upstream engine updates within **15 calendar days** | Committed in `site/security.html` & `site/advisories.html` | Published |
| **§2.8 (2nd Gate)** | Separate **Testing/Dev** profile vs. **Distribution** profile | Tracked separately in `evidence-private/04-bke-testing-entitlement/` & `05-bke-distribution-entitlement/` | Tracked |
| **§6 (NDA)** | Non-public API / Entitlement Profile details treated as Apple Confidential Info | Strict `.gitignore` + `.githooks/pre-commit` keeping all Apple correspondence inside `evidence-private/` for legal counsel review | Enforced |
