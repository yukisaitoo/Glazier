#!/bin/bash
# Run an action in the dev build that is already running, through the control channel, and print its reply.
# Presses no keys and shows no windows. Start the dev build first: open "build/test/Glazier.app".
set -euo pipefail
if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <action name>" >&2
  exit 1
fi
cd "$(dirname "$0")/.."
APP="build/test/Glazier.app"
[[ -d "$APP" ]] || scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/action.json"
rm -f "$OUT"
# -n: a second copy, which only passes the request on and quits. -g: do not bring it to the front. -W: wait for it to quit.
open -n -g -W "$APP" --args --action "$1" --out "$OUT"
cat "$OUT"
echo
