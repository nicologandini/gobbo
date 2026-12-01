#!/bin/bash
# Draws both mascots on a paper tile and writes app/Resources/Gobbo.icns. Needs Google Chrome.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
FIGS="$ROOT/app/Resources/figures"
WORK="$ROOT/app/build/icon"
SET="$WORK/Gobbo.iconset"
mkdir -p "$SET"
big() { sed -E 's/ width="96" height="96"//' "$FIGS/$1"; }
cat > "$WORK/icon.html" <<HTML
<!doctype html><meta charset="utf-8">
<style>
  html, body { margin: 0; width: 1024px; height: 1024px; background: transparent; overflow: hidden; }
  .tile { position: absolute; left: 100px; top: 100px; width: 824px; height: 824px; border-radius: 186px; overflow: hidden;
          background: linear-gradient(115deg, #CFE3B4 0 50%, #BFE0F3 50% 100%); box-shadow: inset 0 0 0 18px #2B2420; }
  svg { position: absolute; display: block; }
  .a svg { width: 640px; height: 640px; left: 10px; top: 130px; }
  .b svg { width: 520px; height: 520px; left: 360px; top: 232px; }
</style>
<div class="tile"><div class="b">$(big goccia/wave.svg)</div><div class="a">$(big gobbo/idle.svg)</div></div>
<script>document.querySelectorAll("svg").forEach((s) => { s.pauseAnimations(); s.setCurrentTime(0.3); });</script>
HTML
"$CHROME" --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 --user-data-dir="$WORK/chrome" \
  --force-device-scale-factor=1 --window-size=1024,1024 --screenshot="$WORK/icon.png" "file://$WORK/icon.html" >/dev/null 2>&1
for s in 16 32 128 256 512; do
  sips -z $s $s "$WORK/icon.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "$WORK/icon.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o "$ROOT/app/Resources/Gobbo.icns"
echo "Wrote app/Resources/Gobbo.icns"
