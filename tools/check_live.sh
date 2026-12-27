#!/bin/bash
# check_live.sh [V]: does the public page offer version V (default: VERSION of app/App.swift)? Reads the number on the
# page AND the version of the app inside the downloaded DMG (MANTRA_MANIFEST download-always-latest.md, point 5).
# Exit 0 = both are V; 1 = one is not. MACRO_SITE and MACRO_TRIES are for the test (tests/test_release_page.py).
set -uo pipefail
cd "$(dirname "$0")/.."
V=${1:-$(sed -n 's/^let VERSION = \([0-9]*\)/\1/p' app/App.swift)}
SITE=${MACRO_SITE:-https://mantramacrorecorder.pages.dev}; TRIES=${MACRO_TRIES:-6}
T=$(mktemp -d); trap 'hdiutil detach -quiet "$T/mnt" 2>/dev/null; rm -rf "$T"' EXIT
for i in $(seq 1 "$TRIES"); do
  PAGE=$(curl -fsSL "$SITE/?t=$(date +%s)" | sed -n 's/.*id="app-version">\([0-9]*\)<.*/\1/p' | head -1)
  APPV=""; rm -f "$T/live.dmg"; mkdir -p "$T/mnt"
  # the plain address, exactly what the button gives a visitor
  if curl -fsSL -o "$T/live.dmg" "$SITE/download/MacroRecorder.dmg" &&
     hdiutil attach -quiet -nobrowse -readonly -mountpoint "$T/mnt" "$T/live.dmg"; then
    APPV=$(plutil -extract CFBundleShortVersionString raw "$T/mnt/Macro Recorder (Mantra).app/Contents/Info.plist" 2>/dev/null)
    hdiutil detach -quiet "$T/mnt"
  fi
  [ "$PAGE" = "$V" ] && [ "$APPV" = "$V" ] && { echo "live: page v$PAGE, downloaded app v$APPV: $SITE"; exit 0; }
  [ "$i" -lt "$TRIES" ] && sleep 10      # a fresh deploy takes a moment to arrive
done
echo "NOT CURRENT: wanted v$V, page says '${PAGE:-nothing}', downloaded app is '${APPV:-nothing}': $SITE" >&2
exit 1
