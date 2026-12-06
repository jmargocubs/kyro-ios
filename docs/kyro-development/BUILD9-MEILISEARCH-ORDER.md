# Build 9: Meilisearch server-order bypass (Kyro iOS)

## Client change

When a catalog search page reports `search_diagnostics.provider == meilisearch` with an empty `fallback_reason`, iOS keeps the server's item order and total. Build 8 `KyroSearchMatch` ranking still runs for Postgres, missing diagnostics, and Meili fallback responses.

- `CatalogSearchOrderPolicy` decides the bypass.
- `CatalogListPage` carries `searchDiagnostics` through to `SearchViewModel`.
- Top Results keeps the first two server titles, then strong local podcast/channel/radio hits.
- The Movies & TV group is pinned at `.word` under Meili so cast/keyword/year hits remain visible while an exact channel can still lead.
- People, Requests, Live TV, radio and podcasts keep their existing local behavior.
- tvOS already sets `usesTitleRelevance = false` and was left unchanged.

## Validation so far

- Commit: `e48358cf` (`feat(search): trust Meilisearch catalog order when diagnostics confirm it`).
- `bash scripts/run-rooms-host-checks.sh` — 88 checks passed (includes order-policy cases).
- Generic unsigned iOS Release build (`CODE_SIGNING_ALLOWED=NO`, `-jobs 2`) — **BUILD SUCCEEDED**.
- Production Meilisearch enablement owned by [Meilisearch Search Integration Audit](t3-thread://v2/6e4d805b-e1f7-4973-807d-c600bdfb8c2b/1f036047-d377-4eb3-91c7-1ef22d124b75): Phase 1 complete (`ENABLE_MEILISEARCH=true`, 1 GiB / 2 threads, 94,459 docs, `isIndexing=false`).
- No simulator, physical device, IPA, or publication in this step.

## Phase 3 — live API comparison (2026-12-06)

Probed production Silo on the VPS loopback (`http://127.0.0.1:18090`) with the app’s Search “All” scope (`type=video_with_episodes`), profile `0f571ef9-0467-44ad-9feb-a3e29533eb58`. Capabilities: `state=available`, `provider=meilisearch`. Every probe returned `search_diagnostics.provider=meilisearch`, `mode=keyword`, `semantic_used=false`, and no `fallback_reason` field (absent → empty for the iOS bypass).

Postgres baseline was measured on the same host/scope before Meili was enabled (Meili Audit thread). Meili latencies below are best of two consecutive rounds after a warm first hit where applicable.

| Query | Postgres first / total / ~median ms | Meili first / total† / best ms | Notes |
|---|---|---|---|
| `classic christmas` | The Christmas Classic / 1 / 83 | The Christmas Classic / 1 / 35 | Same top hit |
| `tom hanks` | To Wong Foo… / 1 / 69 | **Forrest Gump** / 11 / 82 | Cast search works; Postgres missed cast |
| `dune 2021` | Dune / 11 / 46 | Dune (2021) / 2 / 63 | Year+title still leads |
| `intersellar` | Interstellar / 1 / 63 | Interstellar / 4 / 63 | Typo still resolves |
| `marvel` | Captain Marvel / 99 / 80 | Captain Marvel / 11 / 98 | Same first title |
| `batman` | Batman / 67 / 77 | Batman (1989) / 11 / 83 | Franchise titles lead |
| `christmas` | A Very Merry Bridesmaid / 498 / 61 | A Christmas Prince: The Royal Baby / 11 / 283 | Broader set; Meili slower but still sub-second |

† Meili responses for broad queries often report `total=11` with `total_exact=false` while returning 10 rows (`limit=10`). That is estimated/windowed total behavior, not a missing-index failure. Top-title order is what the iOS bypass trusts.

Host after probes: ~8.3 GiB available RAM, ~48 GB free disk. Silo container healthy. No IPA and no physical-device work.

## Related

- Build 8 audit: `docs/kyro-development/BUILD8-SEARCH-AND-PUSH.md`
