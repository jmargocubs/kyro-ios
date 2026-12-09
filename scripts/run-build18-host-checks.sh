#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
output=$(mktemp -d)
radio=iosApp/iosApp/Kyro/Radio
xcrun swiftc -O -D KYRO_STANDALONE_TESTS -parse-as-library -o "$output/radio18" \
    iosApp/Tests/KyroBuild18RadioHostChecks.swift \
    "$radio"/KyroRadio{TrackMetadata,Models,Search,PlaybackMachine,BrowserClient,DiscoverModel}.swift \
    "$radio"/KyroIPTVMusicClassifier.swift \
    iosApp/iosApp/Kyro/Settings/Backup/SettingsBackupCore.swift
"$output/radio18"

baseline=a550bf859767d7fd3fa7ad9d09388c97926ec483
git diff --exit-code "$baseline" -- iosApp/iosApp/LiveTV Packages scripts/prepare-aether-audio-engine.sh \
    iosApp/iosApp/Kyro/Sports iosApp/iosApp/Startup iosApp/iosApp/Screens/Search \
    iosApp/Signing iosApp/Resources \
    ':!iosApp/iosApp/LiveTV/LiveTVService.swift' ':!iosApp/iosApp/LiveTV/LiveTVChannelCatalogStore.swift'
service=iosApp/iosApp/LiveTV/LiveTVService.swift
store=iosApp/iosApp/LiveTV/LiveTVChannelCatalogStore.swift
video=iosApp/iosApp/Screens/Player/AetherPlaybackController.swift
for path in "$service" "$store" "$video"; do
    # Any additional hunk or deletion requires explicit protection review.
    delta=$(git diff --unified=0 "$baseline" -- "$path")
    test "$(printf '%s\n' "$delta" | awk '/^@@/{n++} END{print n+0}')" -eq 1
    test "$(printf '%s\n' "$delta" | awk '/^-[^-]/{n++} END{print n+0}')" -eq 0
    if [[ "$path" == "$video" ]]; then
        [[ "$delta" == *'KyroPlaybackExclusivity.shared.yieldRadio(to: self)'* ]]
    else
        [[ "$delta" == *'func radioSearchRows(providerID: UUID)'* ]]
    fi
done
bash scripts/check-kyro-shared-drift.sh "$baseline" d52e251dfae6e674a9243405bf7f9966bf9b59c0
echo "Protected Build 17 playback, engine, signing and Meilisearch inputs unchanged; checked three additive boundaries."
