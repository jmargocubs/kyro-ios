#!/bin/bash
# Fail closed on any new protected-path drift from the verified public Build 26
# source. This is separate from the Build 14 transport and Build 18 history tests.
set -euo pipefail
cd "$(dirname "$0")/.."
baseline=b354a0da4b824c0a26780dc3fb41c206ab2a8efe
engine=f470d8dc610537929c83ef31877287e9d2ad9d28
protected=(
    iosApp/iosApp/LiveTV iosApp/iosApp/Kyro/LiveTVNavigation iosApp/iosApp/Kyro/Sports
    iosApp/iosApp/Startup iosApp/iosApp/Screens/Search iosApp/iosApp/Screens/Player/AetherPlaybackController.swift
    iosApp/iosApp/Shared/AetherAudioSessionOwnership.swift iosApp/iosApp/Shared/KyroLifecycleJournal.swift
    iosApp/Signing iosApp/Resources Packages scripts/prepare-aether-audio-engine.sh
)
exceptions=()
label="Build 27"
if [[ ${1:-} == --guide-build28 || ${1:-} == --corrective-build29 ]]; then
    # Explicit reviewed patch for the combined Guide release. A path is only
    # excluded from the historical diff after its exact candidate bytes pass.
    reviewed=(
        '894777aea6a7c50e3f734ae55fc240a5f9ec353d0d0912b5c283f1e077cf5833  iosApp/iosApp/LiveTV/Guide/LiveTVGuideLayout.swift'
        'a5218b95a6003704e037ca817000d55719c8ac7b96eac8e1772a7e73230ec5fa  iosApp/iosApp/LiveTV/Guide/LiveTVGuideView.swift'
        'd9fdea45aa9a3b34f83fbb8e65aef33d71c09b751d2c188661bf4b05c7ab2aa7  iosApp/iosApp/LiveTV/LiveTVChannelCatalogStore.swift'
        'f4636801d45f2e660b37455356300b2a4ae7234d43d82a27e0cc4c77a1ef6bf4  iosApp/iosApp/LiveTV/LiveTVService.swift'
        'a6778150148327ea050f7475149a309376cf3113f20bb7c617ed58e8de254af3  iosApp/project.yml'
    )
    label="Build 28 exact reviewed Guide patch"
    if [[ $1 == --corrective-build29 ]]; then
        # Reviewed delta from the released Build 28 snapshot. The prior
        # catalog/importer exceptions remain exact, not blanket allowances.
        reviewed=(
            'a3ac30dab2a84ec3f83c18c33e870ee9758a1ce78fa606fa5a5140c7ae1bf35b  iosApp/iosApp/LiveTV/Archive/LiveTVCatchUpBrowser.swift'
            '2072dc037df54e1003f915260f6db8958988e5d3e0e1ce97e882249f4db6d57f  iosApp/iosApp/LiveTV/Guide/LiveTVGuideLayout.swift'
            '41fb5a6e66120fa1d18a0c3d7c5a8f1fbe16c6b19a20c3aa928e6f33f2bdc2b8  iosApp/iosApp/LiveTV/Guide/LiveTVGuideView.swift'
            '332dfbc5766ec5e99ee6aa5a223116c3993e19209b5f59c0892e5bf2e5d290af  iosApp/iosApp/LiveTV/LiveTVPlayerChromeLayout.swift'
            '71af43c683ed6ef0b1912736a2cc760a8c968c90818017a1625714c7a51122b1  iosApp/iosApp/LiveTV/LiveTVWatchView.swift'
            'd9fdea45aa9a3b34f83fbb8e65aef33d71c09b751d2c188661bf4b05c7ab2aa7  iosApp/iosApp/LiveTV/LiveTVChannelCatalogStore.swift'
            'f4636801d45f2e660b37455356300b2a4ae7234d43d82a27e0cc4c77a1ef6bf4  iosApp/iosApp/LiveTV/LiveTVService.swift'
            'bc51ccd13e9895aa9119b1930c18ceacab1a11e59223b4d460ac11b806b7e819  iosApp/project.yml'
        )
        label="Build 29 exact reviewed corrective patch"
    fi
    printf '%s\n' "${reviewed[@]}" | shasum -a 256 -c -
    for entry in "${reviewed[@]}"; do
        exceptions+=(":(exclude)${entry#*  }")
    done
    bash scripts/run-livetv-landing-host-checks.sh
fi
git merge-base --is-ancestor "$baseline" HEAD
if ! git diff --quiet "$baseline" -- "${protected[@]}" ${exceptions[@]+"${exceptions[@]}"}; then
    printf 'Protected Build 26 paths changed:\n' >&2
    git diff --name-status "$baseline" -- "${protected[@]}" ${exceptions[@]+"${exceptions[@]}"} >&2
    exit 1
fi
if [[ -n "$(git ls-files --others --exclude-standard -- "${protected[@]}")" ]]; then
    printf 'Untracked, non-ignored inputs in protected Build 26 paths.\n' >&2
    exit 1
fi
# Never bootstrap/download the ignored checkout from a test. The preparation
# script checks actual content against upstream plus both tracked patches.
test -d Packages/AetherEngine/.git
test "$(git -C Packages/AetherEngine rev-parse HEAD)" = "$engine"
bash scripts/prepare-aether-audio-engine.sh
echo "$label, Build 26 protected paths/ancestry, and exact patched AetherEngine verified."
