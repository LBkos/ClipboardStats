# Pasteboard

A native macOS menu bar utility that combines a clipboard manager with a live
system monitor. Built with SwiftUI and AppKit in the Liquid Glass design
language. [Sparkle](https://sparkle-project.org/) handles signed updates.

![Clipboard history](docs/clipboard.png)
![System monitor](docs/system.png)
![Storage cleanup](docs/cleanup.png)

## What it does

**Clipboard history**

- Captures text, images and copied files from any app.
- Search full text, file paths and source app names. Results are filtered
  off the main thread. The UI limits row previews to 512 characters.
- Click an item to put it back on the clipboard; the panel closes and focus
  returns to the previous app so you can paste right away.
- Pin items so they stay on top and survive "Clear".
- Stores up to 80 recent items including up to 16 recent images. Pinned
  items are additional. Pinning every item leaves room for new captures.
- Full text is saved and copied. Old entries truncated by earlier versions
  cannot regain their missing text. Images must fit in a PNG under 30 MB.
- Image conversion, thumbnail generation and history writes run on a serial
  background queue. Missing files and damaged images are checked before
  replacing the current clipboard.
- Skips password-manager content marked with
  `org.nspasteboard.ConcealedType`, and transient pasteboard content.

**Keyboard and privacy**

- Open clipboard history with **⇧⌘V**. Under **Settings** (gear or **⌘,**)
  you can switch to **⌥V**, **⌥⌘V** or **⌃⌥V**, or turn the shortcut off.
- Select with **↑** and **↓** and copy with **Return**. Use **Space** after
  selecting a row to preview its full text or image. **Esc** returns to the
  list. Spaces typed in the search field remain part of the query.
- Pause recording for 5 minutes, 15 minutes, 1 hour or 8 hours. Resume early
  from the panel or the status item’s right-click menu.
- Exclude apps by selecting an application or entering its bundle identifier.
  Exclusions apply to future copies. The app checks the foreground app and
  the optional pasteboard source marker. With exclusions enabled, unidentified
  sources are skipped. Background writes can still be attributed to the
  foreground app, so pause recording when handling sensitive data.
- Auto-delete is off by default. Choose 1 hour, 1 day, 7 days or 30 days
  to expire unpinned entries, including current history. This runs on startup,
  when the setting changes and roughly once a minute, even while paused.
- Launch at login is opt-in. Move the app to `/Applications`, open it there
  and enable **Launch at login**. Approve the login item in System Settings
  if macOS asks.

**System monitor**

- Choose any combination of CPU usage, CPU temperature, memory and network speed in Settings or
  the status item's right-click menu. The arrows show download and upload
  rates per second. K, M and G represent KB, MB and GB.
- Fixed-width readout: changing from `9%` to `11%` or `100%` never moves the
  item or its neighbours; values are padded to a three-digit cell.
- The CPU card shows usage, user/system split, sparkline history, load average
  and average CPU temperature in °C. Temperature uses the AppleSMC `TCMb`
  sensor when available. A dash indicates a missing or invalid reading.
- Memory: used/total, active, wired, compressed, cached, swap.
- Disk: used and free space on the boot volume.
- Network: current download/upload rate.
- Uptime and battery state (charge, AC, time remaining).
- CPU, memory and network refresh every 1.5 seconds, disk every 15 seconds
  and battery every 30 seconds. Sampling runs off the main thread.

**Storage cleanup**

- The System tab has a **Review…** button that opens a cleanup sheet with the
  size of every category before anything is touched.
- Categories: application caches, logs, temp files older than 24 hours, Xcode
  DerivedData, Xcode device support, simulator caches, and SwiftPM / Homebrew /
  CocoaPods / npm caches.
- Safe defaults: only caches, logs and old temp files are preselected. The
  large developer caches are opt-in.
- **Clean** shows an estimate. **Delete** confirms the reviewed selection.
  The app only attempts to remove regular files listed in that scan. Files
  added later require a new review.
- The cleaner checks file identity, size and timestamps immediately before
  deletion and asks macOS to skip busy files. It leaves directories, symbolic
  links and multiply linked files in place. It never uses sudo.
- After cleanup the sheet rescans and reports skipped files and the estimated
  allocated size of removed files. Actual free space can differ on APFS.

**Menu bar panel**

- Two tabs in one popover: Clipboard and System.
- First launch opens the panel automatically.
- Right-click the menu bar item for display options, About and Quit.
- Liquid Glass panel: glass cards, tinted glass segmented control, glass
  search field and buttons, with adaptive dark/light appearance.

## Download for Mac

For Apple Silicon Macs running macOS 26 or later, download
`Pasteboard-macOS-arm64.zip` from **Assets** on the
[Releases page](https://github.com/LBkos/ClipboardStats/releases).
For a development build, open a successful [GitHub Actions run on main](https://github.com/LBkos/ClipboardStats/actions/workflows/ci.yml?query=branch%3Amain+is%3Asuccess)
and use the download link in the run summary.
Unzip it and drag `Pasteboard.app` into `/Applications`. The app uses an
ad-hoc signature and is not notarized, so macOS may block the first launch.

## Updates

Install version 1.2 or later manually once. Version 1.1 does not have an
updater. Pasteboard checks the latest GitHub Release about once a day while
running. A download icon in the panel indicates an available update.
Click it to review the update and choose whether to download, install and
relaunch. You can also right-click the menu bar item and select **Check for
Updates…**. Under **Settings → Software Update** you can disable scheduled
checks and continue checking manually. Demo mode never starts the updater.

Sparkle checks the signed update feed and verifies the archive signature
before extraction. For manual recovery, quit Pasteboard and replace the
app with a previous ZIP from Releases. Keep your Application Support folder.

## Build

```bash
cd ClipboardStats
./build.sh
open build/Pasteboard.app
```

SwiftPM downloads the pinned Sparkle binary on the first build. Both
SwiftPM and `build.sh` use Swift 6 language mode. Use Swift 6.2 or
newer with the macOS 26 SDK or newer. The app requires macOS 26+ for Liquid
Glass. The script compiles all Swift files under `Sources/`, packages the
resources and verifies the ad-hoc signature. It targets Apple Silicon by
default. Change `-target` in `build.sh` for Intel.

To keep it around, drag `build/Pasteboard.app` into `/Applications`.

## Tests

Run from a macOS user session with access to the pasteboard service.
The integration tests use uniquely named pasteboards and private temporary
directories. They leave the general clipboard, user history and caches alone.
Test doubles handle global shortcuts and launch at login.

```bash
swift test -Xswiftc -warnings-as-errors
swift test -c release -Xswiftc -warnings-as-errors
```

On every push, [GitHub Actions](https://github.com/LBkos/ClipboardStats/actions/workflows/ci.yml)
runs `./build.sh` on macOS 26 to build the app and verify its signature,
then runs both test commands above. Only after both pass does it package
the app, verify the extracted copy and upload the ZIP.

## Publishing a release

The release job needs the GitHub Actions secret `SPARKLE_PRIVATE_KEY`.
It must match `SUPublicEDKey` in `Resources/Info.plist`. Keep a secure backup
of the signing key. Changing the public key alone breaks updates for
installed copies. Forks must configure their own key pair and `SUFeedURL`.
The pinned Sparkle version and checksum in `Package.swift` and the release
job must match.

Push a new numeric version tag on the commit to release.

```bash
git tag -a v1.3 -m "Pasteboard 1.3"
git push origin v1.3
```

Tags accept two or three numeric components with an optional lowercase
`v` prefix. The workflow sets both version fields from the tag before signing.
After both test runs pass, a separate job checks the ZIP's SHA-256, signs
the ZIP and the `appcast.xml` feed, then publishes them together on GitHub.
Each feed points to the exact tag's ZIP. Release
assets stay available after the Actions artifacts expire. Branch pushes
and other tags only produce temporary builds.

## Data and privacy

History lives at:

```
~/Library/Application Support/Pasteboard/
├── history.json
├── history.backup.json
└── images/
```

Clipboard contents and system metrics stay on your Mac. Update checks fetch
a signed feed from GitHub over HTTPS. Downloads use GitHub Releases. No
GitHub account is required. System profile reporting is disabled.

The footer's **Clear** removes unpinned clipboard items; pinned items stay until
unpinned and cleared. **Storage cleanup** is separate and only touches the
whitelisted cache/log/build locations listed above.

The backup mirrors the most recently saved index, including deletions.
An existing single index gets a backup on first successful load. If the
primary index is missing or corrupt, the app restores it from the backup.
When recovery fails, recording pauses and the app displays a warning.
Restore a valid index and reopen the app, or use `--reset` only if you
intend to discard the entire history. Image files have no separate backup.

## Architecture

The app uses MVVM within a single SwiftPM executable target. Each feature
keeps its domain data in `Models/`, its SwiftUI code in `Views/`, and its
presentation state in `ViewModels/`. Services own platform integrations
and disk access. SwiftUI observes `@MainActor @Observable` view models.
AppKit observes the menu bar content and panel state through `Observations`.

| Directory | Responsibilities |
| --- | --- |
| `Sources/App/` | Entry point, AppKit popover, status item, navigation and feature lifetimes |
| `Sources/Clipboard/` | Pasteboard monitoring, history, image processing, search and previews |
| `Sources/System/` | Snapshot model, counters, sampling schedule and dashboard |
| `Sources/Cleanup/` | Allowed locations, reviewed file plans, confirmation and deletion |
| `Sources/Settings/` | Preferences, app exclusions, hotkeys, launch at login and software updates |
| `Sources/Shared/` | Shared components, theme and formatting |
| `Tests/` | Swift Testing suites and temporary fixtures |

`PasteboardMonitor` captures values on the main actor. `ClipboardRepository`
serializes mutations off the UI thread and publishes the committed snapshot.
`ClipboardIndex` handles validation and recovery of the existing JSON format.
Search runs in a separate actor, and a single sampling task feeds
`SystemViewModel`. The app retains the cleanup view model so an approved
deletion can finish when the popover closes. Unconfirmed plans are discarded
on close.

The app icon lives in `Resources/AppIcon.icns`. Regenerate it with
`scripts/make_icon.py`.

## Debug flags

```bash
# Print two live samples of each metric
./build/Pasteboard.app/Contents/MacOS/ClipboardStats --stats

# Open the panel on launch (clipboard or system tab)
./build/Pasteboard.app/Contents/MacOS/ClipboardStats --show
./build/Pasteboard.app/Contents/MacOS/ClipboardStats --show-system

# Preview sample data. Demo mode disables disk cleanup, clipboard writes,
# --copy-first and --reset. Demo changes are kept in memory.
./build/Pasteboard.app/Contents/MacOS/ClipboardStats --demo --show
./build/Pasteboard.app/Contents/MacOS/ClipboardStats --demo --show-system --light

# Open the storage cleanup review sheet
./build/Pasteboard.app/Contents/MacOS/ClipboardStats --show-cleanup
./build/Pasteboard.app/Contents/MacOS/ClipboardStats --demo --show-cleanup

# Verify the cleanup whitelist against a fake home directory.
# This never reads or deletes real caches.
./build/Pasteboard.app/Contents/MacOS/ClipboardStats --cleanup-selftest

# Wipe local history and reset first-launch state
./build/Pasteboard.app/Contents/MacOS/ClipboardStats --reset
```

## Not included

- Automatic pasting. Press **⌘V** in the destination app after selecting an item.
- Not notarized: it is a locally built, ad-hoc signed app, so Gatekeeper may
  ask for confirmation on other machines.
- Storage cleanup has no undo and no scheduled/automatic cleaning. Caches are
  rebuildable, but the deletion itself is permanent.

Built locally with DeepSeek Harness.
