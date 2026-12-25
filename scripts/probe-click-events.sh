#!/bin/bash
# Live check (tier T5) that the event macOS posts for a click on another app's window still names that window, in the
# fields the app reads. For after a macOS update: `doctor.sh` only learns that the event can be listened for.
# The owner starts it and does the clicking: for 45 seconds (or --seconds <n>), click back and forth between windows
# of different apps, on their title bars, about once a second. Leave the pointer still for a moment after each click.
# Clicks on the Dock, a Dock preview, the menu bar or another window of the same app say nothing.
# It listens only: it changes nothing, shows nothing and hears no keys. The result has app names and no window titles.
set -euo pipefail
cd "$(dirname "$0")/.."
SECONDS_TO_LISTEN=45
if [[ "${1:-}" == "--seconds" && "${2:-}" =~ ^[1-9][0-9]*$ ]]; then
  SECONDS_TO_LISTEN="$2"
elif [[ $# -ne 0 ]]; then
  echo "Usage: $0 [--seconds <n>]" >&2
  exit 1
fi
source scripts/lib/probe.sh
echo "Building the test copy if it is out of date..."
build_test_copy
new_result click-events
echo "Listening for ${SECONDS_TO_LISTEN} seconds. Click from one app's window straight to another app's, on their title bars. Not on the Dock."
run_probe click-events --seconds "$SECONDS_TO_LISTEN"
/usr/bin/python3 -I - "$OUT" <<'PYTHON'
import json, sys

result = json.load(open(sys.argv[1]))
summary = result["summary"]
if not result["tapCreated"]:
    sys.exit("macOS did not let the test copy listen. Is Glazier allowed under System & App Protection Override, for the whole Mac?")
right, announced = summary["clicksThatNamedTheRightWindow"], summary["clicksAnnounced"]
print(f"Done. {summary['mouseClicks']} clicks, {summary['events']} events, record lengths {summary['recordLengths']}.")
print(f"Clicks announced: {announced}. Named the window under the pointer: {right}.")
print(f"Fields that held its number: {summary['eventsWithTheWindowIDByField']}.")
if announced == 0:
    print("No click went from one app's window straight to another app's, or macOS no longer announces them. Try again.")
PYTHON
echo "Result: ${OUT#"$PWD/"}"
