#!/bin/bash
# Print which permissions the dev build holds. With --request, macOS also shows its permission prompts.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="build/Glazier Dev.app"
[[ -d "$APP" ]] || scripts/build.sh >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/permissions.json"
rm -f "$OUT"
# -n: a new copy even if the app is already running. -g: do not bring it to the front. -W: wait for it to quit.
# Started through `open` so macOS judges the app's own grant, not the terminal's (docs/research/permissions.md).
open -n -g -W "$APP" --args --probe permissions "$@" --out "$OUT"
cat "$OUT"
echo
