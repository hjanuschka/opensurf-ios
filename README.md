# OpenSurf for iOS & iPadOS (EU BrowserEngineKit Campaign)

**OpenSurf** is an open-source, privacy-first web browser for iOS and iPadOS built exclusively for the European Union, designed to go step-by-step through Apple's **Default Browser Entitlement (`com.apple.developer.web-browser`)** and **Web Browser Engine Entitlement (`BrowserEngineKit` / Chromium Blink)** processes under the EU Digital Markets Act (DMA).

## Goals

1. **Phase 1 (Current — App Store v1.0 / v1.1)**: Ship a clean, native, App-Review-compliant universal iOS/iPadOS browser powered by `WKWebView`, distributed exclusively in the **EU-27**, obtain the **Default Browser Entitlement**, and include an on-device **Engine & Web Platform Diagnostics ("Engine Lab")** covering modern web standards and browser engine capability parity.
2. **Phase 2 (Chromium / Blink via `BrowserEngineKit`)**: Request Apple's **Web Browser Engine Entitlement** (`LYL232`, Dec 17, 2025) with 100% of Apple's published functional, security, and privacy prerequisites satisfied up front — then either ship Chromium/Blink (`use_blink = true`) with `BrowserEngineKit` extensions or document every barrier in a rigorous, legally-vetted evidence dossier.

## Repository Layout

- `App/` — Universal SwiftUI + UIKit iOS/iPadOS 17.4+ browser (`OpenSurf`), engine abstraction (`BrowserEngineProtocol`), `WKWebView` engine, and `EngineDiagnosticsView`.
- `Tests/` — XCTest unit, routing, privacy, and Apple Default Browser compliance verification suite.
- `project.yml` — Reproducible `xcodegen` project definition.
- `fastlane/` — Automated App Store Connect, EU-27 territory, TestFlight, and Release management.
- `site/` — Public compliance website deployed via GitHub Pages ([https://www.januschka.com/opensurf-ios/](https://www.januschka.com/opensurf-ios/)): Privacy Policy, Vulnerability Disclosure Policy, `/.well-known/security.txt`, CVE Advisories, Threat Model, Support, and Public Timeline.
- `docs/evidence-public/` — Clause-by-clause Addendum compliance matrix, entitlement form response drafts, and step-by-step execution guide.
- `docs/PHASE2_CHROMIUM_BLINK_BEK.md` — Concrete Chromium M161 + RBE + `BrowserEngineKit` integration blueprint.
- `evidence-private/` *(gitignored & pre-commit guarded)* — Local confidential legal dossier for verbatim Apple correspondence and SHA-256 manifests.

## Quick Start

```bash
# 1. Generate the Xcode project
xcodegen generate

# 2. Run automated unit & compliance tests on iOS Simulator
xcodebuild test \
  -project OpenSurf.xcodeproj \
  -scheme OpenSurf \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'

# 3. Initialize the local (gitignored) private evidence folder
./scripts/init_private_evidence.sh
```

## Contact

- Security & Vulnerability Reports: `helmut@januschka.com` (see [Security Policy](https://www.januschka.com/opensurf-ios/security.html))
- Support: `helmut@januschka.com`
