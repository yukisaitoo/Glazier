#!/bin/bash
# Live check (tier T4): the test copy of the app starts window tracking, waits for its first inventory, and writes
# the list the window switcher would show now, in its order, with the window the selection would start on. Beside
# it: what the list leaves out and why, and any ordinary window macOS has on screen that the list misses.
# It shows nothing and moves nothing. It reads other apps through Accessibility. The file it writes holds the
# titles of the windows that are open.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
new_result switcher-list
run_probe switcher-list
show_result
