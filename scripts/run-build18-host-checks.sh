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
checkpoint=5c3f0e8851d23adfba0ef353b8a4861a7c2081cc
# Retain the exact Build 17 -> Build 18 source contract at those checkpoints.
# The performance harness above still uses current code. Build 27's forward
# protection separately compares the current protected files with Build 26.
git diff --exit-code "$baseline" "$checkpoint" -- iosApp/iosApp/LiveTV Packages scripts/prepare-aether-audio-engine.sh \
    iosApp/iosApp/Kyro/Sports iosApp/iosApp/Startup iosApp/iosApp/Screens/Search \
    iosApp/Signing iosApp/Resources \
    ':!iosApp/iosApp/LiveTV/LiveTVService.swift' ':!iosApp/iosApp/LiveTV/LiveTVChannelCatalogStore.swift'
service=iosApp/iosApp/LiveTV/LiveTVService.swift
store=iosApp/iosApp/LiveTV/LiveTVChannelCatalogStore.swift
video=iosApp/iosApp/Screens/Player/AetherPlaybackController.swift
for path in "$service" "$store" "$video"; do
    # Any additional hunk or deletion requires explicit protection review.
    delta=$(git diff --unified=0 "$baseline" "$checkpoint" -- "$path")
    test "$(printf '%s\n' "$delta" | awk '/^@@/{n++} END{print n+0}')" -eq 1
    test "$(printf '%s\n' "$delta" | awk '/^-[^-]/{n++} END{print n+0}')" -eq 0
    if [[ "$path" == "$video" ]]; then
        [[ "$delta" == *'KyroPlaybackExclusivity.shared.yieldRadio(to: self)'* ]]
    else
        [[ "$delta" == *'func radioSearchRows(providerID: UUID)'* ]]
    fi
done
tvos=d52e251dfae6e674a9243405bf7f9966bf9b59c0
tvos_repo=.
if ! git cat-file -e "$tvos^{commit}" 2>/dev/null; then
    # The repositories were separated after Build 18. Use the exact immutable
    # comparison object in the sibling checkout; never fetch or check it out.
    tvos_repo=${KYRO_TVOS_REPO:-../kyro-tvos}
fi
bash scripts/check-kyro-shared-drift.sh "$baseline" "$tvos" "$tvos_repo" "$checkpoint"
echo "Build 17 -> 18 historical source contract passed: protected paths unchanged, three additive boundaries checked."
