#!/bin/bash
# Live TV playback failures: every AetherEngine error kind maps to a specific viewer message,
# and the controller shows it with Retry without changing the catch-up or music fallbacks.
# Needs the prepared engine checkout (xcodegen generate prepares it). No simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-livetv-failure-checks.XXXXXX)"
LIVE=iosApp/iosApp/LiveTV
ENGINE_KINDS=Packages/AetherEngine/Sources/AetherEngine/PlaybackErrorInfo.swift
if [[ ! -f $ENGINE_KINDS ]]; then
  echo "AetherEngine checkout missing: run xcodegen generate in iosApp first" >&2
  exit 1
fi
KINDS=()
while IFS= read -r kind; do KINDS+=("$kind"); done < <(
  sed -nE 's/.*static let ([A-Za-z0-9]+) = PlaybackErrorKind\(rawValue: "([A-Za-z0-9]+)"\).*/\2/p' "$ENGINE_KINDS" | sort -u
)
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_LIVETV_FAILURE_HOST_TESTS -parse-as-library -Onone \
  -o "$OUTPUT/livetv-failures" \
  iosApp/Tests/LiveTVPlaybackFailureHostChecks.swift \
  "$LIVE"/LiveTVModels.swift \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift \
  "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/AetherAudioSessionOwnership.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioModels.swift \
  iosApp/iosApp/Kyro/Radio/KyroIPTVMusicClassifier.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioPlaybackMachine.swift
"$OUTPUT/livetv-failures" "${KINDS[@]}"

# Start and channel-switch timing in the lifecycle journal (the real LiveTVStartupTrace).
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_LIVETV_STARTUP_TIMING_HOST_TESTS -parse-as-library -Onone \
  -o "$OUTPUT/livetv-startup-timing" \
  iosApp/Tests/LiveTVStartupTimingHostChecks.swift \
  "$LIVE"/LiveTV{Models,StartupDiagnostics}.swift \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift \
  "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/AetherAudioSessionOwnership.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioModels.swift \
  iosApp/iosApp/Kyro/Radio/KyroIPTVMusicClassifier.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioPlaybackMachine.swift
"$OUTPUT/livetv-startup-timing"
