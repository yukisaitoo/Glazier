#!/bin/bash
# Live check (tier T4): the test copy of the app shows the Space number box for about two seconds, captures it, lets
# it fade and quits. The box is in front of every window, in the middle of the screen the pointer is on. It takes no
# focus and no clicks, and no Space is switched. It waits until nobody is using the Mac. Needs Screen Recording granted to Glazier.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
new_result space-number
run_probe space-number --when-away
show_result
echo "Capture: $OUT.png"
