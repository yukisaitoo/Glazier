#!/bin/bash
# Live check (tier T4): the test copy of the app starts window tracking and moves a fixture window: to a
# plain frame through `Desktop.act(on:)` once, then five times at once, then to each layout as the snapping
# feature does. It reports where the window ended according to Accessibility, the window server and the model, and
# whether the front app changed. Arguments go to the fixture: --min-size 900x300, --fixed-size or --cell-size
# 9x17 make its window one that resists.
# One window opens behind every other window for about two seconds, and ends as large as the screen. It waits until
# nobody is using the Mac.
# Needs Accessibility granted to Glazier. While it runs, the test copy's log is kept beside the result,
# with the engine's debug lines, and the lines between the probe's marks are counted
# at the end.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
new_result snap
LOG="${OUT%.json}.log"
start_fixture "$@"
/usr/bin/log stream --level debug --style compact \
  --predicate 'subsystem == "com.yukisaitoo.Glazier" AND processImagePath CONTAINS "/build/test/"' >"$LOG" 2>&1 &
STREAM=$!
trap 'kill "$FIXTURE" "$STREAM" 2>/dev/null || true' EXIT

run_probe snap --when-away --window "$WINDOW" --pid "$FIXTURE"
sleep 1
kill "$STREAM" 2>/dev/null || true
show_result
for STEP in single burst; do
  LINES="$(sed -n "/snap probe: $STEP begins/,/snap probe: $STEP ends/p" "$LOG")"
  echo "Log, $STEP: $(grep -c "windowMovedOrResized" <<<"$LINES" || true) move or resize events reduced," \
    "$(grep -c "coalesced" <<<"$LINES" || true) batches with merged events," \
    "$(grep -c "" <<<"$LINES" || true) lines in all"
done
echo "Log: ${LOG#"$PWD/"}"
