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
build16=f1872f82a5e9112130250c98859118d24b1ee332
paths=("$live" "$shared/AetherAudioSessionOwnership.swift" "$shared/KyroLifecycleJournal.swift"
       "$radio/KyroRadioModels.swift" "$radio/KyroIPTVMusicClassifier.swift" "$radio/KyroRadioPlaybackMachine.swift")
git archive "$baseline" "${paths[@]}" | tar -x -C "$scratch"
mkdir "$scratch/build15-source"
git archive "$build15" "${paths[@]}" | tar -x -C "$scratch/build15-source"
mkdir "$scratch/build16-source"
git archive "$build16" "${paths[@]}" | tar -x -C "$scratch/build16-source"
compile() {
    local root=$1 result=$2
    xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_BUILD14_PLAYBACK_HOST_TESTS -parse-as-library -Onone \
        -o "$result" iosApp/Tests/LiveTVBuild14PlaybackHostChecks.swift \
        "$root/$live/LiveTVModels.swift" "$root/$live"/Archive/LiveTV{ArchiveModels,ArchivePlayback,ProgrammeTimeline}.swift \
        "$root/$live"/EPG/*.swift "$root/$shared"/{AetherAudioSessionOwnership,KyroLifecycleJournal}.swift \
        "$root/$radio"/{KyroRadioModels,KyroIPTVMusicClassifier,KyroRadioPlaybackMachine}.swift
    "$result" --compare-only
}
for protected in Archive/LiveTVArchiveModels.swift Archive/LiveTVArchivePlayback.swift \
                 Archive/LiveTVProgrammeTimeline.swift Archive/LiveTVArchiveCenter.swift; do
    cmp "$scratch/$live/$protected" "$scratch/build16-source/$live/$protected"
    cmp "$scratch/$live/$protected" "$live/$protected"
done
# The historical source claim is about Build 16. No pattern-based exclusions
# there. Current catalog/service changes are guarded against reviewed Build 26
# by run-build27-protected-host-checks.sh, and current transport is tested below.
for protected in LiveTVModels.swift LiveTVService.swift; do
    cmp "$scratch/$live/$protected" "$scratch/build16-source/$live/$protected"
done
for root in "$scratch/build16-source" .; do
    diff -u <(sed '/^struct LiveTVPlayerView/,$d' "$scratch/$live/LiveTVPlayerView.swift") \
            <(sed '/^struct LiveTVPlayerView/,$d' "$root/$live/LiveTVPlayerView.swift")
done
compile "$scratch" "$scratch/build14" > "$scratch/build14.trace"
compile "$scratch/build15-source" "$scratch/build15" > "$scratch/build15.trace"
compile . "$scratch/candidate" > "$scratch/candidate.trace"
diff -u "$scratch/build14.trace" "$scratch/candidate.trace"
cat "$scratch/candidate.trace"
echo "Build 14 and candidate traces match (fixture clock). Logs: $scratch"
if diff -u "$scratch/build14.trace" "$scratch/build15.trace"; then
    echo "Build 15 also matches these ordinary programme coordinator traces; they do not exercise the iOS entry UI or provider."
fi
