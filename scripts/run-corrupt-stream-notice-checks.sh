#!/bin/bash
# Sustained concealed-damage notice: rate threshold, consecutive samples,
# playhead motion, live exclusion, and once per load. No simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
output="$(mktemp -d /private/tmp/kyro-corrupt-stream-checks.XXXXXX)"
xcrun swiftc -D KYRO_CORRUPT_STREAM_HOST_TESTS -parse-as-library -o "$output/corrupt-stream-notice" \
  iosApp/iosApp/Screens/Player/CorruptStreamNotice.swift \
  iosApp/Tests/CorruptStreamNoticeHostChecks.swift
"$output/corrupt-stream-notice"

xcrun swiftc -D KYRO_DAMAGE_RATE_HOST_TESTS -parse-as-library -o "$output/damage-rate" \
  Packages/AetherEngine/Sources/AetherEngine/Diagnostics/DamageEventRate.swift \
  scripts/damage-event-rate-host-checks.swift
"$output/damage-rate"
rm -rf "$output"
