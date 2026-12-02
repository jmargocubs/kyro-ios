#!/bin/bash
# Build 165 host checks: pinned Global Search field layout, IPTV radio favorite
# classification contracts, and version markers. Then Build 164's suite (which
# runs 163 → 162 → 161 → 146) as navigation, Live TV, Sports, Radio and Podcast
# regressions.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-build165-checks.XXXXXX)"
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_BUILD165_HOST_TESTS -parse-as-library -o "$OUTPUT/build165" \
  iosApp/Tests/KyroBuild165HostChecks.swift
"$OUTPUT/build165"
if [[ ${1:-} == --behavior-only ]]; then exit 0; fi
bash scripts/run-build164-host-checks.sh
