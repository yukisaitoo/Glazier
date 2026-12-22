#!/bin/bash
# Live check (tier T4): the test copy of the app starts window tracking, waits for its first inventory, and writes
# the list the window switcher would show now, in its order, with the window the selection would start on. Beside
# it: what the list leaves out and why, and any ordinary window macOS has on screen that the list misses.
# It shows nothing and moves nothing. It reads other apps through Accessibility. The file it writes holds the
# titles of the windows that are open.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/switcher-list.json"
rm -f "$OUT"
open -n -g -W "build/test/Glazier.app" --args --probe switcher-list --out "$OUT"
cat "$OUT"
echo
