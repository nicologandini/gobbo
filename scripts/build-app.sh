#!/bin/bash
# Builds app/build/Gobbo.app (release, ad-hoc signed). Prints the bundle path.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$ROOT/app"
APP="$PKG/build/Gobbo.app"

swift build -c release --package-path "$PKG" >&2
BIN="$(swift build -c release --package-path "$PKG" --show-bin-path)/Gobbo"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Gobbo"
cp "$PKG/Info.plist" "$APP/Contents/Info.plist"
rsync -a --delete --exclude '.DS_Store' "$PKG/Resources/" "$APP/Contents/Resources/"
cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"
plutil -lint -s "$APP/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$APP" >&2
echo "$APP"
