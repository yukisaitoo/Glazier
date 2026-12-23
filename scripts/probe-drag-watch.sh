#!/bin/bash
# Hands-on check (tier T5: only a real drag makes macOS move a window with the pointer). The test copy of the app
# starts window tracking and listens to the left mouse button and to drags, swallowing nothing, for 20 seconds or
# the number given. You drag windows while it listens. It moves nothing and shows nothing. For each drag it writes
# what drag to snap cannot rely on and what it reads instead: whether the event named its window, how far the model
# lagged behind the drag, and what one listing of the windows cost at mouse down.
# It beeps when it starts listening and again when it stops. Between the beeps:
#   1. drag a window slowly by its title bar, for a few seconds
#   2. flick a window quickly to one side and let go at once
#   3. drag a window against the left edge of the screen and let go there
#   4. resize a window by its right edge
#   5. click once on a window without moving
# It listens to the pointer only. If macOS asks for a permission, say so: none is expected.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/drag-watch.json"
rm -f "$OUT"
echo "Building is done. Listening starts at the first beep, about three seconds from now, for ${1:-20} seconds."
open -n -g -W "build/test/Glazier.app" --args --probe drag-watch --seconds "${1:-20}" --out "$OUT"
cat "$OUT"
echo
