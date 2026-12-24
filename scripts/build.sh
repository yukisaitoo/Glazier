#!/bin/bash
# Build, bundle and sign the app into build/.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="release"
APP="build/Glazier.app"
for arg in "$@"; do
  case "$arg" in
    --test)
      CONFIG="debug"
      APP="build/test/Glazier.app"
      ;;
    --help)
      echo "Usage: $0 [--test]"
      echo ""
      echo "Default: the app, an optimised build at build/Glazier.app."
      echo "--test: a copy of the app with the test tooling compiled in (the probes and the preview), at"
      echo "        build/test/Glazier.app. The scripts that need it build it and start it with a flag. It"
      echo "        is never installed and never started without one: it has the app's bundle ID, so it"
      echo "        shares the app's settings and permissions."
      echo ""
      echo "Environment:"
      echo "  CODESIGN_IDENTITY  Signing identity. Default: \"Local Self-Signed\" if it is in the"
      echo "                     keychain, otherwise '-' (ad-hoc)."
      exit 0
      ;;
    *)
      echo "Unknown option: $arg (try --help)" >&2
      exit 1
      ;;
  esac
done

# The app icon is compiled by actool, which ships with Xcode and not with the command line tools.
if ! xcrun --find actool >/dev/null 2>&1; then
  echo "actool not found. Building the app needs Xcode installed and selected with xcode-select." >&2
  exit 1
fi

CERT_NAME="Local Self-Signed"
if [[ -z "${CODESIGN_IDENTITY:-}" ]]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -Fq "\"${CERT_NAME}\""; then
    CODESIGN_IDENTITY="${CERT_NAME}"
  else
    CODESIGN_IDENTITY="-"
  fi
fi
# The test copy has the app's bundle ID. Signed another way than the app, macOS would take it for a different
# program under the same name when it reads or asks for a permission.
if [[ "${CONFIG}" == "debug" && "${CODESIGN_IDENTITY}" == "-" ]]; then
  echo "The test copy needs a signing certificate: see README.md. An ad-hoc signature is not enough." >&2
  exit 1
fi

# For scripts that build only what is out of date: ${APP}.built has the time the last complete build began. It appears
# once everything has worked, so a build that failed half-way, or a file saved during it, leads to another.
mkdir -p "$(dirname "${APP}")"
rm -f "${APP}.built"
touch "${APP}.built.new"

echo "Building (${CONFIG})..."
# --disable-sandbox and the release build's own folder: see scripts/check.sh.
FLAGS=(-c "${CONFIG}" --disable-sandbox)
[[ "${CONFIG}" == "debug" ]] || FLAGS+=(--scratch-path .build/shipped)
output=$(swift build "${FLAGS[@]}" 2>&1) || { echo "$output" | grep -vE "^(Failed frontend command|/.*/swift-frontend )" >&2; exit 1; }
echo "$output" | tail -3
BIN_PATH=$(swift build "${FLAGS[@]}" --show-bin-path)

# Start from an empty bundle so files from an older build cannot end up in this one.
rm -rf "${APP:?}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp "${BIN_PATH}/Glazier" "${APP}/Contents/MacOS/Glazier"
cp Resources/Info.plist "${APP}/Contents/Info.plist"
# Writes AppIcon.icns and Assets.car, the two files Info.plist's icon keys point at.
# See docs/research/ui-and-build.md "actool compiles an icon document straight into a bundle's resources".
xcrun actool Resources/AppIcon.icon --compile "${APP}/Contents/Resources" --app-icon AppIcon \
  --platform macosx --minimum-deployment-target 27.0 --output-partial-info-plist /dev/null >/dev/null
# How a running app tells the test copy from the app: OtherCopies in Sources/AppShell.
if [[ "${CONFIG}" == "debug" ]]; then
  /usr/libexec/PlistBuddy -c "Add :GlazierTestCopy bool true" "${APP}/Contents/Info.plist"
fi
# The MIT licences in NOTICES.md ask for their notice in every copy, so a built app carries both files.
cp LICENSE NOTICES.md "${APP}/Contents/Resources/"
/usr/libexec/PlistBuddy -c "Add :GitCommitHash string $(git describe --always --dirty --exclude '*' 2>/dev/null || echo unknown)" "${APP}/Contents/Info.plist"

# --options runtime: hardened runtime.
# --timestamp=none: an ad-hoc or self-signed identity cannot get an Apple timestamp, and asking for one fails.
codesign --force --options runtime --timestamp=none --sign "${CODESIGN_IDENTITY}" "${APP}"

# macOS remembers a permission grant by this "designated requirement". An ad-hoc signature makes it
# a hash of the binary, so every rebuild loses the grant. See docs/research/permissions.md.
echo "Signed with: ${CODESIGN_IDENTITY}"
codesign -d -r- "${APP}" 2>&1 | grep designated | sed 's/^/  /'
if [[ "${CODESIGN_IDENTITY}" == "-" ]]; then
  echo "  Ad-hoc signature: macOS will forget permission grants after each rebuild."
fi
mv "${APP}.built.new" "${APP}.built"
echo "Built ${APP}"
