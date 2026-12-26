#!/bin/zsh
set -eu
cd "${0:A:h}/.."
BUILD="$(mktemp -d "${TMPDIR:-/tmp}/OuterScreenCheck.XXXXXXXX")"
trap 'rm -rf -- "$BUILD"' EXIT
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 Display.swift DDC.swift Keys.swift Policy.swift Tests/PolicyTests.swift -o "$BUILD/PolicyTests"
"$BUILD/PolicyTests"
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 Display.swift Tests/main.swift -o "$BUILD/Check"
"$BUILD/Check"
if [[ "${1:-}" == "--exercise" ]]; then
    result=0
    OUTERSCREEN_EXERCISE_MARKER="$BUILD/armed" "$BUILD/Check" --exercise || result=$?
    if [[ -e "$BUILD/armed" ]]; then
        sleep 1
        "$BUILD/Check" --safety
    fi
    exit "$result"
fi
