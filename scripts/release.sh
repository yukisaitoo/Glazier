#!/bin/bash
# Check, build and zip the app for a GitHub Release, at build/release/Glazier-<version>.zip. The version is
# CFBundleShortVersionString in Resources/Info.plist. Publishes nothing: it prints the commands that do.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
TAG="v${VERSION}"
APP="build/Glazier.app"
ZIP="build/release/Glazier-${VERSION}.zip"

# The GPL asks for the source of what is handed out, so the zip must match a commit that can be tagged.
if [[ -n "$(git status --porcelain)" ]]; then
  echo "There are uncommitted changes. Commit them first." >&2
  exit 1
fi
if git rev-parse -q --verify "refs/tags/${TAG}" >/dev/null && [[ "$(git rev-parse "${TAG}^{commit}")" != "$(git rev-parse HEAD)" ]]; then
  echo "${TAG} is already another commit. Raise CFBundleShortVersionString and CFBundleVersion in Resources/Info.plist." >&2
  exit 1
fi

scripts/check.sh
# The identity is fixed here, because a release signed any other way loses the permissions of everyone who updates.
# See docs/research/permissions.md "macOS remembers a grant by the app's signature, not its path".
CODESIGN_IDENTITY="Local Self-Signed" scripts/build.sh
codesign --verify --strict "${APP}"

mkdir -p "$(dirname "${ZIP}")"
rm -f "${ZIP}"
ditto -c -k --keepParent "${APP}" "${ZIP}"

echo ""
echo "Made ${ZIP}"
echo "To publish it:"
echo "  git tag ${TAG}    # unless it is there already"
echo "  git push origin HEAD ${TAG}"
echo "  gh release create ${TAG} ${ZIP} --verify-tag --title \"Glazier ${VERSION}\" --generate-notes"
