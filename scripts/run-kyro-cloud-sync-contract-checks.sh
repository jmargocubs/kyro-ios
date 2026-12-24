#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUTPUT="$(mktemp -d)"
trap 'rm -rf "$OUTPUT"' EXIT

xcrun swiftc -D KYRO_STANDALONE_TESTS -parse-as-library \
  -o "$OUTPUT/checks" \
  "$ROOT/iosApp/iosApp/Kyro/Sync/KyroCloudSyncContract.swift" \
  "$ROOT/iosApp/Tests/KyroCloudSyncContractHostChecks.swift"
"$OUTPUT/checks"
