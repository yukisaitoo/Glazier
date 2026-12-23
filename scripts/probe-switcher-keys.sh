#!/bin/bash
# Hands-on check (tier T5: only a real key press shows that macOS delivers Command Tab to the app). The test
# copy of the app runs the window switcher for 30 seconds or the number given, with Command Tab taken from macOS, and
# writes out what the switcher's keys heard and decided. The switcher is the real one: its panel comes up over
# everything with your real windows, as app icons and titles, and picking a window brings it forward.
# macOS's own app switcher must not appear while it runs. Quit Glazier first if its window switcher is on, and do not
# start it before the last beep: it would give Command Tab back to macOS under the check.
# It beeps about four seconds after it starts, twice at half time, and once at the end, when macOS has Command
# Tab back.
# First half, the mode where the panel stays open:
#   1. hold Command, press Tab three times, let go of Command: the panel stays
#   2. move with the arrow keys and Tab, then press Return: the selected window comes forward
#   3. Command Tab again, then Escape: the panel goes and nothing else changes
# Second half, after the double beep, the mode where letting go picks:
#   4. hold Command, press Tab twice, let go of Command: the selected window comes forward
#   5. hold Command, press Tab, press Escape with Command still down: the panel should go without picking
#   6. Command Tab and let go at once, three times in quick succession
# It listens to the modifier keys, to Command Tab, and to the keys typed while its panel is up. If macOS asks for
# a permission, say so.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/switcher-keys.json"
rm -f "$OUT"
echo "Building is done. It starts at the first beep, about four seconds from now, for ${1:-30} seconds."
open -n -g -W "build/test/Glazier.app" --args --probe switcher-keys --seconds "${1:-30}" --out "$OUT"
cat "$OUT"
echo
