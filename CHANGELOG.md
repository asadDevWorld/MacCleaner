# Changelog

All notable changes are listed here. Versions follow [Semantic Versioning](https://semver.org).

## 1.1.0

- New cleanup item: **Chrome leftover copies**. Chrome can leave a ~1.5 GB copy of itself behind after a crash or force-quit; the newest copy is kept while Chrome is open.
- New cleanup item: **Xcode Instruments cache**.
- New cleanup item: **Old temporary files**: only items untouched for 3+ days and not open in any app, the same rule macOS uses at restart.
- Cleanup skips any item a running app has open.
- System temp folders are found through macOS, so a custom `TMPDIR` in your shell can't redirect cleanup.

## 1.0.0

First public release.

- Overview of the internal disk and your external SSD, with one-tap Quick Clean.
- Clean screen with built-in cache items, a Quick Clean checkbox per item and your own cleanup folders.
- Simulator runtime list with size, simulator count and delete.
- Move to SSD: copy, verify, then remove the original, keeping your home-folder layout.
- Space Usage scan with "Move & link" for large hidden tool folders.
- Automatic screenshot location switching when the SSD connects or ejects.
- Settings for the drive, the SSD folder name and your own protected folders.
