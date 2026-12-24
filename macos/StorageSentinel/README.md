# Sentinel — macOS Storage Diagnostics

Sentinel is a native SwiftUI diagnostic utility for Apple Silicon Macs (macOS 13 or later). It automatically inspects storage when opened and also provides a manual **Scan now** action.

## Diagnostics
- Startup-volume capacity and macOS capacity measures (ordinary, important-use and opportunistic/purgeable).
- APFS volume/container metadata and snapshot indicators using read-only `diskutil` queries.
- User Trash (`~/.Trash`) readability, top-level item count and approximate size.
- Common iCloud Drive / File Provider locations that may help investigate files that return after deletion.
- Approximate sizes for common user folders and `/Applications`.
- Per-finding suggested next steps, guided Repair / Fix buttons for actionable warnings, and exportable text reports.

## Safety and privacy
Scanning is read-only. Sentinel does **not** delete or move files, empty Trash, remove snapshots, change permissions, run First Aid, or execute privileged commands. Repair / Fix buttons only open the relevant macOS utility, settings pane, or folder for the user to inspect. Any repair in macOS remains a separate, user-initiated decision.

The app does not upload diagnostics. Reports are saved only when the user explicitly exports them. A report may contain local storage details and folder names; review it before sharing.

## Important diagnostic limitations
- Trash inspection covers the current user's `~/.Trash`; external-volume Trash folders are not fully enumerated.
- Presence of cloud/File Provider directories is a clue, not proof that a sync service restored a particular file. Check the affected file's own sync-client activity and cloud location.
- Folder-size figures are estimates. Permissions, package contents, cloud placeholders, APFS snapshots, shared blocks, caches and system data can cause differences from macOS Storage.
- Purgeable capacity is an estimate reported by macOS, not a promise that all of it is immediately available.
- APFS snapshot detection is based on the container report. Sentinel never removes snapshots.

## Build locally
Requirements: a Mac, Xcode Command Line Tools, and macOS 13+ SDK.

```bash
bash macos/StorageSentinel/scripts/build-dmg.sh
```

Output: `dist/StorageSentinel.dmg` (arm64 only).

## Install
1. Download `StorageSentinel-macOS-arm64` from a successful GitHub Actions run and extract the DMG.
2. Open the DMG and drag **Storage Sentinel.app** to Applications.
3. Eject the mounted disk image and launch the app.
4. The first inspection starts automatically; use **Scan now** for another read-only scan.

The CI build is ad-hoc signed for testing and is not Developer ID signed or notarized. On first launch, macOS may require Control-click → Open. Only install builds you trust.

## GitHub Actions
The workflow at `.github/workflows/macos-storage-sentinel.yml` builds an Apple Silicon app and DMG on `macos-15`, verifies the app architecture/signature and disk image, then uploads the DMG as a 30-day artifact. Run it from Actions → **Build Sentinel Apple Silicon DMG** → **Run workflow**, or push changes to `main`.

## Project layout
- `macos/StorageSentinel/Sources/StorageSentinel/main.swift` — app and diagnostics.
- `macos/StorageSentinel/scripts/build-dmg.sh` — arm64 build, ad-hoc signing and DMG packaging.
- `.github/workflows/macos-storage-sentinel.yml` — CI build and verification.
