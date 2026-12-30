#!/bin/bash
# Build 166 Live TV host checks: catch-up listing statistics, the portrait timeline (ordering,
# grouping, eligibility), one-tap continuity, quality versions and switching, the real SQLite
# version lookup, popover and full-screen contracts, then archive playback through the real
# controller and session with a fake engine. Then the Build 165 Live TV chain as regressions.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-build166-livetv.XXXXXX)"
LIVE=iosApp/iosApp/LiveTV
# LiveTVModels.swift without the AetherEngine-bound playback controller and session (as Build 162).
awk '
  /^\/\/\/ Live TV playback policy over AetherEngine/ { skip = 1; found++ }
  /^\/\/\/ Auto-hiding player controls\./ { skip = 0; found++ }
  !skip { print }
  END { if (found != 2) { print "trim markers missing" > "/dev/stderr"; exit 1 } }
' "$LIVE/LiveTVModels.swift" > "$OUTPUT/LiveTVModels.swift"
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_LIVETV166_HOST_TESTS -D KYRO_CHANNEL_HOST_TESTS \
  -parse-as-library -Onone -o "$OUTPUT/build166livetv" \
  iosApp/Tests/KyroBuild166LiveTVHostChecks.swift \
  "$OUTPUT/LiveTVModels.swift" \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline,QualityVariants}.swift \
  "$LIVE"/LiveTV{ChannelCatalogStore,ChannelCatalogImporter,PlayerChromeLayout,EventChannel}.swift \
  "$LIVE"/XtreamJSONStreamScanner.swift \
  "$LIVE"/LiveTVChannelHealth.swift \
  "$LIVE"/Guide/LiveTVGuideLayout.swift \
  "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift
(cd iosApp && "$OUTPUT/build166livetv")
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_PLAYBACK166_HOST_TESTS -parse-as-library -Onone \
  -o "$OUTPUT/build166playback" \
  iosApp/Tests/KyroBuild166PlaybackHostChecks.swift \
  "$LIVE"/LiveTVModels.swift \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline,QualityVariants}.swift \
  "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/AetherAudioSessionOwnership.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioModels.swift \
  iosApp/iosApp/Kyro/Radio/KyroIPTVMusicClassifier.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioPlaybackMachine.swift
"$OUTPUT/build166playback"
if [[ ${1:-} == --behavior-only ]]; then exit 0; fi
bash scripts/run-build165-livetv-host-checks.sh
