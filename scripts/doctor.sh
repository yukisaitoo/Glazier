#!/bin/bash
# Live check (tier T4): the test copy of the app reads its permissions, calls the private APIs it depends on that
# only read, checks that the ones that change something still exist, creates and removes one event tap that sees no
# keyboard or pointer input, works out the list the switcher would show, takes a picture of each open window to time
# it and keeps none, and prints the report. It changes nothing and shows no windows.
# --key-tap adds a check that listens to the keyboard for a moment, to learn whether that needs the Input
# Monitoring permission. macOS may answer it with a permission prompt. Ask the owner before using it.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
new_result doctor
run_probe doctor "$@"
show_result
