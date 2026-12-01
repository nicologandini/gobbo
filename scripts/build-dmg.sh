#!/bin/bash
# Builds app/build/Gobbo-<version>.dmg for download: Apple silicon and Intel, with no paths from this Mac inside.
# shortcut: ad-hoc signed, so macOS warns on first open. Needs an Apple Developer ID and notarizing to stop that.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$ROOT/app"
STAGE="$PKG/build/dmg"
APP="$STAGE/Gobbo.app"
BUILT="$("$ROOT/scripts/build-app.sh" | tail -1)"
mkdir -p "$APP"
rsync -a --delete "$BUILT/" "$APP/"

BINS=()
for arch in arm64 x86_64; do
  OPTS=(-c release --package-path "$PKG" --triple "$arch-apple-macosx13.0")
  swift build "${OPTS[@]}" >&2
  BINS+=("$(swift build "${OPTS[@]}" --show-bin-path)/Gobbo")
done
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/Gobbo"
strip -S "$APP/Contents/MacOS/Gobbo"
plutil -remove GobboSource "$APP/Contents/Info.plist"   # no clone to update from: Check for updates looks at releases
codesign --force --sign - --timestamp=none "$APP" >&2
if grep -rqF "$HOME" "$APP"; then echo "Stopped: the app contains paths from this Mac." >&2; exit 1; fi

ln -sfn /Applications "$STAGE/Applications"
DMG="$PKG/build/Gobbo-$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist").dmg"
hdiutil create -quiet -volname Gobbo -srcfolder "$STAGE" -format UDZO -ov "$DMG"
echo "$DMG"
