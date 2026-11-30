#!/bin/zsh
# Builds MacCleaner.app into ./build.
#
# Usage:
#   ./scripts/build-app.sh             # build/MacCleaner.app
#   ./scripts/build-app.sh --install   # also copy to /Applications and open it
#   ./scripts/build-app.sh --zip       # also make build/MacCleaner-<version>.zip for a release
#
# Optional environment variables:
#   BUNDLE_ID=io.github.yourname.MacCleaner   app identifier (forks should set their own)
#   VERSION=1.2.0                             version shown in Finder / About
set -euo pipefail
cd "$(dirname "$0")/.."

INSTALL=false
ZIP=false
for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=true ;;
    --zip) ZIP=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

swift build -c release
BIN="$(swift build -c release --show-bin-path)/MacCleaner"
APP="build/MacCleaner.app"
PLIST="$APP/Contents/Info.plist"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MacCleaner"
cp Resources/Info.plist "$PLIST"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [[ -n "${BUNDLE_ID:-}" ]]; then
  plutil -replace CFBundleIdentifier -string "$BUNDLE_ID" "$PLIST"
fi
if [[ -n "${VERSION:-}" ]]; then
  plutil -replace CFBundleShortVersionString -string "$VERSION" "$PLIST"
  plutil -replace CFBundleVersion -string "$VERSION" "$PLIST"
fi
# Ad-hoc signature: fine for running on your own Mac. Releases for others ideally get notarized.
codesign --force --sign - "$APP"
echo "Built $APP ($(plutil -extract CFBundleIdentifier raw "$PLIST") $(plutil -extract CFBundleShortVersionString raw "$PLIST"))"

if $ZIP; then
  ZIPFILE="build/MacCleaner-$(plutil -extract CFBundleShortVersionString raw "$PLIST").zip"
  rm -f "$ZIPFILE"
  ditto -c -k --keepParent "$APP" "$ZIPFILE"
  echo "Packed $ZIPFILE"
fi

if $INSTALL; then
  pkill -x MacCleaner 2>/dev/null || true
  rm -rf /Applications/MacCleaner.app
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/MacCleaner.app"
  open /Applications/MacCleaner.app
fi
