#!/bin/bash
# Builds Gobbo.app, copies it to ~/Applications, and opens it.
#   APP_DIR=...    install location (default ~/Applications)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="${APP_DIR:-$HOME/Applications}"
APP="$APP_DIR/Gobbo.app"

BUILT="$("$ROOT/scripts/build-app.sh" | tail -1)"
pkill -x Gobbo 2>/dev/null || true
mkdir -p "$APP"
rsync -a --delete "$BUILT/" "$APP/"
open -g "$APP"
echo "Installed and running: $APP. Look for the little figure in your menu bar."
