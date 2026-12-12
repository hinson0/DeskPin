#!/bin/zsh
# Build DeskPin.app — a self-contained Chinese macOS menu bar app bundle.
#
#   ./build-app.sh            build DeskPin.app locally, signed with deskpin-dev
#   ./build-app.sh install    copy DeskPin.app to /Applications and relaunch
#   ./build-app.sh release    build universal binary and zip to dist/DeskPin-v<version>.zip
#
set -eu
cd "$(dirname "$0")"

APP="DeskPin.app"
CONTENTS="$APP/Contents"
INSTALL_DIR="/Applications"
DEV_SIGNING_NAME="deskpin-dev"

MODE="${1:-}"
case "$MODE" in
  ""|install|release) ;;
  *)
    echo "Usage: ./build-app.sh [install|release]" >&2
    exit 2
    ;;
esac

has_identity() {
  security find-identity -v -p codesigning 2>/dev/null | grep -Fq "\"$1\""
}

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)"
DIST_DIR="dist"
ZIP="$DIST_DIR/DeskPin-v$VERSION.zip"

echo "→ Building release binary…"
SWIFT_BUILD_ARGUMENTS=(-c release)
if [[ "$MODE" == "release" ]]; then
  SWIFT_BUILD_ARGUMENTS+=(--arch arm64 --arch x86_64)
fi
if [[ "${DESKPIN_DISABLE_SWIFTPM_SANDBOX:-0}" == "1" ]]; then
  SWIFT_BUILD_ARGUMENTS+=(--disable-sandbox)
fi
swift build "${SWIFT_BUILD_ARGUMENTS[@]}"
BIN_DIR="$(swift build "${SWIFT_BUILD_ARGUMENTS[@]}" --show-bin-path)"
BINARY="$BIN_DIR/DeskPin"

echo "→ Assembling $APP…"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS"
cp "$BINARY" "$CONTENTS/MacOS/DeskPin"
cp "Info.plist" "$CONTENTS/Info.plist"
mkdir -p "$CONTENTS/Resources"
cp assets/AppIcon.icns assets/MenuBarIcon.png assets/MenuBarIcon@2x.png "$CONTENTS/Resources/"

if has_identity "$DEV_SIGNING_NAME"; then
  echo "→ Signing with stable local identity: $DEV_SIGNING_NAME"
  codesign --force --options runtime \
    --entitlements DeskPin.entitlements \
    --sign "$DEV_SIGNING_NAME" "$APP"
else
  echo ""
  echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
  echo "WARNING: '$DEV_SIGNING_NAME' is absent; using an ad-hoc signature."
  echo "macOS may require Accessibility approval again after updates/rebuilds."
  echo "Run ./make-dev-cert.sh once for a stable local TCC identity."
  echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
  echo ""
  codesign --force --entitlements DeskPin.entitlements \
    --sign - "$APP"
fi

codesign --verify --deep --strict "$APP"
echo "✓ Built $(pwd)/$APP"

if [[ "$MODE" == "release" ]]; then
  mkdir -p "$DIST_DIR"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"

  echo "✓ Release artifact: $(pwd)/$ZIP"
  echo "  Version:  v$VERSION"
  echo "  Archs:    $(lipo -archs "$CONTENTS/MacOS/DeskPin")"
  echo "  SHA-256:  $(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
elif [[ "$MODE" == "install" ]]; then
  echo "→ Installing to $INSTALL_DIR and relaunching…"
  if pgrep -x DeskPin >/dev/null 2>&1; then
    pkill -x DeskPin 2>/dev/null || true
    for _ in {1..25}; do
      pgrep -x DeskPin >/dev/null 2>&1 || break
      sleep 0.1
    done
  fi
  STAGE_APP="$INSTALL_DIR/.DeskPin.app.staging"
  rm -rf "$STAGE_APP"
  ditto "$APP" "$STAGE_APP"
  rm -rf "$INSTALL_DIR/$APP"
  mv "$STAGE_APP" "$INSTALL_DIR/$APP"
  open "$INSTALL_DIR/$APP"
  echo "✓ Installed $INSTALL_DIR/$APP and relaunched"
else
  echo "  Run it:   open $APP"
  echo "  Install:  ./build-app.sh install"
  echo "  Release:  ./build-app.sh release"
fi
echo "  恢复布局:  ⌃⌥⌘R"
echo "  合并保存:  ⌃⌥⌘S"
