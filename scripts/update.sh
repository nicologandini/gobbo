#!/bin/bash
# Gets the latest main and reinstalls. Settings › Check for updates… runs this in Terminal.
# Only fast-forwards: stops without changing anything if your copy has gone its own way.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
git -C "$ROOT" pull --ff-only origin main
exec "$ROOT/scripts/install.sh"
