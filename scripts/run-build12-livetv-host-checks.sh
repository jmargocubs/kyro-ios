#!/bin/bash
# Kyro X iOS Build 12 (Live TV performance): per-load timing, rapid switching and archive seeks
# through the real controller and session with a fake engine, then the existing Live TV failure,
# startup-timing and Build 166 playback chains. Needs the prepared engine checkout (xcodegen
# generate prepares it). No simulator. Pass --build12-only to skip the older chains.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-build12-checks.XXXXXX)"
LIVE=iosApp/iosApp/LiveTV
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_BUILD12_PLAYBACK_HOST_TESTS -parse-as-library -Onone \
  -o "$OUTPUT/build12playback" \
  iosApp/Tests/LiveTVBuild12PlaybackHostChecks.swift \
  "$LIVE"/LiveTVModels.swift \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift \
  "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/AetherAudioSessionOwnership.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioModels.swift \
  iosApp/iosApp/Kyro/Radio/KyroIPTVMusicClassifier.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioPlaybackMachine.swift
"$OUTPUT/build12playback"
python3 -I scripts/livetv-journal-benchmark.py --self-test
if [[ ${1:-} == --build12-only ]]; then exit 0; fi
bash scripts/run-livetv-failure-host-checks.sh
bash scripts/run-build166-livetv-host-checks.sh
