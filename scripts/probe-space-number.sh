#!/bin/bash
# Live check (tier T4): the test copy of the app shows the Space number box for about two seconds, captures it, lets
# it fade and quits. The box is in front of every window, in the middle of the screen the pointer is on. It takes no
# focus and no clicks, and no Space is switched. Needs Screen Recording granted to Glazier.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/space-number.json"
rm -f "$OUT" "$OUT.png"
open -n -g -W "build/test/Glazier.app" --args --probe space-number --out "$OUT"
cat "$OUT"
echo
echo "Capture: $OUT.png"
