#!/bin/bash
# Design Lab host checks: the Rooms layout's model, store, sidebar groups, Home arrangement, backup
# entry and source contracts. Runs on the Mac without a simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-rooms-checks.XXXXXX)"
ROOT=iosApp/iosApp/Kyro
# CatalogSearchOrderPolicy lives in APIv2 catalog models in the app; stub it here so the
# host binary does not pull the full networking stack.
cat > "$OUTPUT/CatalogSearchOrderPolicy.swift" <<'EOF'
enum CatalogSearchOrderPolicy {
    static func prefersServerOrder(provider: String?, fallbackReason: String?) -> Bool {
        provider == "meilisearch" && (fallbackReason ?? "").isEmpty
    }
}
EOF
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_ROOMS_HOST_TESTS -parse-as-library -o "$OUTPUT/rooms" \
  iosApp/Tests/KyroRoomsHostChecks.swift \
  "$OUTPUT/CatalogSearchOrderPolicy.swift" \
  "$ROOT"/Rooms/Kyro{Rooms,RoomsBackup,SearchRelevance}.swift \
  "$ROOT"/Shell/Kyro{GlobalNavigation,SidebarModel,SwitchTrace}.swift \
  "$ROOT"/LiveTVNavigation/Kyro{LiveTVNavigationPreferences,LiveTVDestination,NavigationHandleTrace,LiveTVNavigationGeometry}.swift \
  "$ROOT"/Settings/Backup/SettingsBackupCore.swift \
  "$ROOT"/Home/Kyro{HomePreferences,HomeArrangement}.swift \
  "$ROOT"/Sports/KyroSportsHubStore.swift \
  "$ROOT"/Sports/Models/KyroSports{Models,DateBrowsing}.swift \
  "$ROOT"/Sports/ESPN/ESPN{APIClient,LeagueWindow,WireModels,Mapping,SportsProvider}.swift \
  "$ROOT"/Sports/Sleeper/Sleeper{APIClient,Mapping,SportsProvider,WireModels}.swift \
  "$ROOT"/Sports/Soccer/KyroSoccerCompetitionRegistry.swift \
  "$ROOT"/Sports/Providers/KyroSportsProvider.swift \
  iosApp/iosApp/Shared/KyroLifecycleJournal.swift \
  iosApp/iosApp/LiveTV/KyroPerformanceDiagnostics.swift
"$OUTPUT/rooms"
