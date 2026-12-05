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
- Production Meilisearch enablement is owned by [Meilisearch Search Integration Audit](t3-thread://v2/6e4d805b-e1f7-4973-807d-c600bdfb8c2b/1f036047-d377-4eb3-91c7-1ef22d124b75); Phase 3 live relevance/latency waits on that thread reporting Meili ready.
- No simulator, physical device, IPA, or publication in this step.

## Related

- Build 8 audit: `docs/kyro-development/BUILD8-SEARCH-AND-PUSH.md`
