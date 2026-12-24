#!/bin/bash
# Live check (tier T4): the test copy of the app puts the settings window on screen behind every other window
# for about a second, captures it, writes its layers out as text and quits. It does not become the front app. It waits
# until nobody is using the Mac.
# Needs Screen Recording granted to Glazier.
# Usage: probe-settings-window.sh [page]. The page is general, windowSnapping, windowSwitcher, spaces, shortcuts,
# permissions or about, and general when left out. An unknown one captures nothing and prints the list.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
new_result settings-window
run_probe settings-window --when-away --page "${1:-general}"
show_result
[[ -f "$OUT.png" ]] || { echo "Nothing was captured: see the result." >&2; exit 1; }
echo "Capture: $OUT.png"
echo "Layers: $OUT.png.layers.txt"
