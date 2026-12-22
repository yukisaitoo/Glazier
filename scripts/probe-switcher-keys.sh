#!/bin/bash
# Hands-on check (tier T5: only a real key press shows that macOS delivers Command Tab to the app). A copy of the
# dev build takes Command Tab from macOS for 30 seconds or the number given, and writes out what the window
# switcher's keys heard and decided. There is no panel yet: nothing appears on screen, and that is right.
# macOS's own app switcher must not appear either while it runs. Quit Glazier first if its window switcher is on.
# It beeps when it starts, twice at half time, and once at the end, when macOS has Command Tab back.
# First half, the mode where the panel stays open:
#   1. hold Command, press Tab three times, let go of Command
#   2. once more: Command Tab, let go
# Second half, after the double beep, the mode where letting go picks:
#   3. hold Command, press Tab twice, let go of Command
#   4. Command Tab and let go at once, three times in quick succession
# It listens to the modifier keys and to Command Tab only. If macOS asks for a permission, say so.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/switcher-keys.json"
rm -f "$OUT"
echo "Building is done. It starts at the first beep, about a second from now, for ${1:-30} seconds."
open -n -g -W "build/Glazier Dev.app" --args --probe switcher-keys --seconds "${1:-30}" --out "$OUT"
cat "$OUT"
echo
