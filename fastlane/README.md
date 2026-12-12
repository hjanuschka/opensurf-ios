fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios generate

```sh
[bundle exec] fastlane ios generate
```

Generate Xcode project via xcodegen

### ios test

```sh
[bundle exec] fastlane ios test
```

Run unit tests & Apple Default Browser compliance tests on Simulator

### ios screenshots

```sh
[bundle exec] fastlane ios screenshots
```

Capture App Store screenshots on iPhone 6.9" and iPad 13" simulators

### ios register_bundle_id

```sh
[bundle exec] fastlane ios register_bundle_id
```

Register explicit Bundle ID in Apple Developer Portal via App Store Connect API

### ios register_app

```sh
[bundle exec] fastlane ios register_app
```

Register Bundle ID and ensure App Store Connect app record exists

### ios set_eu_only_availability

```sh
[bundle exec] fastlane ios set_eu_only_availability
```

Programmatically lock App Store availability strictly to EU-27 via App Store Connect API v2

### ios unlock_signing_keychain

```sh
[bundle exec] fastlane ios unlock_signing_keychain
```

Unlock signing keychain for headless/SSH builds (uses KEYCHAIN_PASSWORD in gitignored fastlane/.env if set)

### ios build_ipa

```sh
[bundle exec] fastlane ios build_ipa
```

Build and audit a signed Release IPA (zero-2FA via ASC API Key)

### ios beta

```sh
[bundle exec] fastlane ios beta
```

Build signed Release IPA (zero-2FA via ASC API Key) and upload to TestFlight

### ios release

```sh
[bundle exec] fastlane ios release
```

Upload metadata, screenshots & Release build to App Store Connect (defaults to submit:false)

### ios audit_binary

```sh
[bundle exec] fastlane ios audit_binary
```

Audit built binary for zero UIWebView references and dump embedded entitlements

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
