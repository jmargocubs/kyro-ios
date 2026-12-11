#!/bin/bash
# Kyro X iOS Build 14 (playback reliability): unrequested pauses and their bounded recovery,
# interruptions, buffering versus pause, stale callbacks, rapid switching, network recovery, archive
# seeking (repeated, alternating, refused, unconfirmed, delayed, paused, cancelled), the removed
# buffering overlay and the redacted diagnostics report, through the real controller, session and
# seek coordinator with a fake engine and a stepped clock. No simulator. Pass --build14-only to skip
# the older Live TV chains; --profile runs the optimized fake-engine timing harness.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-build14-checks.XXXXXX)"
LIVE=iosApp/iosApp/LiveTV
MODE=-Onone
if [[ ${1:-} == --profile ]]; then MODE=-O; fi
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_BUILD14_PLAYBACK_HOST_TESTS -D KYRO_ARCHIVE_INPUT_HOST_TESTS -parse-as-library "$MODE" \
  -o "$OUTPUT/build14playback" \
  iosApp/Tests/LiveTVBuild14PlaybackHostChecks.swift \
  "$LIVE"/LiveTVModels.swift \
  "$LIVE"/LiveTVInlinePlayerChrome.swift \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift \
  "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/AetherAudioSessionOwnership.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioModels.swift \
  iosApp/iosApp/Kyro/Radio/KyroIPTVMusicClassifier.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioPlaybackMachine.swift
if [[ ${1:-} == --profile ]]; then
  "$OUTPUT/build14playback" --profile
  exit 0
fi
"$OUTPUT/build14playback"
if [[ ${1:-} == --build14-only ]]; then exit 0; fi
bash scripts/run-build12-livetv-host-checks.sh
