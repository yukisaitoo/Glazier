#!/bin/bash
# Live check (tier T4) that macOS gets its Command Tab back however a Glazier that took it goes away.
# It changes a system setting, so ask the owner before running it: each step switches macOS's Command Tab and
# Command Shift Tab off for about a second, three times in all. Quit any Glazier that has the window switcher on
# first: the check refuses to start while Command Tab is already off. Do not start Glazier while it runs: it would
# give Command Tab back to macOS under the check. It shows nothing and presses nothing.
# Steps, each in a short-lived test copy of the app:
#   1. take Command Tab, then quit the ordinary way
#   2. take it, then be ended by `kill -TERM`, as Activity Monitor's Quit and a logout do
#   3. only with --with-crash: take it, then crash on purpose. macOS may show its "quit unexpectedly" window.
# After each step it reads whether macOS answers Command Tab again. If a step leaves it off, the script switches
# it back on at the end and says so.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
mkdir -p build/probe
OUT="$(pwd)/build/probe/command-tab"
rm -f "$OUT"-*.json

step() { # name, then anything for `open`
  local name="$1"; shift
  open -n -g "$@" "$APP" --args --probe command-tab --step "$name" --out "$OUT-$name.json"
}
field() { /usr/bin/python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2]))' "$1" "$2"; }
is_on() {
  rm -f "$OUT-state.json"
  step state -W
  field "$OUT-state.json" wasOnAtStart
}
wait_for() { for _ in $(seq 50); do [ -s "$1" ] && return 0; sleep 0.1; done; return 1; }

# A step that never took Command Tab says nothing about giving it back.
require_taken() {
  local taken
  taken="$(field "$OUT-$1.json" isOnAfterTaking 2>/dev/null || true)"
  [ "$taken" = False ] && return
  echo "FAILED: $1 did not take Command Tab, so giving it back was not tested: $(field "$OUT-$1.json" error 2>/dev/null || echo "no result")"
  step repair -W
  exit 1
}

FAILED=0
report() { # what happened, the state read afterwards
  if [ "$2" = True ]; then echo "ok:     $1, and macOS answers Command Tab again"; else echo "FAILED: $1, and Command Tab is still off"; FAILED=1; fi
}

if [ "$(is_on)" != True ]; then
  echo "Command Tab is off before the check began. Glazier holds it while its window switcher is on: quit Glazier, then run this script again."
  exit 1
fi

if [ "$(field "$OUT-state.json" callsExist)" != True ]; then
  echo "macOS lacks the calls that take Command Tab: there is nothing to check."
  exit 1
fi

step take-quit -W
require_taken take-quit
report "took it and quit" "$(is_on)"

step take-wait
wait_for "$OUT-take-wait.json" || true
require_taken take-wait
kill -TERM "$(field "$OUT-take-wait.json" processID)"
sleep 1
report "took it and was ended by SIGTERM" "$(is_on)"

if [ "${1:-}" = "--with-crash" ]; then
  step take-trap -W || true
  sleep 1
  require_taken take-trap
  report "took it and crashed" "$(is_on)"
fi

if [ "$FAILED" = 1 ]; then
  step repair -W
  echo "Switched Command Tab back on. It answers again: $(is_on)"
  exit 1
fi
