#!/bin/bash
# Live check (tier T4): the test copy of the app watches one window of a running app for a few seconds and keeps a
# picture each time what the window draws changes. It shows nothing and touches nothing: do to the window whatever
# is to be looked at (open Mission Control, click away) while it runs. Needs Screen Recording granted to Glazier.
# Usage: probe-window-watch.sh [bundle id] [seconds]. Default: the running app's largest window, for 12 seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
BUNDLE_ID="${1:-com.yukisaitoo.Glazier}"
SECONDS_TO_WATCH="${2:-12}"
DIR="$(pwd)/build/probe/window-watch"
rm -rf "$DIR"
mkdir -p "$DIR"
echo "Watching $BUNDLE_ID for $SECONDS_TO_WATCH seconds. Go."
open -n -g -W "build/test/Glazier.app" --args --probe window-watch --bundle-id "$BUNDLE_ID" --seconds "$SECONDS_TO_WATCH" \
  --dir "$DIR" --out "$DIR/result.json"
cat "$DIR/result.json"
echo
