#!/bin/bash
# Run the same controlled playback traces on Build 14 and the working source.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
live=iosApp/iosApp/LiveTV
shared=iosApp/iosApp/Shared
radio=iosApp/iosApp/Kyro/Radio
baseline=a905e6a489a4ee91b009b9fa048c89833f92f09c
build15=4b4538a4433bb7e75d5130e39b024ad7561b28cd
paths=("$live" "$shared/AetherAudioSessionOwnership.swift" "$shared/KyroLifecycleJournal.swift"
       "$radio/KyroRadioModels.swift" "$radio/KyroIPTVMusicClassifier.swift" "$radio/KyroRadioPlaybackMachine.swift")
git archive "$baseline" "${paths[@]}" | tar -x -C "$scratch"
mkdir "$scratch/build15-source"
git archive "$build15" "${paths[@]}" | tar -x -C "$scratch/build15-source"
compile() {
    local root=$1 result=$2
    xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_BUILD14_PLAYBACK_HOST_TESTS -parse-as-library -Onone \
        -o "$result" iosApp/Tests/LiveTVBuild14PlaybackHostChecks.swift \
        "$root/$live/LiveTVModels.swift" "$root/$live"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift \
        "$root/$live"/EPG/*.swift "$root/$shared"/{AetherAudioSessionOwnership,KyroLifecycleJournal}.swift \
        "$root/$radio"/{KyroRadioModels,KyroIPTVMusicClassifier,KyroRadioPlaybackMachine}.swift
    "$result" --compare-only
}
for protected in LiveTVModels.swift Archive/LiveTVArchiveModels.swift \
                 Archive/LiveTVArchivePlayback.swift Archive/LiveTVProgrammeTimeline.swift \
                 Archive/LiveTVArchiveCenter.swift; do
    cmp "$scratch/$live/$protected" "$live/$protected"
done
# Ignore only the additive read-only Radio search and Catch Up catalog
# accessors. Compare the entire playback implementation against Build 14.
diff -u "$scratch/$live/LiveTVService.swift" <(awk '
    /^    func radioSearchRows\(providerID: UUID\) async -> \[LiveTVChannelCatalogStore.SearchCandidate\]\? \{$/ {
        skip = 1
        next
    }
    /^    \/\/\/ Catch Up does not load programme listings until a channel is opened\.$/ {
        skip = 1
        next
    }
    skip && /^    \}$/ {
        skip = 0
        if (getline > 0 && $0 != "") print
        next
    }
    !skip { print }
' "$live/LiveTVService.swift")
diff -u <(sed '/^struct LiveTVPlayerView/,$d' "$scratch/$live/LiveTVPlayerView.swift") \
        <(sed '/^struct LiveTVPlayerView/,$d' "$live/LiveTVPlayerView.swift")
compile "$scratch" "$scratch/build14" > "$scratch/build14.trace"
compile "$scratch/build15-source" "$scratch/build15" > "$scratch/build15.trace"
compile . "$scratch/candidate" > "$scratch/candidate.trace"
diff -u "$scratch/build14.trace" "$scratch/candidate.trace"
cat "$scratch/candidate.trace"
echo "Build 14 and candidate traces match (fixture clock). Logs: $scratch"
if diff -u "$scratch/build14.trace" "$scratch/build15.trace"; then
    echo "Build 15 also matches these ordinary programme coordinator traces; they do not exercise the iOS entry UI or provider."
fi
