#!/bin/bash
# Live TV channel search ordering: the network before its event feeds, explicit "+" queries,
# provider prefixes, quality, favorites, guide evidence and ranking latency. Then the same
# ranking over the real SQLite catalog (100,000 channels): candidates, paging and filters.
# No simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-channel-relevance-checks.XXXXXX)"
LIVE=iosApp/iosApp/LiveTV
xcrun swiftc -O -D KYRO_CHANNEL_RELEVANCE_HOST_TESTS -parse-as-library -o "$OUTPUT/channel-relevance" \
  iosApp/Tests/LiveTVChannelRelevanceHostChecks.swift \
  "$LIVE/LiveTVChannelRelevance.swift"
"$OUTPUT/channel-relevance"

# LiveTVModels.swift without the AetherEngine-bound playback controller and session (as Build 166).
awk '
  /^\/\/\/ Live TV playback policy over AetherEngine/ { skip = 1; found++ }
  /^\/\/\/ Auto-hiding player controls\./ { skip = 0; found++ }
  !skip { print }
  END { if (found != 2) { print "trim markers missing" > "/dev/stderr"; exit 1 } }
' "$LIVE/LiveTVModels.swift" > "$OUTPUT/LiveTVModels.swift"
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_CHANNEL_RANKING_STORE_TESTS -D KYRO_CHANNEL_HOST_TESTS \
  -parse-as-library -O -o "$OUTPUT/channel-ranking-store" \
  iosApp/Tests/LiveTVChannelSearchRankingStoreChecks.swift \
  "$OUTPUT/LiveTVModels.swift" \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline,QualityVariants}.swift \
  "$LIVE"/LiveTV{ChannelCatalogStore,ChannelCatalogImporter,PlayerChromeLayout,EventChannel,ChannelRelevance}.swift \
  "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift
"$OUTPUT/channel-ranking-store"
