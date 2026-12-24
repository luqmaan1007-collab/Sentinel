# Sentinel

**Storage Sentinel** is a native, read-only macOS diagnostic app for Apple Silicon Macs. It helps investigate confusing storage totals, APFS snapshots, Trash contents, and cloud-sync/File Provider paths that may explain why deleted files appear again.

## Features
- Automatic inspection on launch and a **Scan now** button.
- Startup volume capacity and macOS alternate available-capacity measures.
- APFS volume/container inspection using read-only `diskutil`.
- User Trash count and approximate size.
- Common iCloud Drive and File Provider path checks.
- Approximate common-folder sizes, findings, safe next steps, and text report export.
- Guided buttons open the relevant macOS tool or folder for user-supervised investigation.

## Safety
Scanning is read-only. Sentinel never deletes files, empties Trash, removes APFS snapshots, changes permissions, or runs privileged repair commands. A button labelled **Repair / Fix** only opens the appropriate macOS interface or location; you remain in control. Back up important data before running Disk Utility First Aid.

Some totals are estimates. APFS snapshots, shared blocks, cloud placeholders, permissions, hidden files, and system-managed data mean folder-size sums will not necessarily equal the volume's used-space figure. Only the current user's `~/.Trash` is inspected; external-volume Trash folders are outside the current scan scope.

## Requirements
- Apple Silicon Mac (arm64)
- macOS 13 Ventura or later
- Xcode Command Line Tools for local builds

## Build a DMG
Run from the repository root on a Mac:

```bash
bash macos/StorageSentinel/scripts/build-dmg.sh
```

The output is `dist/StorageSentinel.dmg`.

## GitHub Actions
The workflow at `.github/workflows/build-macos.yml` runs on `macos-15`, builds the arm64 app, verifies the DMG, and uploads it as the `Sentinel-macOS-arm64` artifact. You can also start it manually from the Actions tab.

## Signing and distribution
The CI build is ad-hoc signed for testing. It is not Developer ID signed or notarized. macOS may require Control-click → Open on first launch. For public distribution, configure Developer ID signing and notarization.

## Project layout
- `macos/StorageSentinel/Sources/StorageSentinel/main.swift` — SwiftUI app and diagnostic logic
- `macos/StorageSentinel/Package.swift` — Swift package manifest
- `macos/StorageSentinel/scripts/build-dmg.sh` — arm64 app and DMG build
- `.github/workflows/build-macos.yml` — CI build and artifact upload
