#!/usr/bin/env bash
# Builds a Release StickyBar.app into ./build, plus a zip for sharing.
#   ./scripts/build-app.sh            build only
#   ./scripts/build-app.sh --install  build, then copy to /Applications and launch
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild \
  -project StickyBar.xcodeproj \
  -scheme StickyBar \
  -configuration Release \
  -derivedDataPath build/DerivedData \
  CODE_SIGN_IDENTITY="-" \
  CURRENT_PROJECT_VERSION="$(date +%Y%m%d%H%M)" \
  build | grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" || true

APP=build/DerivedData/Build/Products/Release/StickyBar.app
[ -d "$APP" ] || { echo "Build failed"; exit 1; }

rm -rf build/StickyBar.app build/StickyBar.zip
cp -R "$APP" build/StickyBar.app
ditto -c -k --keepParent build/StickyBar.app build/StickyBar.zip

# Drag-to-install disk image: the app next to an Applications shortcut.
rm -rf build/dmg build/StickyBar.dmg
mkdir -p build/dmg
cp -R build/StickyBar.app build/dmg/
ln -s /Applications build/dmg/Applications
hdiutil create -volname StickyBar -srcfolder build/dmg -ov -format UDZO build/StickyBar.dmg >/dev/null
rm -rf build/dmg

echo "Built: $(pwd)/build/StickyBar.app"
echo "Zip:   $(pwd)/build/StickyBar.zip"
echo "DMG:   $(pwd)/build/StickyBar.dmg"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x StickyBar 2>/dev/null || true
  rm -rf /Applications/StickyBar.app
  cp -R build/StickyBar.app /Applications/
  open /Applications/StickyBar.app
  echo "Installed to /Applications and launched."
fi
