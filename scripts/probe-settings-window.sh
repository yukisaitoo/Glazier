#!/bin/bash
# Live check (tier T4): the test copy of the app puts the settings window on screen behind every other window
# for about a second, captures it, writes its layers out as text and quits. It does not become the front app.
# Needs Screen Recording granted to Glazier.
# Usage: probe-settings-window.sh [page]. The page is a case of SettingsPage, such as windowSnapping, and general when
# left out. An unknown one captures nothing and prints the list.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
PAGE="${1:-general}"
OUT="$(pwd)/build/probe/settings-window-$PAGE.json"
rm -f "$OUT" "$OUT.png"
open -n -g -W "build/test/Glazier.app" --args --probe settings-window --page "$PAGE" --out "$OUT"
cat "$OUT"
echo
[[ -f "$OUT.png" ]] || { echo "Nothing was captured: see errors above." >&2; exit 1; }
echo "Capture: $OUT.png"
echo "Layers: $OUT.png.layers.txt"
