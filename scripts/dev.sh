#!/bin/bash
# Dev loop: regenerate figures, run the tests, rebuild, and run the build copy with its own settings
# in app/build/home, so it never touches your real ones. Stops any running Gobbo first.
#   scripts/dev.sh [stretch|water|intro|home]    ...and show that right away
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
python3 "$ROOT/scripts/build-figures.py"
"$ROOT/scripts/test.sh"
APP="$("$ROOT/scripts/build-app.sh" | tail -1)"
pkill -x Gobbo 2>/dev/null || true
GOBBO_HOME="$ROOT/app/build/home" exec "$APP/Contents/MacOS/Gobbo" ${1:+--show "$1"}
