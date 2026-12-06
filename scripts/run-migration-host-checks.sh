#!/bin/bash
# Encrypted complete migration backup (personal builds): envelope, export,
# merge rules, staged apply. Synthetic data; no Keychain, network or simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-migration-checks.XXXXXX)"
xcrun swiftc -D KYRO_MIGRATION_HOST_TESTS -parse-as-library -o "$OUTPUT/migration" \
  iosApp/Tests/KyroMigrationHostChecks.swift \
  iosApp/iosApp/Kyro/Migration/KyroMigrationBackup.swift \
  iosApp/iosApp/Kyro/Social/Letterboxd{Feed,SocialStore,Backup}.swift
"$OUTPUT/migration"
