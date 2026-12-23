#!/bin/bash
# Live check (tier T4): the test copy of the app starts window tracking, asks for fresh pictures of each app's
# windows the way a Dock preview does as it opens, three times over, and writes how long each picture took to land
# and which never did. It shows nothing and moves nothing. macOS shows its recording indicator meanwhile.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/picture-times.json"
rm -f "$OUT"
open -n -g -W "build/test/Glazier.app" --args --probe picture-times --out "$OUT"
cat "$OUT"
echo
