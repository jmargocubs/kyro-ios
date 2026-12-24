#!/bin/bash
# Sports Hub broadcast ranking: event accuracy before quality, dedicated feeds before affiliates,
# listed vs measured quality, passive reliability, preferences, duplicates and remembered picks.
# The same checks and ranking file run on kyro/ios and kyro/tvos; their digests must match.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-sports-ranking.XXXXXX)"
MODE=-Onone
LIVE=iosApp/iosApp/LiveTV
SPORTS=iosApp/iosApp/Kyro/Sports
INDEX="$SPORTS/Matching/KyroSportsChannelIndex.swift"
RUN_ARGS=()
SQLITE_SOURCES=()
case ${1:-} in
  ''|--behavior-only) ;;
  --benchmark) MODE=-O; RUN_ARGS+=(--benchmark) ;;
  --baseline)
    MODE=-O; RUN_ARGS+=(--benchmark --baseline)
    # Compile the old index with the same fixtures, matcher, flags and workload.
    git show "kyro-ios-v1.0.166-build21-dev:$INDEX" > "$OUTPUT/KyroSportsChannelIndex.swift"
    INDEX="$OUTPUT/KyroSportsChannelIndex.swift"
    ;;
  --sqlite|--sqlite-baseline|--sqlite-name|--sqlite-category|--sqlite-resource|--sqlite-intelligence)
    MODE=-O; RUN_ARGS+=("$1" "$OUTPUT")
    STORE="$LIVE/LiveTVChannelCatalogStore.swift"
    if [[ $1 == --sqlite-baseline ]]; then
      git show "kyro-ios-v1.0.166-build21-dev:$STORE" > "$OUTPUT/LiveTVChannelCatalogStore.swift"
      STORE="$OUTPUT/LiveTVChannelCatalogStore.swift"
    fi
    SQLITE_SOURCES+=("$STORE" "$LIVE/LiveTVChannelRelevance.swift" "$LIVE/Archive/LiveTVQualityVariants.swift"
      iosApp/Tests/KyroSportsSQLiteHostBenchmarks.swift)
    if [[ $1 == --sqlite-resource ]]; then SQLITE_SOURCES+=("$LIVE/LiveTVChannelSearchIndex.swift"); fi
    ;;
  *) echo "Usage: $0 [--benchmark|--baseline|--sqlite|--sqlite-baseline|--sqlite-name|--sqlite-category|--sqlite-resource|--sqlite-intelligence]" >&2; exit 2 ;;
esac
# LiveTVModels.swift without the AetherEngine-bound playback controller and session.
awk '
  /^\/\/\/ Live TV playback policy over AetherEngine/ { skip = 1; found++ }
  /^\/\/\/ Auto-hiding player controls\./ { skip = 0; found++ }
  !skip { print }
  END { if (found != 2) { print "trim markers missing" > "/dev/stderr"; exit 1 } }
' "$LIVE/LiveTVModels.swift" > "$OUTPUT/LiveTVModels.swift"
EXTRA=()
for file in "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift "$LIVE"/LiveTVEventChannel.swift \
            iosApp/iosApp/Shared/AetherAudioSessionOwnership.swift iosApp/iosApp/Shared/KyroLifecycleJournal.swift; do
  [[ -f $file ]] && EXTRA+=("$file")
done
# Build 162's provider "not found" handling exists on kyro/ios only; its check runs where it does.
FLAGS=()
grep -q "enum KyroSportsSourceFailure" "$SPORTS/Playback/KyroSportsPlaybackCoordinator.swift" && FLAGS+=(-D KYRO_SPORTS_SOURCE_404)
if [[ ${1:-} == --sqlite* ]]; then FLAGS+=(-D KYRO_SPORTS_SQLITE_HOST_TESTS); fi
if [[ ${1:-} == --baseline ]]; then FLAGS+=(-D KYRO_SPORTS_LEGACY_INDEX); fi
case ${1:-} in
  --sqlite-name|--sqlite-category|--sqlite-resource|--sqlite-intelligence) FLAGS+=(-D KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS) ;;
esac
case ${1:-} in
  --sqlite-category|--sqlite-resource) FLAGS+=(-D KYRO_SPORTS_SQLITE_CATEGORY_TESTS) ;;
esac
if [[ ${1:-} == --sqlite-resource ]]; then FLAGS+=(-D KYRO_RESOURCE_SOAK_HOST_TESTS); fi
xcrun swiftc ${FLAGS[@]+"${FLAGS[@]}"} -D KYRO_STANDALONE_TESTS -D KYRO_SPORTS_RANKING_HOST_TESTS -D KYRO_CHANNEL_HOST_TESTS \
  -parse-as-library "$MODE" -o "$OUTPUT/ranking" \
  iosApp/Tests/KyroSportsBroadcastRankingHostChecks.swift \
  iosApp/Tests/KyroSportsReliabilityHostBenchmarks.swift \
  iosApp/Tests/KyroSportsReferenceCorpus.swift \
  ${SQLITE_SOURCES[@]+"${SQLITE_SOURCES[@]}"} \
  "$OUTPUT/LiveTVModels.swift" "${EXTRA[@]}" \
  "$LIVE"/EPG/*.swift \
  "$SPORTS"/Playback/KyroSports{PlaybackCoordinator,StreamPresentation}.swift \
  "$SPORTS"/Matching/KyroSports{StreamMatcher,BroadcastRanking}.swift "$INDEX" \
  "$SPORTS/Matching/KyroSportsTennisIdentity.swift" \
  "$SPORTS/Matching/KyroSportsExtendedIdentity.swift" \
  iosApp/Tests/KyroSportsIdentityBatch2HostChecks.swift \
  iosApp/Tests/KyroSportsBatch3HostChecks.swift \
  iosApp/Tests/KyroSportsPregameHostChecks.swift \
  "$SPORTS"/Models/KyroSports{Models,DateBrowsing}.swift \
  "$SPORTS/Models/KyroSportsExtendedSchedule.swift" \
  "$SPORTS"/Providers/KyroSportsProvider.swift "$SPORTS"/LiveNow/KyroSportsLiveNow.swift \
  "$SPORTS/LiveNow/KyroSportsPregameMatching.swift"
if [[ ${1:-} == --sqlite-name || ${1:-} == --sqlite-category ]]; then
  mkdir "$OUTPUT/before" "$OUTPUT/after"
  /usr/bin/time -l "$OUTPUT/ranking" "$1-before" "$OUTPUT/before"
  /usr/bin/time -l "$OUTPUT/ranking" "$1-after" "$OUTPUT/after"
elif [[ $MODE == -O ]]; then
  /usr/bin/time -l "$OUTPUT/ranking" "${RUN_ARGS[@]}"
else
  "$OUTPUT/ranking"
fi
