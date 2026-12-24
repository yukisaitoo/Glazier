#!/bin/bash
# Live check (tier T4): the test copy of the app watches one window of a running app for a few seconds and keeps a
# picture each time what the window draws changes. It shows nothing and touches nothing: do to the window whatever
# is to be looked at (open Mission Control, click away) while it runs. Needs Screen Recording granted to Glazier.
# Usage: probe-window-watch.sh [bundle id] [seconds]. Default: the running app's largest window, for 12 seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
BUNDLE_ID="${1:-com.yukisaitoo.Glazier}"
SECONDS_TO_WATCH="${2:-12}"
new_result window-watch
mkdir "${OUT%.json}.pictures"
echo "Watching $BUNDLE_ID for $SECONDS_TO_WATCH seconds. Go."
run_probe window-watch --bundle-id "$BUNDLE_ID" --seconds "$SECONDS_TO_WATCH" --dir "${OUT%.json}.pictures"
show_result
