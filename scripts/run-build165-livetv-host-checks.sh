#!/bin/bash
# Build 165 Live TV host checks: catch-up capability parsing and storage (real SQLite catalog),
# panel time zones and DST, archive URL construction, availability rules, the programme timeline,
# the overlay's programme line, archive playback and Start Over / Return to Live policy. Then the
# Build 165 Search agent's suite (which runs 164 → 163 → 162 → 161 → 146) as regressions.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-build165-livetv.XXXXXX)"
LIVE=iosApp/iosApp/LiveTV
# LiveTVModels.swift without the AetherEngine-bound playback controller and session (as Build 162).
awk '
  /^\/\/\/ Live TV playback policy over AetherEngine/ { skip = 1; found++ }
  /^\/\/\/ Auto-hiding player controls\./ { skip = 0; found++ }
  !skip { print }
  END { if (found != 2) { print "trim markers missing" > "/dev/stderr"; exit 1 } }
' "$LIVE/LiveTVModels.swift" > "$OUTPUT/LiveTVModels.swift"
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_LIVETV165_HOST_TESTS -D KYRO_CHANNEL_HOST_TESTS \
  -parse-as-library -Onone -o "$OUTPUT/build165livetv" \
  iosApp/Tests/KyroBuild165LiveTVHostChecks.swift \
  "$OUTPUT/LiveTVModels.swift" \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift \
  "$LIVE"/LiveTV{ChannelCatalogStore,ChannelCatalogImporter,PlayerChromeLayout,EventChannel}.swift \
  "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift
(cd iosApp && "$OUTPUT/build165livetv")
# Archive playback through the full playback controller and session (engine faked, as Build 129).
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_PLAYBACK165_HOST_TESTS -parse-as-library -Onone \
  -o "$OUTPUT/build165playback" \
  iosApp/Tests/KyroBuild165PlaybackHostChecks.swift \
  "$LIVE"/LiveTVModels.swift \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift \
  "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/AetherAudioSessionOwnership.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioModels.swift \
  iosApp/iosApp/Kyro/Radio/KyroIPTVMusicClassifier.swift \
  iosApp/iosApp/Kyro/Radio/KyroRadioPlaybackMachine.swift
"$OUTPUT/build165playback"
if [[ ${1:-} == --behavior-only ]]; then exit 0; fi
bash scripts/run-build165-host-checks.sh
