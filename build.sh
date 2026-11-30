#!/bin/zsh
# Builds "Halo.app" into ./build
# Usage: ./build.sh            (build only)
#        ./build.sh install    (build and copy to /Applications)
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Halo.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 \
  -target "$(uname -m)-apple-macos13.0" \
  -framework Cocoa -framework ApplicationServices -framework ServiceManagement \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/Halo"

cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Sign with the local "Halo Local Signing" certificate if it exists, so macOS
# keeps the Accessibility permission across rebuilds. Falls back to ad-hoc.
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  if security find-identity -v -p codesigning | grep -q "Halo Local Signing"; then
    SIGN_IDENTITY="Halo Local Signing"
  else
    SIGN_IDENTITY="-"
    echo "Note: 'Halo Local Signing' certificate not found; using ad-hoc signing."
  fi
fi
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP"

echo "Built: $APP"

if [[ "${1:-}" == "install" ]]; then
  pkill -x Halo 2>/dev/null || true
  rm -rf "/Applications/Halo.app"
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/Halo.app"
  open "/Applications/Halo.app"
fi
