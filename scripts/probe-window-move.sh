#!/bin/bash
# Live check (tier T4): the test copy of the app moves, resizes and captures a fixture window, and reports whether
# that changed which app is in front. One small window opens behind every other window for about a second, once
# nobody is using the Mac.
# Needs Accessibility and Screen Recording granted to Glazier. Usage: probe-window-move.sh [--front]
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
new_result window-move
start_fixture "$@"
run_probe window-move --when-away --pid "$FIXTURE"
show_result
echo "Capture: $OUT.png"
