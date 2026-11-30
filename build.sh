#!/bin/zsh
# Builds Halo, installs it to /Applications, and launches it.
#
# Usage: ./build.sh               build + install + launch
#        ./build.sh --no-install  build only (into ./build)
set -euo pipefail
cd "$(dirname "$0")"

INSTALL=1
[[ "${1:-}" == "--no-install" ]] && INSTALL=0

# 1. Make sure the Swift compiler is available.
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "The Xcode Command Line Tools are required. Installing them now..."
  echo "Re-run ./build.sh after the installer finishes."
  xcode-select --install || true
  exit 1
fi

# 2. Make sure the local signing certificate exists (one-time setup per Mac),
#    so macOS keeps the Accessibility permission across rebuilds.
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  if ! security find-identity -v -p codesigning | grep -q "Halo Local Signing"; then
    zsh tools/make-signing-cert.sh || true
  fi
  if security find-identity -v -p codesigning | grep -q "Halo Local Signing"; then
    SIGN_IDENTITY="Halo Local Signing"
  else
    SIGN_IDENTITY="-"
    echo "Note: signing certificate not available; using ad-hoc signing."
    echo "      (You'll need to re-enable Accessibility after each rebuild.)"
  fi
fi

# 3. Build the app bundle.
APP="build/Halo.app"
echo "Building Halo..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

xcrun swiftc -O -swift-version 5 \
  -target "$(uname -m)-apple-macos13.0" \
  -framework Cocoa -framework ApplicationServices -framework ServiceManagement \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/Halo"

cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP"
echo "Built: $APP"

[[ $INSTALL == 0 ]] && exit 0

# 4. Install and launch. Falls back to ~/Applications if /Applications isn't writable.
DEST="/Applications"
[[ -w "$DEST" ]] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }

pkill -x Halo 2>/dev/null && sleep 0.5 || true
rm -rf "$DEST/Halo.app"
cp -R "$APP" "$DEST/"
echo "Installed: $DEST/Halo.app"
open "$DEST/Halo.app"

cat <<'EOF'

Halo is running — look for the dashed-square icon in your menu bar.
First time on this Mac? Turn on Halo in:
  System Settings → Privacy & Security → Accessibility
EOF
