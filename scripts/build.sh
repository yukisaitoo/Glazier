#!/bin/bash
# Build, bundle and sign the app into build/.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="debug"
APP_NAME="Glazier Dev"
BUNDLE_ID="com.yukisaitoo.Glazier.dev"
for arg in "$@"; do
  case "$arg" in
    --release)
      CONFIG="release"
      APP_NAME="Glazier"
      BUNDLE_ID="com.yukisaitoo.Glazier"
      ;;
    --help)
      echo "Usage: $0 [--release]"
      echo ""
      echo "Default: a dev build at build/Glazier Dev.app with its own bundle ID, so its settings"
      echo "and permission grants are separate from a release build."
      echo "--release: an optimised build at build/Glazier.app."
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

echo "Building (${CONFIG})..."
# --disable-sandbox: see scripts/check.sh.
swift build -c "${CONFIG}" --disable-sandbox 2>&1 | tail -3
BIN_PATH=$(swift build -c "${CONFIG}" --disable-sandbox --show-bin-path)

APP="build/${APP_NAME}.app"
# Start from an empty bundle so files from an older build cannot end up in this one.
rm -rf "${APP:?}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp "${BIN_PATH}/Glazier" "${APP}/Contents/MacOS/Glazier"
cp Resources/Info.plist "${APP}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ${BUNDLE_ID}" "${APP}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName ${APP_NAME}" "${APP}/Contents/Info.plist"
# Writes AppIcon.icns and Assets.car, the two files Info.plist's icon keys point at.
# See docs/research/app-icon.md "actool compiles an icon document straight into a bundle's resources".
xcrun actool Resources/AppIcon.icon --compile "${APP}/Contents/Resources" --app-icon AppIcon \
  --platform macosx --minimum-deployment-target 27.0 --output-partial-info-plist /dev/null >/dev/null
# The MIT licences in NOTICES.md ask for their notice in every copy, so a built app carries both files.
cp LICENSE NOTICES.md "${APP}/Contents/Resources/"
/usr/libexec/PlistBuddy -c "Add :GitCommitHash string $(git rev-parse --short HEAD 2>/dev/null || echo unknown)" "${APP}/Contents/Info.plist"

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
echo "Built ${APP}"
