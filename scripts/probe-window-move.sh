#!/bin/bash
# Live check (tier T4): the test copy of the app moves, resizes and captures a fixture window, and reports whether
# that changed which app is in front. One small window opens behind every other window for a few seconds.
# Needs Accessibility and Screen Recording granted to Glazier. Usage: probe-window-move.sh [--front]
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/window-move.json"
READY="$(pwd)/build/probe/fixture.out"
rm -f "$OUT" "$OUT.png" "$READY"

"$(swift build --disable-sandbox --show-bin-path)/GlazierFixture" "$@" >"$READY" &
FIXTURE=$!
trap 'kill "$FIXTURE" 2>/dev/null || true' EXIT
for _ in $(seq 1 50); do
  grep -q "^ready" "$READY" 2>/dev/null && break
  sleep 0.1
done
grep -q "^ready" "$READY" || { echo "The fixture did not start" >&2; exit 1; }

open -n -g -W "build/test/Glazier.app" --args --probe window-move --pid "$FIXTURE" --out "$OUT"
cat "$OUT"
echo
echo "Capture: $OUT.png"
