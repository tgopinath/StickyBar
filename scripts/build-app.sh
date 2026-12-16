#!/usr/bin/env bash
# Builds a Release StickyBar.app into ./build, plus a zip for sharing.
#   ./scripts/build-app.sh            build only
#   ./scripts/build-app.sh --install  build, then copy to /Applications and launch
# Signs with your "Apple Development" identity when the keychain has one (a free Apple ID is enough,
# no provisioning profile): that turns on the desktop widget, which shares data through a team-prefixed
# App Group. Otherwise it builds ad-hoc, without the widget. SIGN_ID=- forces ad-hoc.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${SIGN_ID:-}" ]]; then
  SIGN_ID=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: .*\)"/\1/p' | head -1)
  SIGN_ID="${SIGN_ID:--}"
fi
TEAM=""
if [[ "$SIGN_ID" != "-" ]]; then
  TEAM=$(security find-certificate -c "$SIGN_ID" -p | openssl x509 -noout -subject | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p')
fi
echo "Signing with: $SIGN_ID ${TEAM:+(team $TEAM)}"

xcodebuild \
  -project StickyBar.xcodeproj \
  -scheme StickyBar \
  -configuration Release \
  -derivedDataPath build/DerivedData \
  CODE_SIGN_IDENTITY="$SIGN_ID" \
  DEVELOPMENT_TEAM="$TEAM" \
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
for i in 1 2 3; do hdiutil create -volname StickyBar -srcfolder build/dmg -ov -format UDZO build/StickyBar.dmg >/dev/null && break; sleep 2; done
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
