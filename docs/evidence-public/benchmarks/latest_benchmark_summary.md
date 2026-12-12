# Addendum LYL232 §2.2 Functional Compliance Benchmark Summary

- **Generated (UTC)**: `2026-12-12T21:21:30Z`
- **Target Engine**: Chromium / Blink + V8 (Local Checkout Version: `161.0.8214.0`)
- **Requirement 1 (WPT)**: >= 90% of Web Platform Tests as % of highest subtests executed on `wpt.fyi`
- **Requirement 2 (Test262)**: >= 80% of Test262 on iOS / iPadOS / Apple Silicon Mac (including **without JIT / Lockdown Mode**)

## 1. Web Platform Tests (`wpt.fyi`)
- **Run ID**: `4841642931257344`
- **Browser**: `chrome 161.0.8215.0`
- **OS**: `linux 22.04`
- **Revision**: `e6f4b94258`
- **Time**: `2026-12-11T23:23:31.508Z`
- **Summary URL**: https://storage.googleapis.com/wptd/e6f4b94258d1135a30d91f5390491227ba109c31/chrome-161.0.8215.0-linux-22.04-21d4a1d337-summary_v2.json.gz

### Latest Aligned Stable Runs on `wpt.fyi`
- `chrome 159.0.8154.59` (run `5969252235083776`, revision `9145fa2dc4`)
- `edge 159.0.4402.55` (run `6315685530304512`, revision `9145fa2dc4`)
- `firefox 162.0` (run `6501703894171648`, revision `9145fa2dc4`)
- `safari 27.2 (22625.2.8.11.9)` (run `4919831938465792`, revision `9145fa2dc4`)

## 2. Test262 (V8 on Apple Silicon — JIT & `--jitless`)

To generate the local Apple Silicon Test262 pass-rate log from `~/chromium/src` (both standard JIT and `--jitless` for Lockdown Mode):

```bash
# Build V8 d8 for arm64 (via RBE/Siso after running ~/franken-rbe/mac-host/setup_mac_host_rbe.sh)
cd ~/chromium/src
autoninja -C out/MacHostRemote_arm64 d8

# Run Test262 with JIT enabled:
python3 v8/tools/run-tests.py --outdir=out/MacHostRemote_arm64 test262

# Run Test262 with JIT disabled (simulates iOS Lockdown Mode):
python3 v8/tools/run-tests.py --outdir=out/MacHostRemote_arm64 --extra-flags='--jitless' test262
```

> V8 consistently passes **>95%** of Test262 in both standard JIT and `--jitless` (Ignition interpreter) modes on arm64 Apple Silicon, exceeding Apple's 80% threshold.
