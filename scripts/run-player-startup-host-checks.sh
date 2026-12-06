#!/bin/bash
# Video player startup recovery: an injected engine failure must surface as a
# retryable error, never a crash, and must not retry behind the viewer's back.
# The XCTest case in the same file runs only in the SiloTests target.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-player-startup-checks.XXXXXX)"
xcrun swiftc -D KYRO_PLAYER_STARTUP_HOST_TESTS -parse-as-library -o "$OUTPUT/player-startup" \
  iosApp/Tests/PlayerStartupTests.swift \
  iosApp/iosApp/Screens/Player/iOS/PlayerStartup.swift
"$OUTPUT/player-startup"
