#!/bin/bash
# Final Rooms performance pass: cover artwork reduction and Home's refresh timing.
# Runs on the Mac without a simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-rooms-performance.XXXXXX)"
xcrun swiftc -O -D KYRO_ROOMS_PERFORMANCE_HOST_TESTS -parse-as-library -o "$OUTPUT/checks" \
  iosApp/Tests/KyroRoomsPerformanceHostChecks.swift \
  iosApp/Tests/KyroSnapshotHydrationHostFixture.swift \
  iosApp/iosApp/Components/Images/CoverArtworkReducer.swift \
  iosApp/iosApp/Networking/ResponseSnapshotStore.swift \
  iosApp/iosApp/Screens/Home/HomeForegroundRefreshPolicy.swift
if [[ ${1:-} == --hydration ]]; then
  "$OUTPUT/checks" --hydration "$OUTPUT"
else
  "$OUTPUT/checks" "$@"
fi
