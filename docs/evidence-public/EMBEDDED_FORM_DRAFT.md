# Embedded Browser Engine Entitlement Request Draft (Track B)

- **Portal URL**: `https://developer.apple.com/contact/request/embdedded-browser-engine/`
- **Developer Account / Organization**: `RunUntil Technologies GmbH` (Team ID: `396SB4DQP3`, established in the European Union per Article 1(2) of Regulation (EU) 2022/1925)
- **App Name**: `OpenSurf Embed`
- **Bundle ID**: `io.github.hjanuschka.opensurf.embed` (registered ID `DUV6G6ADCJ` — does **NOT** hold the Default Browser Entitlement)
- **Extension Bundle IDs**:
  - `io.github.hjanuschka.opensurf.embed.content_process` (`Y7J9S6U46W`)
  - `io.github.hjanuschka.opensurf.embed.gpu_process` (`4VDZ6794H8`)
  - `io.github.hjanuschka.opensurf.embed.network_process` (`WMDDTFP7XQ`)
- **Distribution Region**: **Solely on iOS and iPadOS in the European Union (EU-27 member states only)**
- **Public Compliance URLs**:
  - Vulnerability Disclosure Policy: `https://www.januschka.com/opensurf-ios/security.html` (`/.well-known/security.txt`)
  - Security Advisories & Resolved CVEs: `https://www.januschka.com/opensurf-ios/advisories.html`
  - Secure SDLC, Threat Model & Root CA/TLS Policy: `https://www.januschka.com/opensurf-ios/threat-model.html`
  - Privacy Policy: `https://www.januschka.com/opensurf-ios/privacy.html`
  - Security Contact: `helmut@januschka.com`

---

## Copy-Paste Description for Embedded Browser Engine Form

OpenSurf Embed (Bundle ID: io.github.hjanuschka.opensurf.embed) is an iOS and iPadOS application distributed solely in the European Union (EU-27) that provides an in-app web browsing experience powered by an embedded Chromium / Blink + V8 browser engine via Apple's BrowserEngineKit framework. It does NOT hold the Default Browser Entitlement.

1. In-App Browsing UX Compliance:
While presenting dynamic web content, OpenSurf Embed's primary focus is web browsing and strictly adheres to all Embedded Browser Engine UI requirements:
- The embedded browser viewport occupies the majority of the screen, with minimal navigation controls (back, forward, reload, close).
- The active origin/domain and URL being rendered are displayed prominently in a host-controlled bar.
- A dedicated "Open in Default Browser" button allows the user to hand off the current URL directly to the system's default browser at any time.

2. Alternative Browser Engine & Functional Standards:
We are embedding upstream Chromium / Blink + V8 (milestone 161.x, compiled with use_blink=true and BrowserEngineKit).
- Web Platform Tests (WPT): Chromium passes >90% of subtests on the wpt.fyi front page.
- Test262: V8 passes >95% of Test262 on Apple Silicon in both standard JIT mode and --jitless mode (Lockdown Mode / JIT-unavailable fallback), exceeding the 80% threshold.

3. Architecture, Security & Supply-Chain Compliance:
- Process separation via BrowserEngineKit extensions (BEWebContentProcess, BENetworkingProcess, BERenderingProcess) with strongly typed Mojo IPC validation.
- Memory safety via Swift host UI + Chromium MiraclePtr (raw_ptr), PartitionAlloc, Rust components, std::span/base::span, and arm64e Pointer Authentication Codes (PAC).
- Modern TLS 1.2 & TLS 1.3 only; certificate validation via iOS SDK SecTrust and/or the publicly governed Chrome Root Program (CA/Browser Forum browser / Certificate Consumer participant).
- Published Vulnerability Disclosure Policy (https://www.januschka.com/opensurf-ios/security.html) with 48h acknowledgement, <=30-day mitigation SLA for actively exploited vulnerabilities, public CVE resolution ledger (https://www.januschka.com/opensurf-ios/advisories.html), exact engine version reporting on every submission, and <=15-calendar-day upstream Chromium security update cadence.

4. Privacy Compliance:
- Cross-site (third-party) cookies blocked by default unless explicitly enabled by user consent.
- Website-observable storage partitioned per top-level site.
- Zero device identifiers shared with websites without informed consent and user activation.
- User browsing network traffic labeled for iOS App Privacy Report attribution.
- Standard W3C/WHATWG informed user activation and consent enforced for Web APIs.

We request the Embedded Browser Engine Entitlement (initially for testing and development) to integrate and validate our WKWebView-compatible Chromium embedding layer on EU iOS/iPadOS devices.
