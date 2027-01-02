#!/bin/sh
# v80: what /ax may write in security dialogs and permission questions (app/AXGuard.swift), fake dialogs only: no app, no screen
set -e
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -swift-version 5 -parse-as-library app/AXGuard.swift tests/AXGuardTests.swift -o build/axguard_tests
build/axguard_tests
