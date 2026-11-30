# Contributing to MacCleaner

Thanks for helping. MacCleaner deletes and moves files on people's Macs, so **safety comes before features**. Every change must keep the promises in the [README](README.md#safety-rules).

## Setup

You need macOS 14 or later and Xcode 15.3+ (or the matching Command Line Tools).

```bash
git clone https://github.com/asadDevWorld/MacCleaner.git
cd MacCleaner
swift test                      # safety tests
./scripts/build-app.sh          # builds build/MacCleaner.app
open build/MacCleaner.app
```

You can also open `Package.swift` in Xcode and run the `MacCleaner` scheme.

To open the app straight on one screen while you work on it:

```bash
open build/MacCleaner.app --args -startSection "Move to SSD"
```

Valid names: `Overview`, `Clean`, `Simulators`, `Move to SSD`, `Space Usage`, `Screenshots`, `Settings`.

## Where things live

| File | What it does |
|---|---|
| `Sources/MacCleaner/Cleanup.swift` | Built-in cleanup items, measuring and cleaning |
| `Sources/MacCleaner/FileMover.swift` | Copy → verify → delete moves, move & link, protected folders |
| `Sources/MacCleaner/Preferences.swift` | Every user setting (stored in UserDefaults) |
| `Sources/MacCleaner/ScreenshotManager.swift` | Reads and writes the macOS screenshot location |
| `Sources/MacCleaner/SimulatorRuntimes.swift` | `xcrun simctl runtime` list and delete |
| `Sources/MacCleaner/AppState.swift` | App state, drive mount/eject handling |
| `Sources/MacCleaner/Views/` | One SwiftUI file per screen |
| `Tests/MacCleanerTests/SafetyTests.swift` | Tests for the safety rules |

## Adding a built-in cleanup item

Add a `CleanupItem` in `CleanupCatalog.items(ssdConnected:)`. Before you do, make sure:

1. The folder holds **only data that rebuilds itself** (caches, logs, build output). No settings, no user files, no login state.
2. The `detail` text says in plain words what it is and what happens after it's deleted.
3. `quickClean: true` only if deleting it has no visible cost beyond a slower first run. Anything that re-downloads gigabytes (like Gradle caches) stays `false`.
4. Paths are relative to the home folder. Never hard-code a user name or a drive name.

## Safety checklist for every PR

- `swift test` passes, and new risky logic has a test in `SafetyTests.swift`.
- Nothing can delete or move the user's own files (Desktop, Documents, Downloads, Pictures, Movies, Music, iCloud).
- Moves still copy, verify, and only then delete. Nothing is overwritten.
- Anything permanent (Trash, Simulator runtimes) asks first.
- No network calls, analytics or telemetry. MacCleaner works fully offline.

## Style

- Swift, SwiftUI, no third-party dependencies.
- Braces on every `if` / `else` / loop.
- Keep UI text short and plain. Say what will happen, not how clever it is.
- Small, focused PRs are easiest to review.

## Releases (maintainers)

1. Update `CHANGELOG.md`.
2. Tag and push: `git tag v1.1.0 && git push origin v1.1.0`.
3. The **Release** workflow builds `MacCleaner-1.1.0.zip` and publishes a GitHub release.
