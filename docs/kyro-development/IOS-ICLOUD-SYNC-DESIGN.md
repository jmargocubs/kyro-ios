# Kyro X iOS: opt-in sync design (not enabled)

Local state is authoritative until the user opts in. This design does not add
a container, entitlement, account discovery, network request, or sync setting.
Do not use the existing explicit encrypted migration payload: it can include
Keychain-backed provider credentials. The portable settings backup registry is
a useful boundary reference, not a cloud transport or blanket allowlist.

## Proposed v1 schema

Use a private, account-scoped namespace for Kyro-owned preferences on iOS/iPadOS.
An envelope has schema version, namespaced record key, typed value (or delete
marker), logical revision counter and a random sync-writer UUID. The writer is
not a hardware ID, account identifier, or email. A strict adapter must reject
unknown schemas or invalid revisions without updating local state, and must
only emit the following records:

| Key | Value | Restore |
| --- | --- | --- |
| `radio.libraryGrid` | Boolean, or reset marker | Reset means use the local factory default, not the older synced value. |
| `radio.favorite.browser/<stationuuid>` | Membership, or deletion marker | Resolve the canonical UUID via the existing public Radio Browser directory when available. Preserve unresolved membership; do not upload name, play count, timestamps, or URLs. A custom source does not qualify merely because it looks like a UUID. |

Keep recordings, song/station history, custom-source URLs, provider-scoped IPTV
favorites, hidden categories, pins, credentials, private URLs, downloads and
server-owned preferences out of v1. Provider-scoped records require a separately
reviewed stable identity, migration, deduplication and visibility policy before
they can enter a schema. There is no tvOS scope.

## Conflicts, deletion, and consent

- Compare revisions per record (not wall-clock timestamps). Use the larger
  counter; for equal counters prefer a tombstone, then the stable writer
  UUID ordering. Same exact revision with conflicting values is malformed.
  Merging committed records should be idempotent and deterministic.
- Use an atomic record-version precondition for favorite adds: a queued add
  with an unknown or older baseline cannot overwrite a remote tombstone even
  if its proposed counter happens to be higher. An intentional re-add must
  observe that exact tombstone and advance the revision. Do not automatically
  rebase a queued add onto a tombstone after a write conflict.
- Retain tombstones in v1; expiry can resurrect an offline replica. Explicit
  cloud erasure needs a namespace generation change or equivalent stale-writer
  barrier before connected clients can upload again. Do not conflate erase
  with opt-out. No automatic erasure or cross-account copying.
- Opt-out stops reads/writes and cancels in-flight work. Keep local preferences
  and favorites. Discard staged remote state so a completion from an old
  consent or account epoch cannot be applied. On first opt-in show the small
  whitelist and reconcile local data without treating absent records as deletes.
  Account/container unavailable leaves the app operating in local-only mode.
- Host prototype in `KyroRadioPremiumPolicyHostChecks.swift` covers convergence,
  retries, stale adds, explicit re-add, opt-out and malformed payloads. It
  neither encodes data to disk nor models transport entitlements, account
  isolation, cloud erasure, or an actual compare-and-set implementation.
  Those are acceptance gates before turning the service on.
