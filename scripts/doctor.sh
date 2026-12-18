#!/bin/bash
# Live check (tier T4): a copy of the dev build reads its permissions, calls each private API it depends on,
# creates and removes one event tap that sees no keyboard or pointer input, and prints the report.
# It changes nothing and shows no windows.
# --key-tap adds a check that listens to the keyboard for a moment, to learn whether that needs the Input
# Monitoring permission. macOS may answer it with a permission prompt. Ask the owner before using it.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/doctor.json"
rm -f "$OUT"
open -n -g -W "build/Glazier Dev.app" --args --probe doctor "$@" --out "$OUT"
cat "$OUT"
echo
