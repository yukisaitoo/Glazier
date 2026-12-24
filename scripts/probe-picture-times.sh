#!/bin/bash
# Live check (tier T4): the test copy of the app starts window tracking, asks for fresh pictures of each app's
# windows the way a Dock preview does as it opens, three times over, and writes how long each picture took to land
# and which never did. It shows nothing and moves nothing. macOS shows its recording indicator meanwhile.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
new_result picture-times
run_probe picture-times
show_result
