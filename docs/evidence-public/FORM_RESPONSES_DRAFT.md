# Draft Responses for Apple Entitlement Request Forms

> **Before submitting**: Confirm that all GitHub Pages URLs (`https://www.januschka.com/opensurf-ios/...`) return HTTP 200 over HTTPS, and save full-page PDFs/screenshots of every submitted form and confirmation into `evidence-private/` (gitignored!).

---

## Form 1 — Default Browser Entitlement Request (Gate 3)

- **Portal URL**: `https://developer.apple.com/contact/request/default-browser-entitlement/`
- **Apple ID / Developer Account**: `hjanuschka@gmail.com` (`RunUntil Technologies GmbH`, EU)
- **App Name**: `OpenSurf`
- **Bundle ID**: `io.github.hjanuschka.opensurf`
- **Live EU App Store URL**: `https://apps.apple.com/app/id6846553755`
- **TestFlight Public Link**: `https://testflight.apple.com/join/pfXcDF3c`

### Suggested Description / Justification
> OpenSurf (`io.github.hjanuschka.opensurf`) is a dedicated, privacy-first web browser for iOS and iPadOS distributed exclusively in the European Union.
>
> It meets all requirements in "Preparing your app to be the default browser":
> - Declares `http` and `https` URL schemes in `Info.plist`.
> - Uses `WKWebView` exclusively (zero `UIWebView` references) and contains no prohibited permissions or Universal Links.
> - Launches directly into a browser interface with a URL/search bar, bookmarks, multi-tab management, isolated Private Browsing, and navigation controls.
> - Navigates directly to incoming `http://` and `https://` URLs without redirection.
>
> We request the `com.apple.developer.web-browser` entitlement so EU users can select OpenSurf as their default web browser, and as a prerequisite to applying for the EU Web Browser Engine Entitlement.

---

## Form 2 — Web Browser Engine Entitlement Request (Gate 4)

- **Portal URL**: `https://developer.apple.com/contact/request/web-browser-engine/`
- **Apple ID / Developer Account**: `hjanuschka@gmail.com` (Established in the European Union per Article 1(2) of Regulation (EU) 2022/1925)
- **App Name**: `OpenSurf`
- **Bundle ID**: `io.github.hjanuschka.opensurf`
- **Distribution Region**: **Solely on iOS and iPadOS in the European Union (EU-27 member states only)**
- **Default Browser Entitlement Status**: Approved & active on `io.github.hjanuschka.opensurf` (include approval date/reference)
- **Target Alternative Browser Engine**: **Chromium / Blink + V8** (upstream Chromium milestone `161.0.8214.0+`, built from source with `use_blink = true` and Apple's `BrowserEngineKit`)

### Public Compliance URLs (Addendum `LYL232` §2.3)
- **Vulnerability Disclosure Policy URL**: `https://www.januschka.com/opensurf-ios/security.html`
- **Security Advisories & Resolved CVE-IDs URL**: `https://www.januschka.com/opensurf-ios/advisories.html`
- **Secure SDLC, Threat Model & Root CA/TLS Policy URL**: `https://www.januschka.com/opensurf-ios/threat-model.html`
- **Privacy Policy URL**: `https://www.januschka.com/opensurf-ios/privacy.html`
- **Security Contact Email**: `helmut@januschka.com` (also published at `https://www.januschka.com/opensurf-ios/.well-known/security.txt`)

### Suggested Technical, Functional, Security & Privacy Narrative
> **1. Engine & Functional Standards Compliance (§2.2):**
> OpenSurf will embed upstream **Chromium / Blink + V8** (currently milestone `161.x`), built with `use_blink = true` using Apple's `BrowserEngineKit` framework.
> - **Web Platform Tests (WPT)**: Chromium passes **>90%** of subtests on `wpt.fyi` (front-page highest-subtest baseline).
> - **Test262**: V8 passes **>95%** of Test262 on Apple Silicon in **both** standard JIT mode and `--jitless` mode (Ignition interpreter), meeting Apple's ≥80% requirement even when JIT compilation is unavailable (e.g., iOS Lockdown Mode).
>
> **2. Multi-Process Isolation & Security Architecture (§2.3 & §3.1):**
> OpenSurf adopts Chromium's upstream `BrowserEngineKit` multi-process isolation (`//content/app/ios/appex/`):
> - **Host App** (`com.apple.developer.web-browser-engine.host`): Memory-safe Swift UI & browser orchestration shell.
> - **WebContent Extension** (`com.apple.developer.web-browser-engine.webcontent` + `com.apple.developer.cs.allow-jit`): Sandboxed Blink + V8 renderer with `--jitless` Lockdown Mode fallback.
> - **Networking Extension** (`com.apple.developer.web-browser-engine.networking`): Isolated TLS 1.2/1.3 & HTTP/2/3 networking stack.
> - **Rendering Extension** (`com.apple.developer.web-browser-engine.rendering`): Sandboxed Skia/Metal GPU compositing.
>
> All cross-process calls use strongly typed, validated Mojo IPC. Memory safety is enforced via Swift in the host shell and Chromium's MiraclePtr (`raw_ptr`), PartitionAlloc, Rust components, `base::span`/`std::span`, and arm64e Pointer Authentication Codes (PAC). Root certificate verification uses iOS `SecTrust` and/or the publicly governed Chrome Root Program (CA/Browser Forum browser member). Only modern TLS 1.2 and TLS 1.3 are enabled.
>
> **3. Vulnerability Management & Supply Chain (§2.3 & Additional Requirements):**
> We maintain a published VDP (`https://www.januschka.com/opensurf-ios/security.html`) and public CVE resolution ledger (`https://www.januschka.com/opensurf-ios/advisories.html`), commit to mitigating actively exploited vulnerabilities within **≤30 calendar days** (prioritizing security over features), declare the exact Chromium engine version on every App Store submission, and commit to submitting updated builds within **≤15 calendar days** of new upstream Chromium stable releases.
>
> **4. Privacy Compliance (§3.2):**
> OpenSurf blocks third-party cookies by default, partitions website-observable storage per top-level site, performs zero cross-app state/cookie syncing, exposes no persistent device identifiers, labels user browsing network traffic for iOS App Privacy Reports, and enforces W3C/WHATWG user-activation and consent rules for Web APIs.
>
> We request the **Web Browser Engine Entitlement** (initially for Testing & Development per Addendum §2.8, followed by Distribution upon compliance verification).
