#!/bin/bash
# Render every Icon Composer document in a folder to PNGs under build/icon, as macOS draws it, for visual review.
# For the app icon: scripts/icon.sh Resources
# Shows no windows. Needs Xcode: the renderer ships inside its Icon Composer app.
set -euo pipefail
if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <folder holding .icon documents>" >&2
  exit 1
fi
cd "$(dirname "$0")/.."
ICTOOL="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
if [[ ! -x "${ICTOOL}" ]]; then
  echo "ictool not found. Install Xcode and select it with xcode-select." >&2
  exit 1
fi
mkdir -p build/icon
for document in "$1"/*.icon; do
  name="$(basename "${document}" .icon)"
  for rendition in Default Dark; do
    "${ICTOOL}" "${document}" --export-image --output-file "build/icon/${name}-${rendition}.png" \
      --platform macOS --rendition "${rendition}" --width 256 --height 256 --scale 2 >/dev/null
  done
done
echo "Renders in build/icon:"
ls build/icon
