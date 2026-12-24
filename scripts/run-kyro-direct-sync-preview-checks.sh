#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUTPUT="$(mktemp -d)"
trap 'rm -rf "$OUTPUT"' EXIT

xcrun swiftc -D KYRO_STANDALONE_TESTS -parse-as-library \
  -o "$OUTPUT/checks" \
  "$ROOT/iosApp/iosApp/Kyro/Sync/KyroDirectSyncCryptoPrimitives.swift" \
  "$ROOT/iosApp/iosApp/Kyro/Sync/KyroDirectSyncProtocolV1.swift" \
  "$ROOT/iosApp/iosApp/Kyro/Sync/KyroDirectSyncPreviewModel.swift" \
  "$ROOT/iosApp/Tests/KyroDirectSyncCryptoHostChecks.swift" \
  "$ROOT/iosApp/Tests/KyroDirectSyncProtocolHostChecks.swift" \
  "$ROOT/iosApp/Tests/KyroDirectSyncPreviewHostChecks.swift"
"$OUTPUT/checks"

plutil -extract NSBonjourServices xml1 -o - "$ROOT/iosApp/iosApp/Info.plist" \
  | rg -q '<string>_kyrosync\._tcp</string>'
jq -e '
  def domain($record):
    if $record.kind == "cloud-record-v2" then
      if $record.record.key == "radio.libraryGrid" then "settings"
      elif ($record.record.key | startswith("radio.favorite.browser/")) then "favorites"
      else "invalid" end
    elif $record.kind == "live-tv-provider-v1" then "live-tv-providers"
    elif $record.kind == "live-tv-provider-credentials-v1" then "provider-credentials"
    else "invalid" end;
  . as $snapshot
  | ($snapshot | keys) == [
      "consent", "includesCredentials", "recordKindCounts",
      "records", "scopes", "snapshotID", "snapshotSchemaVersion", "sourcePlatform",
      "targetPlatform"
    ]
  | ($snapshot.consent.domains | keys) == [
      "favorites", "history", "live-tv-providers", "provider-credentials",
      "settings", "silo-endpoints", "sports-preferences", "subscriptions"
    ]
  and $snapshot.snapshotSchemaVersion == 1
  and $snapshot.sourcePlatform == "ios" and $snapshot.targetPlatform == "tvos"
  and (($snapshot | has("phoneSummaryConfirmed")) | not)
  and (($snapshot | has("tvOfferConfirmed")) | not)
  and $snapshot.includesCredentials == true
  and $snapshot.recordKindCounts == {
      "cloud-record-v2": 2,
      "live-tv-provider-credentials-v1": 1,
      "live-tv-provider-v1": 1
    }
  and $snapshot.includesCredentials == ([$snapshot.records[] | select(.kind == "live-tv-provider-credentials-v1")] | length > 0)
  and ([ $snapshot.scopes[].kind ] == ["product", "silo-profile"])
  and $snapshot.consent.domains["live-tv-providers"].include == true
  and $snapshot.consent.domains["provider-credentials"].include == true
  and (($snapshot.consent.domains["provider-credentials"].include | not)
       or $snapshot.consent.domains["live-tv-providers"].include)
  and $snapshot.consent.domains.history.include == false
  and $snapshot.consent.domains["silo-endpoints"] == {"include":false,"recordCount":0}
  and ($snapshot.records | length == 4)
  and ([ $snapshot.records[].kind ] == [
       "cloud-record-v2", "cloud-record-v2", "live-tv-provider-credentials-v1", "live-tv-provider-v1"])
  and ([ $snapshot.records[] | select(.kind == "cloud-record-v2") ] | length == 2)
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-v1") ] | length == 1)
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-credentials-v1") ] | length == 1)
  and all($snapshot.records[] | select(.kind != "cloud-record-v2"); .recordSchemaVersion == 1)
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-v1") | .operation ] == ["upsert"])
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-credentials-v1") | .operation ] == ["upsert"])
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-v1" or .kind == "live-tv-provider-credentials-v1")
         | select(.scope.kind != "silo-profile") ] | length == 0)
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-v1" or .kind == "live-tv-provider-credentials-v1")
         | .scope.serverPrincipal + "/" + .scope.account + "/" + .scope.profile ] | unique | length == 1)
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-v1") | .stableID ]
       == [ $snapshot.records[] | select(.kind == "live-tv-provider-credentials-v1") | .providerID ])
  and ([ $snapshot.records[] | select(.kind != "cloud-record-v2")
         | "\(.scope.kind)/\(.scope.serverPrincipal // "")/\(.scope.account // "")/\(.scope.profile // "")|\(.kind)|\(.stableID)"
       ] | length == (unique | length))
  and all($snapshot.consent.domains | to_entries[];
      . as $entry
      | $entry.value.recordCount == ([ $snapshot.records[] | select(domain(.) == $entry.key) ] | length)
      and ($entry.value.include or $entry.value.recordCount == 0))
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-credentials-v1")
         | .credentials.username, .credentials.password ]
       == ["DIRECT_SYNC_FIXTURE_ONLY", "DIRECT_SYNC_FIXTURE_ONLY"])
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-v1")
         | .provider.serverURL | test("^https?://[^/@?#]+$") ]) == [true]
  and ([ $snapshot.records[] | select(.kind == "live-tv-provider-v1") | (.provider | keys) ]
       == [["displayName", "format", "serverURL"]])
' "$ROOT/iosApp/Tests/Fixtures/KyroDirectSyncSnapshotV1.json" >/dev/null
jq -S -c . "$ROOT/iosApp/Tests/Fixtures/KyroDirectSyncSnapshotV1.json" \
  | cmp -s - <(jq -c . "$ROOT/iosApp/Tests/Fixtures/KyroDirectSyncSnapshotV1.json")
jq -e '
  .snapshotSchemaVersion == 1
  and ((has("phoneSummaryConfirmed") or has("tvOfferConfirmed")) | not)
  and .scopes == [{"kind":"product"}]
  and .includesCredentials == false
  and .recordKindCounts == {"cloud-record-v2":2}
  and ([.records[] | select(.kind != "cloud-record-v2")] | length == 0)
  and .consent.domains["live-tv-providers"] == {"include":false,"recordCount":0}
  and .consent.domains["provider-credentials"] == {"include":false,"recordCount":0}
' "$ROOT/iosApp/Tests/Fixtures/KyroDirectSyncSnapshotV1UnresolvedProfile.json" >/dev/null
jq -S -c . "$ROOT/iosApp/Tests/Fixtures/KyroDirectSyncSnapshotV1UnresolvedProfile.json" \
  | cmp -s - <(jq -c . "$ROOT/iosApp/Tests/Fixtures/KyroDirectSyncSnapshotV1UnresolvedProfile.json")
jq -e '
  ([.cases[].caseID] | sort) == [
    "absent-domain-consent", "credential-consent-false", "duplicate-stable-id",
    "oversize-canonical-bytes", "wrong-provider-scope"
  ]
  and ([.cases[] | select(.caseID == "oversize-canonical-bytes")
        | select(.canonicalByteLength == (.maxCanonicalBytes + 1))] | length == 1)
' "$ROOT/iosApp/Tests/Fixtures/KyroDirectSyncSnapshotV1NegativeCases.json" >/dev/null

# Materialize the agreed negative vectors from the canonical positive fixture.
# These validate the mutation inputs until a shared production snapshot decoder exists.
GOLDEN="$ROOT/iosApp/Tests/Fixtures/KyroDirectSyncSnapshotV1.json"
CANONICAL_GOLDEN_SHA256=$(jq -S -c . "$GOLDEN" | tr -d '\n' | shasum -a 256 | cut -d ' ' -f 1)
test "$CANONICAL_GOLDEN_SHA256" = "b039c171a7b78f065e99f690d7f2d52b0b69ae1cc6af58dfa5ef3b5f80eff089"
jq '(.consent.domains["provider-credentials"] = {"include":false,"recordCount":0})
    | .includesCredentials = false' "$GOLDEN" > "$OUTPUT/credential-consent-false.json"
jq '(.records |= map(if .kind == "live-tv-provider-v1" or .kind == "live-tv-provider-credentials-v1"
                     then .scope = {"kind":"product"} else . end))
    | .scopes = [{"kind":"product"}]' \
  "$GOLDEN" > "$OUTPUT/wrong-provider-scope.json"
jq '(.records) as $records
    | .records += [($records | map(select(.kind == "live-tv-provider-v1"))[0])]
    | .consent.domains["live-tv-providers"].recordCount = 2
    | .recordKindCounts["live-tv-provider-v1"] = 2' \
  "$GOLDEN" > "$OUTPUT/duplicate-stable-id.json"
jq 'del(.consent.domains["live-tv-providers"])' \
  "$GOLDEN" > "$OUTPUT/absent-domain-consent.json"
jq -e '.consent.domains["provider-credentials"].include == false
  and ([.records[] | select(.kind == "live-tv-provider-credentials-v1")] | length == 1)' \
  "$OUTPUT/credential-consent-false.json" >/dev/null
jq -e '[.records[] | select(.kind == "live-tv-provider-v1" or .kind == "live-tv-provider-credentials-v1")
        | .scope.kind] == ["product","product"]' \
  "$OUTPUT/wrong-provider-scope.json" >/dev/null
jq -e '([.records[] | select(.kind == "live-tv-provider-v1") | .stableID] | length == 2)
  and (.consent.domains["live-tv-providers"].recordCount == 2)' \
  "$OUTPUT/duplicate-stable-id.json" >/dev/null
jq -e 'has("consent") and (.consent.domains | has("live-tv-providers") | not)' \
  "$OUTPUT/absent-domain-consent.json" >/dev/null
BASE_CANONICAL_BYTES=$(($(jq -S -c . "$GOLDEN" | wc -c | tr -d ' ') - 1))
OVERSIZE_PAD_BYTES=$((2097153 - BASE_CANONICAL_BYTES - 9))
jq -S -c --argjson padBytes "$OVERSIZE_PAD_BYTES" '. + {"pad": ("x" * $padBytes)}' \
  "$GOLDEN" > "$OUTPUT/oversize-canonical-bytes.json"
test "$(($(wc -c < "$OUTPUT/oversize-canonical-bytes.json") - 1))" -eq 2097153
printf 'Direct Sync manifest + golden fixture checks passed\n'
