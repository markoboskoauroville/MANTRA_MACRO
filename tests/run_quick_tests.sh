#!/bin/sh
# v59: the 16 quick keys (app/QuickKeys.swift), no app, no screen
set -e
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -O -swift-version 5 -parse-as-library app/QuickKeys.swift tests/QuickKeysTests.swift -o build/quick_tests
build/quick_tests
