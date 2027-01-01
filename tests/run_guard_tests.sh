#!/bin/sh
# v79: which held keys are pressed again (app/GuardRules.swift), fake keys only: no app, no screen
set -e
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -swift-version 5 -parse-as-library app/GuardRules.swift tests/GuardRulesTests.swift -o build/guard_tests
build/guard_tests
