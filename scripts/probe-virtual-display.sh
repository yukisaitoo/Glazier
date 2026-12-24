#!/bin/bash
# Disruptive live check: ask the owner before every run. It is not tier T4, because it changes the real screen.
# It adds a display with no hardware behind it, puts the fixture window on it, and reports what that did to the
# rest of the desktop. Needs Accessibility and Screen Recording granted to Glazier.
#
# While the extra display is attached, about 10 seconds, the built-in screen's resolution can change, and windows
# move or resize with it: docs/research/testing-facts.md "Attaching a virtual display changes the built-in display's resolution".
# The pointer can leave the real screen. The display is removed when the fixture process exits.
#
# Usage: probe-virtual-display.sh [--full-screen]
#   --full-screen  afterwards, also put the fixture window into full screen on the new display,
#                  to see whether that display gets a second Space and what it does to focus.
#                  The fixture takes keyboard focus while it is in full screen.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
DIR="$(pwd)/build/probe/virtual-display"
rm -rf "$DIR"
mkdir -p "$DIR"

snapshot() { # name, extra probe arguments...
  local name="$1"
  shift
  open -n -g -W "$APP" --args --probe desktop-snapshot --out "$DIR/$name.json" "$@"
}

snapshot before

"$(swift build --disable-sandbox --show-bin-path)/GlazierFixture" --virtual-display >"$DIR/fixture.out" &
FIXTURE=$!
# The fixture leaves full screen before it exits, which takes a few seconds. Waiting for it matters:
# see docs/research/testing-facts.md "A full screen window on a virtual display takes the focus, and killing it strands its Space".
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
