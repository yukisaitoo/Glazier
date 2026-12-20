#!/bin/bash
# Live check (tier T4): a copy of the dev build shows the Space number box for about two seconds, captures it, lets
# it fade and quits. The box is in front of every window, in the middle of the screen the pointer is on. It takes no
# focus and no clicks, and no Space is switched. Needs Screen Recording granted to Glazier Dev.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/space-number.json"
rm -f "$OUT" "$OUT.png"
open -n -g -W "build/Glazier Dev.app" --args --probe space-number --out "$OUT"
cat "$OUT"
echo
echo "Capture: $OUT.png"
