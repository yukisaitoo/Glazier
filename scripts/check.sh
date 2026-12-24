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

echo "== test"
output=$(swift test --disable-sandbox 2>&1) || {
  echo "$output" | grep -vE "^(◇|✔|\[)|^Test (Case|Suite) .*(started|passed)" >&2
  exit 1
}
echo "$output" | grep -vE "^(◇|↳|\[)" | tail -30

echo "== ok"
