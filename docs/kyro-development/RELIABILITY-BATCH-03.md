# iOS reliability batch 03: selective Sports name search

Batch 02 found that Sports name pages still walked the active SQLite catalog
in ordinal order after collecting FTS rowids. This batch changes only the
iOS Sports candidate-name queries. Ranked Live TV search, the manual picker,
channel navigation, match ranking, player startup and archive seeking retain
their existing paths.

## Query and rollback

- Use the existing FTS5 index and the same expression (exact tokens before
  the final prefix token, both name and category, same diacritic handling).
  At most 1,024 global postings qualifies for an FTS-first read. A bounded
  probe looks for one row beyond that threshold; it does not limit results.
  If the probe cannot prepare or step successfully, use the existing query.
- For selective terms, the FTS cursor leads a `CROSS JOIN`; SQLite fetches
  rows by primary rowid and sorts eligible rows by provider ordinal. Broad
  prefixes retain the previous ordinal-first `rowid IN` query, so a small
  first page does not have to fetch and sort the full posting list. The
  global probe includes other providers and staged generations; a false
  dense classification affects speed only.
- Provider, active generation, hidden categories, filters, ordinals and
  limits are applied before returning rows. The Sports service still checks
  readiness and visibility and builds candidates with the old caps and
  deduplication. No schema migration, backfill or data rewrite for this batch.
  Disable the Sports opt-in to roll back on the same catalog, without
  discarding caches or reverting the Batch 02 guide index.

## Reproduce

```sh
bash scripts/run-sports-broadcast-ranking-host-checks.sh --sqlite-name
```

One optimized Swift binary runs as two processes (old plan vs adaptive plan)
with identical synthetic catalogs, guides, rankings, and Batch 02 index.
Probe cases include a rare team, a 2,000-posting ESPN prefix, a roughly
98,000-posting Channel prefix, and the threshold boundary. The test compares
full ordered channel rows and explicitly checks provider, generation, hidden
categories, and category-only postings. Neither run queries a real service.

The reopened condition opens both SQLite stores per sample, with OS cache
already warm; it is not phone startup. Navigation proxies measure only local
data preparation. The category summary groups the catalog in the SQLite
actor, then iOS projects the small summary array on the main actor. The
schedule proxy performs date aggregation and disclosure-row preparation on
the main actor; it does not measure SwiftUI invalidation, layout, gesture
latency, or first usable frames. The ranked-search proxy includes off-main
ranking but not input debounce, display or network.

## Paired host results

MacBook Air M2, 8 GiB, Swift 6.4 `-O`; 100,024 active channels and 6,002 guide
programmes. One paired run; values in milliseconds, nearest-rank percentiles.

| Operation | n | Before p50 / p95 / p99 | After p50 / p95 / p99 |
|---|---:|---:|---:|
| Reopen catalog + guide and first match | 25 | 132.245 / 170.874 / 301.854 | 11.636 / 12.489 / 12.918 |
| Warm Sports candidate prep and ranking | 75 | 127.380 / 164.986 / 173.750 | 9.495 / 12.807 / 13.772 |
| Sports name pages + deduplication | 75 | 119.263 / 155.479 / 190.718 | 2.196 / 5.063 / 6.371 |
| Rare Buffalo page | 75 | 6.969 / 7.208 / 20.224 | 0.110 / 0.121 / 0.126 |
| Dense ESPN page | 75 | 1.201 / 1.278 / 8.524 | 1.317 / 2.492 / 2.948 |
| Dense Channel page | 75 | 11.028 / 11.696 / 12.401 | 12.371 / 13.652 / 14.708 |
| Normalized guide-key lookup | 100 | 0.339 / 0.358 / 0.383 | 0.329 / 0.527 / 0.559 |
| Additional SQLite guide-window read | 75 | 2.925 / 3.949 / 5.201 | 3.060 / 3.892 / 6.181 |
| Navigation: first visible channel page | 100 | 0.099 / 0.107 / 0.115 | 0.104 / 0.122 / 0.161 |
| Navigation: aggregate category summaries in SQLite | 25 | 65.566 / 90.678 / 291.933 | 76.331 / 132.400 / 296.520 |
| Search: extract ESPN candidates and rank off main | 100 | 39.872 / 49.277 / 75.874 | 43.723 / 62.627 / 81.875 |
| Main actor: aggregate 1,200 schedule items and project collapsed rows | 100 | 4.434 / 4.521 / 4.730 | 4.573 / 4.960 / 5.231 |

Sports name work p95 fell **97%** and warm Sports data prep p95 **92%**.
As expected, the new dense-path probe adds work: the median Channel page cost
1.34 ms more. The normal ranked search and category SQL are unchanged; their
differences do not establish regressions or gains. The category query's
292–297 ms observed maximum is worth further investigation: the actor keeps
it off main, but it can delay screen readiness or other queries on that
actor. Measure cold category readiness, repeated refresh/hidden-state
invalidation and actual main-thread frames before changing the UI. Within
the Sports path, measure the repeated 3 ms guide-window reads and service
readiness before rearranging them.

The query plan changed from ordinal index plus FTS list to FTS scan, rowid
fetch, provider/generation check and a sort for selective terms. The closed
catalog was exactly **68,751,360 bytes** for both runs. Whole-process maximum
RSS (includes fixture creation) was **36.7 / 35.6 MiB**, before/after; not a
device memory claim. All measured workload checksums agreed.

## Held-out labels

Both paths passed 42 SQLite checks each on eight engineered events (five
positive, three negative). Candidate recall **10/10**; offered precision and
recall both **10/10**; automatic-eligible precision **9/9**, recall **9/10**.
Offered and automatic-eligible positive-event coverage were both **5/5**;
negative offers **0/3**. The tenth feed was an NFL backup not in the three
automatic-eligible slots. The added cases cover NHL diacritics, a category-only
posting, a hidden feed, replay/wrong opponent, WTA surnames and a wrong tennis
opponent. These are not provider-separated real lineups; do not infer the
production precision target or live stream availability.

Verification: 42 SQLite checks per path, 128 general Sports checks (digest
`8900b992155cc1b0`), 41 channel/search checks and 766 Build 14 playback checks
passed. ShellCheck, `git diff --check` and syntax parsing of both changed
production Swift files for arm64 iOS passed. No full Xcode Release compile or
device/simulator run. Local `main` started and ended at
`1f80b5c067b0965e1c8f72bd62971ee14b9b46e2`; the Build 22 and prior reliability
changes remain local, uncommitted, and the AetherEngine pin is unchanged.

## Release gate

No IPA in this host batch. The [Nullsign source decision](NULLSIGN-SOURCE-DECISION.md)
specifies source, notices and relinking materials for the public path and
the alternative of not conveying new builds. Neither option was applied here.
