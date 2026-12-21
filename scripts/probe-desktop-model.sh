#!/bin/bash
# Live check (tier T4): a copy of the dev build starts window tracking, waits for its first inventory, and
# writes what it tracks next to what macOS lists, with a verdict. It moves nothing and shows no windows.
# It reads other apps through Accessibility, waiting at most a second on each. Takes about five seconds.
# The engine's own debug lines are only kept while something listens: to see them, run this in another
# terminal first:
#   /usr/bin/log stream --level debug --predicate 'subsystem == "com.yukisaitoo.Glazier.dev" AND category == "windows"'
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/desktop-model.json"
rm -f "$OUT"
open -n -g -W "build/Glazier Dev.app" --args --probe desktop-model --out "$OUT"
cat "$OUT"
echo
