#!/bin/bash
# Design Lab host checks: the Rooms layout's model, store, sidebar groups, Home arrangement, backup
# entry and source contracts. Runs on the Mac without a simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-rooms-checks.XXXXXX)"
ROOT=iosApp/iosApp/Kyro
LIVE=iosApp/iosApp/LiveTV
SPORTS="$ROOT/Sports"
# CatalogSearchOrderPolicy lives in APIv2 catalog models in the app; stub it here so the
# host binary does not pull the full networking stack.
cat > "$OUTPUT/CatalogSearchOrderPolicy.swift" <<'EOF'
enum CatalogSearchOrderPolicy {
    static func prefersServerOrder(provider: String?, fallbackReason: String?) -> Bool {
        provider == "meilisearch" && (fallbackReason ?? "").isEmpty
    }
}
EOF
# Use the real upcoming-discovery projection and its matching model dependencies.
# As in the Sports ranking harness, trim only the AetherEngine-bound session.
awk '
  /^\/\/\/ Live TV playback policy over AetherEngine/ { skip = 1; found++ }
  /^\/\/\/ Auto-hiding player controls\./ { skip = 0; found++ }
  !skip { print }
  END { if (found != 2) { print "trim markers missing" > "/dev/stderr"; exit 1 } }
' "$LIVE/LiveTVModels.swift" > "$OUTPUT/LiveTVModels.swift"
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_ROOMS_HOST_TESTS -D KYRO_CHANNEL_HOST_TESTS \
  -parse-as-library -o "$OUTPUT/rooms" \
  iosApp/Tests/KyroRoomsHostChecks.swift \
  "$OUTPUT/CatalogSearchOrderPolicy.swift" \
  "$ROOT"/Rooms/Kyro{Rooms,RoomsBackup,SearchRelevance}.swift \
  "$ROOT"/Shell/Kyro{GlobalNavigation,SidebarModel,SwitchTrace}.swift \
  "$ROOT"/LiveTVNavigation/Kyro{LiveTVNavigationPreferences,LiveTVDestination,NavigationHandleTrace,LiveTVNavigationGeometry}.swift \
  "$ROOT"/Settings/Backup/SettingsBackupCore.swift \
  "$ROOT"/Home/Kyro{HomePreferences,HomeArrangement}.swift \
  "$ROOT"/Sports/KyroSportsHubStore.swift \
  "$SPORTS"/LiveNow/KyroSportsLiveNow.swift \
  "$SPORTS"/Matching/KyroSports{StreamMatcher,ChannelIndex,BroadcastRanking,TennisIdentity,ExtendedIdentity}.swift \
  "$SPORTS"/Playback/KyroSports{PlaybackCoordinator,StreamPresentation}.swift \
  "$SPORTS"/Models/KyroSportsExtendedSchedule.swift \
  "$ROOT"/Sports/Models/KyroSports{Models,DateBrowsing}.swift \
  "$ROOT"/Sports/ESPN/ESPN{APIClient,LeagueWindow,WireModels,Mapping,SportsProvider}.swift \
  "$ROOT"/Sports/Sleeper/Sleeper{APIClient,Mapping,SportsProvider,WireModels}.swift \
  "$ROOT"/Sports/Soccer/KyroSoccerCompetitionRegistry.swift \
  "$ROOT"/Sports/Providers/KyroSportsProvider.swift \
  "$OUTPUT/LiveTVModels.swift" \
  "$LIVE"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift \
  "$LIVE"/LiveTVEventChannel.swift "$LIVE"/EPG/*.swift \
  iosApp/iosApp/Shared/AetherAudioSessionOwnership.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift \
  iosApp/iosApp/LiveTV/KyroPerformanceDiagnostics.swift
"$OUTPUT/rooms"
