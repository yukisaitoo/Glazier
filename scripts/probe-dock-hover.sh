#!/bin/bash
# Hands-on check (tier T5: only the real pointer over the Dock makes the Dock report a hover). The test copy
# of the app watches the Dock's row of icons through Accessibility for 25 seconds or the number given. You move
# the pointer over the Dock while it watches. It shows nothing, clicks nothing and moves nothing. It writes what
# the Dock said: each hover it reported, and what two other ways of reading a hover saw, with a verdict.
# It beeps when it starts watching and again when it stops. Between the beeps:
#   1. bring the Dock up and rest the pointer for about a second on each of three or four running apps
#   2. rest it on an app that is not running, and on the Trash
#   3. move away and let the Dock hide
#   4. bring the Dock up once more and rest on one running app
# It asks for no new permission. If macOS asks for one, say so.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/dock-hover.json"
rm -f "$OUT"
echo "Building is done. Watching starts at the first beep, about a second from now, for ${1:-25} seconds."
open -n -g -W "build/test/Glazier.app" --args --probe dock-hover --seconds "${1:-25}" --out "$OUT"
cat "$OUT"
echo
