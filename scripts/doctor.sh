#!/bin/bash
# Live check (tier T4): the test copy of the app reads its permissions, calls the private APIs it depends on that
# only read, checks that the ones that change something still exist, creates and removes one event tap that sees no
# keyboard or pointer input, and prints the report. It changes nothing and shows no windows.
# --key-tap adds a check that listens to the keyboard for a moment, to learn whether that needs the Input
# Monitoring permission. macOS may answer it with a permission prompt. Ask the owner before using it.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh --test >/dev/null
mkdir -p build/probe
OUT="$(pwd)/build/probe/doctor.json"
rm -f "$OUT"
open -n -g -W "build/test/Glazier.app" --args --probe doctor "$@" --out "$OUT"
cat "$OUT"
echo
