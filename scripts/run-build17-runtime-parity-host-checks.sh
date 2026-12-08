#!/bin/bash
# The known-good Build 14 runtime is the baseline, not the previous feature branch state.
set -euo pipefail
cd "$(dirname "$0")/.."
baseline=9512456956af84adad9c0fb1571d80d93e59eed9
root=iosApp/iosApp/LiveTV
git diff --exit-code "$baseline" -- iosApp/iosApp Packages scripts/prepare-aether-audio-engine.sh \
    ":(exclude)$root/LiveTVFullScreenChrome.swift" \
    ":(exclude)$root/LiveTVInlinePlayerChrome.swift" \
    ":(exclude)$root/LiveTVWatchView.swift"
# Retained Build 15 foundation only; Build 17 changes the four Rooms build stamps.
version=$(git diff 3a1ceeb816549916fe3eda2001a38912b597954e -- iosApp/project.yml)
expected=$(printf '%s\n' "$version" | awk '/^[+-][^+-]/{print}')
test "$expected" = "$(for _ in 1 2 3 4; do
    printf '%s\n' '-        CURRENT_PROJECT_VERSION: 15' '+        CURRENT_PROJECT_VERSION: 17'
done)"
git diff --exit-code 3a1ceeb816549916fe3eda2001a38912b597954e -- iosApp/Signing iosApp/Resources THIRD_PARTY_NOTICES.md
echo "Build 14 runtime parity: only the three approved iOS UI files differ; Rooms foundation and engine inputs retained."
