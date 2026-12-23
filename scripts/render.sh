#!/bin/bash
# Write every offscreen UI render as a PNG into a folder, for visual review. Shows no windows.
# With GLAZIER_RENDER_CONTRAST=1 in the environment, the settings pages and onboarding are drawn with increased contrast.
set -euo pipefail
if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <output folder>" >&2
  exit 1
fi
mkdir -p "$1"
OUT="$(cd "$1" && pwd)"
cd "$(dirname "$0")/.."

if ! GLAZIER_RENDER_DIR="$OUT" swift test --disable-sandbox --filter RenderGallery 2>&1 | { grep -E "✔|✘|error" || true; }; then
  echo "The render tests failed. Pictures in $OUT may be from an earlier run." >&2
  exit 1
fi
echo "Renders in $OUT:"
ls "$OUT"
