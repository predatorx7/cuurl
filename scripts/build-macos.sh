#!/usr/bin/env bash
# Builds a distributable macOS bundle for cuUrl.
#
# Outputs:
#   dist/cuUrl.app                       — the app bundle (ad-hoc signed)
#   dist/cuUrl-<version>.dmg             — a compressed disk image with an
#                                          /Applications drag-target
#
# Requirements:
#   - macOS host
#   - Flutter SDK on $PATH
#
# The ad-hoc signature only satisfies Gatekeeper on the build machine. To
# distribute to other users without "unidentified developer" prompts you'll
# want a Developer ID (set CODESIGN_IDENTITY before invoking) and Apple
# notarization; both are out of scope here.

set -euo pipefail

if [[ "${OSTYPE:-}" != darwin* ]]; then
  echo "error: this script must be run on macOS" >&2
  exit 1
fi

cd "$(dirname "$0")/.."

APP_NAME="cuUrl"
DIST_DIR="dist"
VERSION=$(awk '/^version:/ { print $2 }' pubspec.yaml | cut -d'+' -f1)
BUILD_PRODUCT="build/macos/Build/Products/Release/${APP_NAME}.app"
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"  # defaults to ad-hoc

if ! command -v flutter >/dev/null 2>&1; then
  echo "error: flutter not on PATH" >&2
  exit 1
fi

mkdir -p "$DIST_DIR"

echo "==> flutter pub get"
flutter pub get >/dev/null

echo "==> flutter build macos --release"
flutter build macos --release

if [[ ! -d "$BUILD_PRODUCT" ]]; then
  echo "error: build finished but $BUILD_PRODUCT is missing" >&2
  exit 1
fi

echo "==> Staging ${APP_NAME}.app into ${DIST_DIR}/"
rm -rf "${DIST_DIR}/${APP_NAME}.app"
cp -R "$BUILD_PRODUCT" "${DIST_DIR}/${APP_NAME}.app"

if [[ "$CODESIGN_IDENTITY" == "-" ]]; then
  echo "==> Ad-hoc signing (override with CODESIGN_IDENTITY='Developer ID Application: …')"
else
  echo "==> Signing with identity: $CODESIGN_IDENTITY"
fi
codesign --force --deep --sign "$CODESIGN_IDENTITY" "${DIST_DIR}/${APP_NAME}.app"

DMG_PATH="${DIST_DIR}/${APP_NAME}-${VERSION}.dmg"
rm -f "$DMG_PATH"

echo "==> Building DMG: $DMG_PATH"
STAGE_DIR=$(mktemp -d)
trap 'rm -rf "$STAGE_DIR"' EXIT
cp -R "${DIST_DIR}/${APP_NAME}.app" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
  -volname "${APP_NAME} ${VERSION}" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

echo ""
echo "Done."
echo "  app : ${DIST_DIR}/${APP_NAME}.app"
echo "  dmg : $DMG_PATH"
