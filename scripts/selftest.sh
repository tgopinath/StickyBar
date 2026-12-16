#!/bin/zsh
# Checks folder sync (merging, conflicts, deletions, three-way sharing), voice clips in sync files and the
# widget file, without touching your notes. Run: scripts/selftest.sh
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d)
swiftc -parse-as-library -swift-version 5 -target "$(uname -m)-apple-macos14.0" \
  StickyBar/Models/NoteParts.swift StickyBar/Services/SyncMerge.swift Shared/StickyWidgetData.swift \
  scripts/selftest.swift -o "$T/t"
set +e; "$T/t"; code=$?; set -e
# Then the app's own sync plumbing, compiled with the whole app (minus its entry point) and an in-memory store.
APPSRC=(${(f)"$(find StickyBar -name '*.swift' ! -name StickyBarApp.swift)"})
swiftc -parse-as-library -swift-version 5 -target "$(uname -m)-apple-macos14.0" -D APP_TESTS \
  "${APPSRC[@]}" Shared/StickyWidgetData.swift scripts/apptest.swift scripts/selftest.swift -o "$T/a"
mkdir -p "$T/home"
# A throwaway home folder, so the app's settings (sync folder, device id) never touch yours.
set +e; HOME="$T/home" CFFIXED_USER_HOME="$T/home" "$T/a"; acode=$?; set -e
(( code == 0 && acode == 0 )) && code=0 || code=1
rm -rf "$T"
exit $code
