#!/bin/bash
# Build, lint and test. Run before every commit. Touches nothing outside the repo and shows no windows.
set -euo pipefail
cd "$(dirname "$0")/.."

# --disable-sandbox: SwiftPM sandboxes its own build steps, and that sandbox cannot nest
# inside an already sandboxed shell. The package has no plugins or remote dependencies.
echo "== build"
swift build --disable-sandbox 2>&1 | tail -3

echo "== lint"
if command -v swiftlint >/dev/null; then
  swiftlint lint --strict --quiet
else
  echo "swiftlint not installed, skipping (brew install swiftlint)"
fi

echo "== test"
swift test --disable-sandbox 2>&1 | grep -vE "^(◇|↳|\[)" | tail -30

echo "== ok"
