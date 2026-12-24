#!/bin/bash
# Print which permissions the app holds. With --request, macOS also shows its permission prompts.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/probe.sh
build_test_copy
new_result permissions
run_probe permissions "$@"
show_result
