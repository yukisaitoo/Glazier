#!/bin/bash
# Build, lint, check the docs and test. Run before every commit. Touches nothing outside the repo and shows no windows.
set -euo pipefail
cd "$(dirname "$0")/.."

# --disable-sandbox: SwiftPM sandboxes its own build steps, and that sandbox cannot nest
# inside an already sandboxed shell. The package has no plugins or remote dependencies.
echo "== build"
output=$(swift build --disable-sandbox 2>&1) || { echo "$output" | grep -vE "^(Failed frontend command|/.*/swift-frontend )" >&2; exit 1; }
echo "$output" | tail -3

# The app ships as a release build, and the code under #if DEBUG and its #else differ between the two.
# --scratch-path: with one build folder for both, each build after one of the other kind starts from nothing.
echo "== release build"
output=$(swift build -c release --disable-sandbox --scratch-path .build/shipped 2>&1) || { echo "$output" | grep -vE "^(Failed frontend command|/.*/swift-frontend )" >&2; exit 1; }
echo "$output" | tail -3

echo "== lint"
if command -v swiftlint >/dev/null; then
  swiftlint lint --strict --quiet
else
  echo "swiftlint not installed, skipping (brew install swiftlint)"
fi

echo "== docs"
scripts/check-docs.py

# Prints what failed and returns 1, or how many tests passed.
run_tests() {
  local output
  output=$(swift test --disable-sandbox "$@" 2>&1) || {
    echo "$output" | grep -vE "^(◇|✔|\[)|^Test (Case|Suite) .*(started|passed)" >&2
    return 1
  }
  # XCTest repeats its total for each suite and ends with the whole. Swift Testing has one total for each target.
  echo "$output" | awk '
    /Executed [0-9]+ tests?/ { whole = $2 }
    /^Test Suite .(Selected tests|All tests). passed/ { getline; xctest += $2 }
    /Test run with [0-9]+ tests?/ { for (i = 1; i < NF; i++) if ($i == "with") modern += $(i + 1) }
    END { print xctest + modern " tests passed" }'
}

echo "== test"
run_tests --skip '^ToolingTests\.'

# The probes, the preview and the offscreen renders are not in the shipped app, so a failure here only warns.
echo "== test the tooling"
run_tests --skip-build --filter '^ToolingTests\.' || TOOLING_FAILED=1

echo "== ok"
if [[ -n "${TOOLING_FAILED:-}" ]]; then
  echo "WARNING: a tooling test failed, see above. The app is not affected, but fix it: probes and renders may be wrong." >&2
fi
