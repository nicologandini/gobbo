#!/bin/bash
# Runs the schedule and settings checks. Only needs the command line tools, not Xcode.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ROOT/app/build"
swiftc -o "$ROOT/app/build/test" "$ROOT/app/Sources/Gobbo/Schedule.swift" "$ROOT/app/Sources/Gobbo/Store.swift" "$ROOT/app/Sources/Gobbo/Updates.swift" "$ROOT/tests/main.swift"
"$ROOT/app/build/test"
