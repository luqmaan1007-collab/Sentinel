# Installation and build guide

## Install from GitHub Actions
1. Open the repository's **Actions** tab.
2. Select **Build Sentinel Apple Silicon DMG** and open a successful run.
3. Download the `Sentinel-macOS-arm64` artifact ZIP and extract `StorageSentinel.dmg`.
4. Open the DMG and drag **Storage Sentinel.app** into Applications.
5. Eject the DMG and launch the app.

The CI artifact is ad-hoc signed, not Developer ID signed or notarized. macOS may require Control-click → Open on first launch. Do not bypass Gatekeeper for builds from sources you do not trust.

## Build from source
On an Apple Silicon Mac with Xcode Command Line Tools installed:

```bash
bash macos/StorageSentinel/scripts/build-dmg.sh
```

The script compiles for `arm64-apple-macos13.0`, verifies the app architecture and ad-hoc signature, creates a compressed DMG, and runs `hdiutil verify`. The output is `dist/StorageSentinel.dmg`.

## Troubleshooting
- If `xcrun` is missing, install Xcode Command Line Tools with `xcode-select --install`.
- If a local build fails, check the Swift compiler output before opening an issue.
- The workflow uses GitHub-hosted `macos-15`; runner queue times depend on GitHub capacity.
