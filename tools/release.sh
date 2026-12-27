#!/bin/bash
# release.sh ["notes"]: THE release step, one command, run after the tests are green. It takes the app build.sh made
# (also with --no-publish): DMG, public page, live check, GitHub release vN marked Latest with app.zip. So the page
# can no longer stay behind a release (it did: versions 34 to 70 were built without publishing it).
set -euo pipefail
cd "$(dirname "$0")/.."
V=$(sed -n 's/^let VERSION = \([0-9]*\)/\1/p' app/App.swift)
NAME="Macro Recorder (Mantra)"
BUILT=$(plutil -extract CFBundleShortVersionString raw "build/$NAME.app/Contents/Info.plist" 2>/dev/null || true)
[ "$BUILT" = "$V" ] || { echo "build/$NAME.app is '${BUILT:-missing}', the source says $V: run ./build.sh --no-publish first"; exit 1; }
git fetch -q origin
[ -z "$(git status --porcelain -- app build.sh docs icon)" ] && [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] ||
  { echo "commit and push main first: the release must be the pushed source"; exit 1; }
NOTES=${1:-$(git log -1 --format=%s | sed 's/ *\[skip ci\]//')}
tools/make_dmg.sh
tools/deploy_site.sh      # publishes the page; its last line is tools/check_live.sh
rm -f build/app.zip; (cd build && ditto -c -k --keepParent "$NAME.app" app.zip)
if gh release view "v$V" >/dev/null 2>&1; then gh release upload "v$V" build/app.zip --clobber; gh release edit "v$V" --latest >/dev/null
else gh release create "v$V" build/app.zip --target "$(git rev-parse HEAD)" --latest --title "$NAME v$V" --notes "$NOTES"; fi
tools/check_live.sh "$V"
