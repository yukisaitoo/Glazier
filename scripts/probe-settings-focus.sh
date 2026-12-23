#!/bin/bash
# Hands-on check (tier T5: only the key window of the active app is drawn in its active look, and only a person
# opens Mission Control). The test copy of the app shows the real settings window in front, on made-up data, and
# takes focus. For 20 seconds or the number given it writes down when the app is active and the window key, when
# Mission Control is up, every change to the window's layers, and a picture of the screen where the sidebar is each
# time that piece of the screen changes. The pictures show whatever passes over that place, other windows included.
# They stay in build/probe/settings-focus.
# It beeps when it starts and again when it stops. Between the beeps, leave the window where it is and:
#   1. open Mission Control, wait a second, close it
#   2. do that twice more
# Usage: probe-settings-focus.sh [seconds]. Needs Screen Recording granted to Glazier.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
DIR="$(pwd)/build/probe/settings-focus"
rm -rf "$DIR"
mkdir -p "$DIR"
echo "Building is done. The settings window opens now. Watching starts at the beep, for ${1:-20} seconds."
open -n -W "build/test/Glazier.app" --args --probe settings-focus --seconds "${1:-20}" --dir "$DIR" --out "$DIR/result.json"
cat "$DIR/result.json"
echo
