# Phase 2 Technical Blueprint: Chromium / Blink on iOS via `BrowserEngineKit`

This blueprint is grounded directly in the verified local Chromium checkout at `~/chromium/src` (Chromium M161 `161.0.8214.0`, Xcode 27.2, Franken-RBE + Siso).

---

## 1. Preparing `~/chromium/src` for iOS Blink Builds

Currently `~/chromium/.gclient` sets `target_os = ["macos"]`. When entering Phase 2:

1. Check disk headroom (`df -h /` — prune unused `~/chromium/src/out/*` dirs or move the new iOS `out/` dir to an external APFS SSD if needed).
2. Add `"ios"` to `~/chromium/.gclient`:
   ```python
   target_os = ["macos", "ios"]
   ```
3. Sync iOS dependencies:
   ```bash
   cd ~/chromium/src
   gclient sync
   ```
4. **MANDATORY — Re-wire Franken-RBE after every `gclient sync` or branch switch**:
   `gclient runhooks` overwrites `buildtools/reclient_cfgs/chromium-browser-clang/rewrapper_mac.cfg`. Always re-run:
   ```bash
   ~/franken-rbe/mac-host/setup_mac_host_rbe.sh
   export SISO_CREDENTIAL_HELPER=gcloud
   ```

---

## 2. Verified GN Configuration (`use_blink = true`)

In `~/chromium/src/ios/chrome/app/chrome_app.gni` (lines 28–120), the full `//ios/chrome/app:chrome` target already supports `use_blink = true`, automatically generating the shared framework and all three `BrowserEngineKit` app extensions from `//content/app/ios/appex/`.

Create `~/chromium/src/out/ios_blink_arm64/args.gn`:

```gn
target_os = "ios"
target_cpu = "arm64"
target_environment = "device"   # Use "simulator" to smoke-test locally before BKE profile arrives

use_blink = true
use_system_xcode = true
use_siso = true
use_remoteexec = true

is_debug = false
is_component_build = false
is_official_build = false
symbol_level = 0
blink_symbol_level = 0
v8_symbol_level = 0

ios_app_bundle_id_prefix = "io.github.hjanuschka"
ios_chromium_bundle_id = "io.github.hjanuschka.opensurf"
```

> **Note on Franken-RBE for iOS**: Verify whether `build/rbe/mac_to_linux_clang.sh` handles `-target arm64-apple-ios*` cross-compilation cleanly; if any iOS-specific step trips on remote Linux clang, temporarily set `use_remoteexec = false` for that single target or update `mac_to_linux_clang.sh`.

Build targets:
```bash
cd ~/chromium/src
gn gen out/ios_blink_arm64

# Fastest smoke test (minimal Blink + BEK shell):
autoninja -C out/ios_blink_arm64 content_shell

# Full Chromium iOS browser with Blink + all 3 BEK extensions:
autoninja -C out/ios_blink_arm64 ios/chrome/app:chrome
```

---

## 3. Exact `BrowserEngineKit` Entitlements (Verified in `~/chromium/src/content/app/ios/appex/`)

When Apple grants the **Web Browser Engine Entitlement Profile**, you will provision 4 App IDs under prefix `io.github.hjanuschka.opensurf`:

| Bundle / Extension | Source Template in `~/chromium/src` | Required Entitlements |
| :--- | :--- | :--- |
| **Host App** (`io.github.hjanuschka.opensurf`) | `content/app/ios/appex/app.entitlements` | `com.apple.developer.web-browser`<br>`com.apple.developer.web-browser-engine.host`<br>`com.apple.developer.kernel.extended-virtual-addressing` |
| **WebContent** (`...content_process.appex`) | `content/app/ios/appex/content_process.appex.entitlements` | `com.apple.developer.web-browser-engine.webcontent`<br>`com.apple.developer.cs.allow-jit`<br>`com.apple.developer.kernel.extended-virtual-addressing` |
| **GPU / Rendering** (`...gpu_process.appex`) | `content/app/ios/appex/gpu_process.appex.entitlements` | `com.apple.developer.web-browser-engine.rendering`<br>`com.apple.developer.kernel.extended-virtual-addressing` |
| **Networking** (`...network_process.appex`) | `content/app/ios/appex/network_process.appex.entitlements` | `com.apple.developer.web-browser-engine.networking`<br>`com.apple.developer.kernel.extended-virtual-addressing` |

---

## 4. Pre-Distribution Verification Checklist (Addendum `LYL232` §2.2, §2.8, §3.1, §3.2)

Before applying for the **Distribution Entitlement Profile** (the separate second approval required by Addendum §2.8):

1. **Test262 with JIT and `--jitless` (Lockdown Mode)** on Apple Silicon:
   ```bash
   cd ~/chromium/src
   autoninja -C out/MacHostRemote_arm64 d8
   python3 v8/tools/run-tests.py --outdir=out/MacHostRemote_arm64 test262
   python3 v8/tools/run-tests.py --outdir=out/MacHostRemote_arm64 --extra-flags='--jitless' test262
   ```
   Save pass rates (>= 80% required; V8 achieves >95%) into `docs/evidence-public/benchmarks/`.
2. **Lockdown Mode Physical Device Test**: Enable iOS Lockdown Mode on a test EU iPhone and confirm OpenSurf (Blink/BEK) launches, renders modern sites, and passes JS execution without JIT (`BEWebContentProcess` without `allow-jit` / V8 `--jitless`).
3. **Privacy Defaults Verification (§3.2)**:
   - Confirm third-party cookies are blocked by default.
   - Confirm storage partitioning per top-level site.
   - Confirm zero cross-app state sync and clean iOS App Privacy Report labeling.
4. **Update Public CVE Advisories Page**: Record the exact Chromium version (`cat ~/chromium/src/chrome/VERSION`) and all resolved CVEs in `site/advisories.html` before submitting the binary.
5. **BrowserEngineKit vs. Safari Parity Hardware Audit**:
   Run real-device tests on Home Screen PWAs/badging, Apple Pay, Web Push, background uploads/downloads, content filters, DRM/EME, WebUSB/WebBluetooth, and sandbox behavior — exporting JSON snapshots to `evidence-private/06-hardware-parity-reports/`.
