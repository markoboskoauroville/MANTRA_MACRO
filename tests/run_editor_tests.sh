#!/bin/sh
# v61: the '!' marks and the Tab corrections (app/SyntaxFix.swift) with the app's own parser; no window, no key, no click.
# The app without its @main becomes a module once (only changed files are compiled again), the tests link to it.
# Every macro stored on this Mac is read too: marks on them are listed, not failed (a mark there is a real fault of that macro).
set -e
cd "$(dirname "$0")/.."
B=build/t; mkdir -p $B
sed 's/^@main struct Main/struct Main/' app/App.swift > $B/App.swift.new
cmp -s $B/App.swift.new $B/App.swift || mv $B/App.swift.new $B/App.swift
SRC="$B/App.swift $(ls app/*.swift | grep -v '/App.swift')"
python3 - $SRC > $B/map.json <<'PY'
import json, sys, os
m = {"": {"swift-dependencies": "build/t/all.swiftdeps"}}
for f in sys.argv[1:]:
    b = "build/t/" + os.path.basename(f)[:-6]
    m[f] = {"object": b + ".o", "swift-dependencies": b + ".swiftdeps", "swiftmodule": b + "~partial.swiftmodule", "dependencies": b + ".d"}
print(json.dumps(m))
PY
swiftc -swift-version 5 -parse-as-library -enable-testing -incremental -j8 -module-name MacroApp -emit-module -emit-module-path $B/MacroApp.swiftmodule \
  -output-file-map $B/map.json -c $SRC > $B/build.log 2>&1 || { grep error: $B/build.log; exit 1; }
OBJ=$(for f in $SRC; do echo $B/$(basename $f .swift).o; done)
for T in ${TESTS:-EditorTests EditorWindowTests HistoryTests LibraryTests ScreensTests}; do
  [ -f tests/$T.swift ] || continue
  ( swiftc -swift-version 5 -parse-as-library -I $B tests/$T.swift $OBJ -o $B/$T > $B/$T.log 2>&1 || { grep error: $B/$T.log; exit 1; } ) &
  P="$P $!"
done
for p in $P; do wait $p; done
[ -n "$NO_RUN" ] && exit 0
for T in ${TESTS:-EditorTests EditorWindowTests HistoryTests LibraryTests ScreensTests}; do [ -f tests/$T.swift ] || continue
  [ $T != EditorTests ] && H=$PWD/$B/editor-test-home && rm -rf "$H" && mkdir -p "$H" && export CFFIXED_USER_HOME="$H"
  $B/$T ~/.mantra_macro/macros/*.ahk
done

