#!/bin/bash
# Live check (tier T4): the test copy of the app starts window tracking, waits for its first inventory, and
# writes what it tracks next to what macOS lists, with a verdict. It moves nothing and shows no windows.
# It reads other apps through Accessibility, waiting at most a second on each. Takes about five seconds.
# The engine's own debug lines are only kept while something listens: to see them, run this in another
# terminal first:
#   /usr/bin/log stream --level debug --predicate 'subsystem == "com.yukisaitoo.Glazier" AND category == "windows"'
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
new_result desktop-model
run_probe desktop-model
show_result
