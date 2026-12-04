<p align="center">
  <img src="docs/images/icon.png" width="128" alt="MacCleaner icon">
</p>

<h1 align="center">MacCleaner</h1>

<p align="center">
  <b>Keep a small-SSD Mac free by living on an external drive, safely.</b><br>
  One-tap cleanup, verified moves to your SSD, and screenshots that follow the drive.
</p>

<p align="center">
  <a href="https://github.com/asadDevWorld/MacCleaner/actions/workflows/build.yml"><img src="https://github.com/asadDevWorld/MacCleaner/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-blue" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5.10%2B-orange" alt="Swift 5.10+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>



https://github.com/user-attachments/assets/5e3a7ea4-78cb-4073-81d6-1641b74f594a



---

## Why this exists

A 256 GB MacBook fills up fast, especially for iOS and Android developers. Xcode, Simulators, Android Studio, Gradle and screenshots eat the space, and you end up with 1–2 GB free and a slow Mac.

The usual fix is a big external SSD. But even after you move your projects there, the internal disk keeps filling with caches, simulator runtimes, downloads and screenshots, and cleaning it by hand with Terminal commands every week gets old.

MacCleaner does that cleanup for you. It shows both disks, cleans only things that rebuild themselves, moves files to your SSD without losing anything, and points screenshots at the SSD whenever it's plugged in.

It's a small native SwiftUI app with no dependencies, no account, no network access and no analytics.

## Features

| | |
|---|---|
| **Overview** | Free space on the Mac and your SSD, a one-tap **Quick Clean**, and tips for the biggest wins. Also lives in the menu bar. |
| **Clean** | Caches, logs and leftovers that apps rebuild by themselves. A checkbox per item decides what Quick Clean includes. Add your own cache folders. |
| **Simulators** | Every installed iOS / watchOS runtime (8 GB+ each) with its size and how many simulators use it. Delete the versions you don't test on. |
| **Move to SSD** | Pick files from Downloads, Desktop, Documents and more, or drag them in from Finder. Each one is copied, checked, then removed from the Mac. |
| **Space Usage** | What's big on the internal disk. Large hidden tool folders (like `~/.gradle`) can be moved to the SSD with a link left behind. |
| **Screenshots** | Screenshots and screen recordings save to the SSD while it's connected and to the Mac when it isn't, switching automatically. |

<p align="center">
  <img src="docs/images/overview.png" width="98%" alt="Overview screen">
</p>
<p align="center">
  <img src="docs/images/clean.png" width="49%" alt="Clean screen">
  <img src="docs/images/simulators.png" width="49%" alt="Simulators screen">
</p>
<p align="center">
  <img src="docs/images/screenshots.png" width="49%" alt="Screenshots screen">
  <img src="docs/images/settings.png" width="49%" alt="Settings screen">
</p>

## Safety rules

MacCleaner deletes and moves files, so these rules are built in and covered by tests (`Tests/MacCleanerTests/SafetyTests.swift`):

- **Cleaning only touches data that rebuilds itself.** Caches, logs, build output. Never projects, documents, photos or app settings.
- **Moves are verified.** Copy → compare file count and size → only then delete the original. If anything doesn't match, the copy is removed and the original stays.
- **Nothing is overwritten.** If a name is taken on the SSD, the new file becomes `name 2`, `name 3`…
- **Anything on the SSD is left alone.** Folders that are links to the SSD (like `~/.gradle → /Volumes/MySSD/...`) are skipped when cleaning.
- **Protected folders are never moved, linked or emptied:** your home folders (Desktop, Documents, Downloads, Pictures, Movies, Music), Library essentials, Keychains, iCloud Drive, app containers, Simulator folders, `~/.ssh`, `~/.claude` and system folders. You can add your own in Settings.
- **Your own files can never be a cleanup folder.** Desktop, Documents, Downloads and the rest are refused, even if you try to add them.
- **Files in use are skipped.** Temporary and cache items that a running app has open are left alone, and temp items only go once nothing has touched them for 3 days.
- **Permanent actions ask first.** Emptying the Trash and deleting a Simulator runtime always need a confirmation.
- **Screenshot sweeps only move screenshots.** Only files macOS tagged as screen captures move. Everything else in that folder stays.

## Install

### Option 1: Download

1. Download `MacCleaner-x.y.z.zip` from [Releases](https://github.com/asadDevWorld/MacCleaner/releases).
2. Unzip it and drag **MacCleaner.app** into **Applications**.
3. The app isn't notarized by Apple, so the first time, **right-click → Open → Open**. If macOS still says it's damaged, run:

   ```bash
   xattr -dr com.apple.quarantine /Applications/MacCleaner.app
   ```

### Option 2: Build from source

Needs macOS 14+ and Xcode 15.3+ (or its Command Line Tools).

```bash
git clone https://github.com/asadDevWorld/MacCleaner.git
cd MacCleaner
./scripts/build-app.sh --install
```

That builds the app, copies it to `/Applications` and opens it. After that, open it like any other app from Applications, Spotlight or Launchpad. You only run the script again when you pull new code.

## First-time setup (2 minutes)

1. **Plug in your SSD.** MacCleaner picks the first external drive it finds. To choose another, go to **Settings → Use this drive**.
2. **Settings → Open at login.** Keeps MacCleaner running in the menu bar so screenshot switching works after every restart.
3. **Screenshots → Save to SSD whenever it's connected.** Optional, but it's what keeps the Mac from filling up again.
4. **Overview → Quick Clean.** See what it frees, then look at **Simulators** for the big wins.

When the window is open, MacCleaner is in the Dock. Close the window and it stays in the menu bar (the drive icon), where you can see free space and run Quick Clean.

## Make it yours

Everything that depends on *your* setup is a setting. Nothing is hard-coded to one person's drive or folders.

### Your SSD

**Settings → External SSD**

- **Use this drive:** any writable external drive. MacCleaner never writes to a drive you haven't chosen.
- **Folder on the SSD:** where moved files go (default `MacOffload`).

Moved files keep their place relative to your home folder, so the SSD stays organized the same way as your Mac:

```
~/Downloads/video.mp4             →  /Volumes/MySSD/MacOffload/Downloads/video.mp4
~/Documents/Screenshots/shot.png  →  /Volumes/MySSD/MacOffload/Documents/Screenshots/shot.png
~/.gradle  (Move & link)          →  /Volumes/MySSD/MacOffload/.gradle   (~/.gradle becomes a link)
```

### What Quick Clean includes

**Clean** screen: tick or untick **Quick Clean** under any item. Built-in defaults:

| Item | Path | Quick Clean by default | After deleting |
|---|---|:---:|---|
| App caches | `~/Library/Caches` | ✅ | Apps rebuild them |
| Logs | `~/Library/Logs`, Xcode device logs | ✅ | Nothing needed |
| Xcode documentation cache | `~/Library/Developer/Xcode/DocumentationCache` | ✅ | Downloaded again when you open docs |
| Simulator caches | `~/Library/Developer/CoreSimulator/Caches` | ✅ | Rebuilt automatically |
| Unavailable simulators | `xcrun simctl delete unavailable` | ✅ | They couldn't run anyway |
| npm cache | `~/.npm/_cacache` | ✅ | Downloaded again when needed |
| Chrome leftover copies | `/var/folders/…/X/com.google.Chrome.code_sign_clone` | ✅ | Nothing. The newest copy is kept while Chrome is open |
| Xcode Instruments cache | `/var/folders/…/C/com.apple.dt.Instruments` | ✅ | Rebuilt the next time you profile |
| Old temporary files | your system temp folder, Claude Code scratch | ✅ | Nothing. Only items untouched for 3+ days and not open in any app |
| Xcode DerivedData | `~/Library/Developer/Xcode/DerivedData` | ⬜ | Slower first build |
| Gradle caches | `~/.gradle/caches` | ⬜ | Dependencies downloaded again |
| Empty Trash | `~/.Trash` | never | **Permanent**, always asks |

### Your own cleanup folders

**Clean → Your folders → Add folder…**

Add any cache folder your tools create. For each one you choose:

- **Quick Clean:** include it in one-tap cleaning.
- **Only while the SSD is connected:** for fallback caches your tools use when the SSD is unplugged.

**Example: a mobile developer whose shell switches caches with the SSD.** If your `~/.zshrc` points Gradle and pub at the SSD when it's mounted, and at `~/.gradle-internal` / `~/.pub-cache-internal` when it isn't, add those two folders with **Only while the SSD is connected**. They get emptied while you're on the SSD, and they're left alone when you're working without it.

### Protected folders

**Settings → Your protected folders → Add folder…**

Anything you add here, and everything inside it, is never moved, linked or used as a cleanup folder. Good for a work folder or anything you never want touched.

### Screenshots

**Screenshots** screen:

- **When connected:** `<SSD>/<folder>/<same path as your normal screenshot folder>`.
- **When unplugged:** your normal screenshot folder (default `~/Desktop`). Change it with **Change…**.
- **Move screenshots on connect:** screenshots taken while the SSD was unplugged move over when it comes back.

### Advanced: settings from Terminal

All settings live in `defaults` under `io.github.asaddevworld.MacCleaner`. Quit the app before editing.

| Key | Type | Example |
|---|---|---|
| `ssdName` | string | `defaults write io.github.asaddevworld.MacCleaner ssdName -string "MySSD"` |
| `offloadFolderName` | string | `… offloadFolderName -string "MacBackup"` |
| `screenshotAutoSwitch` | bool | `… screenshotAutoSwitch -bool true` |
| `sweepScreenshotsOnConnect` | bool | `… sweepScreenshotsOnConnect -bool true` |
| `internalScreenshotFolder` | string | `… internalScreenshotFolder -string "$HOME/Pictures/Screenshots"` |
| `extraProtectedPaths` | array | `… extraProtectedPaths -array "~/Work" "~/Clients"` |
| `customCleanupFolders` | JSON string | see below |

```bash
defaults write io.github.asaddevworld.MacCleaner customCleanupFolders -string '[
  {"path": "~/.gradle-internal",    "quickClean": true,  "onlyWhenSSDConnected": true},
  {"path": "~/.pub-cache-internal", "quickClean": true,  "onlyWhenSSDConnected": true},
  {"path": "~/tmp",                 "quickClean": false, "onlyWhenSSDConnected": false}
]'
```

Folders that hold your own files are still refused when cleaning, even if added this way.

## Simulator runtimes: the biggest win

Each iOS Simulator version is an 8 GB+ disk image on the **internal** disk. Having three or four installed is common, and that alone can be 30 GB.

macOS doesn't support keeping runtimes on an external drive, and **symlinking `~/Library/Developer/CoreSimulator` to an SSD breaks `simctl` and makes Flutter's device list hang.** So MacCleaner never moves Simulator folders. Instead, the **Simulators** screen lists each runtime with its size and marks the newest one per platform **Keep**. Delete the rest. Xcode downloads any version again from **Settings → Components** when you need it.

## Permissions

MacCleaner doesn't need Full Disk Access. You may see:

- **"Access files in your Downloads / Desktop / Documents folder"** the first time you open those folders in **Move to SSD**. Click Allow.
- **"Control Finder"** the first time you empty the Trash. MacCleaner asks Finder to empty it, the same as the Finder menu.
- **Login item notification** when you turn on **Open at login**.

## Troubleshooting

**Screenshots didn't switch when I plugged in the SSD.**
MacCleaner must be running. Turn on **Settings → Open at login**. Check that the right drive is selected in Settings.

**I ejected the SSD and screenshots stopped saving.**
MacCleaner switches back to the Mac folder as soon as macOS reports the drive is gone, even if it was pulled out without ejecting. If MacCleaner wasn't running at that moment, open it once and it switches.

**A tool can't find its data after "Move & link".**
The data is on the SSD, so it's only there while the SSD is connected. Plug it in, or move the folder back: delete the link and copy the folder back from `<SSD>/MacOffload/`.

**macOS says the app is damaged or can't be opened.**
See [Install → Download](#option-1-download). Builds aren't notarized.

**Quick Clean freed less than shown.**
Some cache files are in use by running apps and are skipped; the activity log says how many. Chrome's leftover copies also share most of their data with Chrome itself, so deleting them frees less than their listed size.

**My Mac shows lots of "System Data".**
Two common causes MacCleaner can't clean: swap memory (macOS writes RAM to disk when memory is tight, and only a restart clears it, so restart every week or so) and a downloaded macOS update waiting to be installed.

## Uninstall

```bash
# 1. Quit MacCleaner (menu bar icon → Quit), then:
rm -rf /Applications/MacCleaner.app
defaults delete io.github.asaddevworld.MacCleaner

# 2. If screenshots were switched to the SSD, point them back to the Desktop:
defaults write com.apple.screencapture location ~/Desktop
killall SystemUIServer
```

Files you moved stay on your SSD under `MacOffload/`.

## Project structure

```
Sources/MacCleaner/
  MacCleanerApp.swift       App, window, menu bar, Dock behavior
  AppState.swift            State, drive mount/eject handling
  Preferences.swift         Every user setting
  Cleanup.swift             Cleanup items, measure and clean
  FileMover.swift           Verified moves, move & link, protected folders
  ScreenshotManager.swift   macOS screenshot location
  SimulatorRuntimes.swift   xcrun simctl runtime list / delete
  DiskInfo.swift            Disk sizes, folder sizes
  Views/                    One SwiftUI file per screen
Tests/MacCleanerTests/      Safety tests
scripts/build-app.sh        Build, install, or zip the app
scripts/make-icon.sh        Regenerate the app icon
docs/images/                README screenshots
docs/video/                 Launch video (MP4 + GIF preview)
```

## Contributing

Ideas for new cleanup items, bug reports and fixes are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first: every change has to keep the [safety rules](#safety-rules).

## License

[MIT](LICENSE). Use it, change it, share it.

MacCleaner is not affiliated with Apple. It deletes caches and moves files on your Mac. The safety rules above are tested, but keep backups of anything you can't lose.
