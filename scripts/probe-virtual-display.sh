#!/bin/bash
# Live check (tier T4): add a display with no hardware behind it, put the fixture window on it, and report
# what that did to the rest of the desktop. Needs Accessibility and Screen Recording granted to Glazier.
#
# For a few seconds the Mac has an extra display nobody can see. Windows can shift, and the pointer can
# leave the real screen. The display is removed when the fixture process exits.
#
# Usage: probe-virtual-display.sh [--full-screen]
#   --full-screen  afterwards, also put the fixture window into full screen on the new display,
#                  to see whether that display gets a second Space and what it does to focus.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
DIR="$(pwd)/build/probe/virtual-display"
rm -rf "$DIR"
mkdir -p "$DIR"
APP="build/test/Glazier.app"

snapshot() { # name, extra probe arguments...
  local name="$1"
  shift
  open -n -g -W "$APP" --args --probe desktop-snapshot --out "$DIR/$name.json" "$@"
}

snapshot before

"$(swift build --disable-sandbox --show-bin-path)/GlazierFixture" --virtual-display >"$DIR/fixture.out" &
FIXTURE=$!
# The fixture leaves full screen before it exits, which takes a few seconds. Waiting for it matters:
# see docs/research/virtual-display.md "Killing a full-screen fixture on a virtual display leaves its Space behind".
stop_fixture() {
  kill "$FIXTURE" 2>/dev/null || return 0
  for _ in $(seq 1 80); do
    kill -0 "$FIXTURE" 2>/dev/null || return 0
    sleep 0.1
  done
}
trap stop_fixture EXIT
for _ in $(seq 1 100); do
  grep -qE "^(ready|failed)" "$DIR/fixture.out" 2>/dev/null && break
  sleep 0.1
done
grep -q "^ready" "$DIR/fixture.out" || { echo "The fixture did not start: $(cat "$DIR/fixture.out")" >&2; exit 1; }
echo "fixture: $(cat "$DIR/fixture.out")"
read -r _ _ _ VIRTUAL_DISPLAY WINDOW_DISPLAY < <(grep "^ready" "$DIR/fixture.out")
if [[ "$VIRTUAL_DISPLAY" != "$WINDOW_DISPLAY" ]]; then
  # Going on would move, and with --full-screen take over, a window on the real screen.
  echo "The fixture window is on display $WINDOW_DISPLAY, not on the virtual display $VIRTUAL_DISPLAY. Stopping." >&2
  exit 1
fi

snapshot during --compare-to "$DIR/before.json" --ignore-pid "$FIXTURE"
open -n -g -W "$APP" --args --probe window-move --pid "$FIXTURE" --out "$DIR/move.json"
if [[ "$*" == *"--full-screen"* ]]; then
  kill -USR1 "$FIXTURE"
  # The full-screen transition is animated.
  sleep 3
  snapshot full-screen --compare-to "$DIR/during.json" --ignore-pid "$FIXTURE"
fi

stop_fixture
sleep 2
snapshot after --compare-to "$DIR/before.json" --ignore-pid "$FIXTURE"
echo "Results in $DIR"
