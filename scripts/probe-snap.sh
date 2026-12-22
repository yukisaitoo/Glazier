#!/bin/bash
# Live check (tier T4): the test copy of the app starts window tracking and moves a fixture window through
# `Desktop.act(on:)`, as the snapping feature does: to a plain frame once, then five times at once, then to each
# layout. It reports where the window ended according to Accessibility, the window server and the model, and
# whether the front app changed. Arguments go to the fixture: --min-size 900x300, --fixed-size or --cell-size
# 9x17 make its window one that resists.
# One window opens behind every other window for about fifteen seconds, and ends as large as the screen.
# Needs Accessibility granted to Glazier. While it runs, the test copy's log is kept in
# build/probe/snap.log, with the engine's debug lines, and the lines between the probe's marks are counted
# at the end.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/snap.json"
LOG="$(pwd)/build/probe/snap.log"
READY="$(pwd)/build/probe/fixture.out"
rm -f "$OUT" "$LOG" "$READY"

"$(swift build --disable-sandbox --show-bin-path)/GlazierFixture" "$@" >"$READY" &
FIXTURE=$!
/usr/bin/log stream --level debug --style compact \
  --predicate 'subsystem == "com.yukisaitoo.Glazier" AND processImagePath CONTAINS "/build/test/"' >"$LOG" 2>&1 &
STREAM=$!
trap 'kill "$FIXTURE" "$STREAM" 2>/dev/null || true' EXIT
for _ in $(seq 1 50); do
  grep -q "^ready" "$READY" 2>/dev/null && break
  sleep 0.1
done
grep -q "^ready" "$READY" || { echo "The fixture did not start" >&2; exit 1; }
WINDOW="$(awk '/^ready/ { print $3 }' "$READY")"

open -n -g -W "build/test/Glazier.app" --args --probe snap --window "$WINDOW" --out "$OUT"
sleep 1
kill "$STREAM" 2>/dev/null || true
cat "$OUT"
echo
for STEP in single burst; do
  LINES="$(sed -n "/snap probe: $STEP begins/,/snap probe: $STEP ends/p" "$LOG")"
  echo "Log, $STEP: $(grep -c "windowMovedOrResized" <<<"$LINES" || true) move or resize events reduced," \
    "$(grep -c "coalesced" <<<"$LINES" || true) batches with merged events," \
    "$(grep -c "" <<<"$LINES" || true) lines in all"
done
echo "Log: $LOG"
