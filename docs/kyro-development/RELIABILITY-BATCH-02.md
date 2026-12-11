# iOS reliability batch 02: SQLite Sports candidate lookup

This batch measures the iOS disk-backed Sports path with the production
catalog actor and SQLite XMLTV reader. It does not touch playback, scores,
matching rules, the engine pin, the Build 22 schedule fix or Batch 01's date fix.

## Reproduce

```sh
bash scripts/run-sports-broadcast-ranking-host-checks.sh --sqlite-baseline
bash scripts/run-sports-broadcast-ranking-host-checks.sh --sqlite
```

Both optimized Swift host binaries build their own synthetic 100,015-channel
active catalog, a foreign active provider and an inactive generation, and a
6,002-programme SQLite guide. The baseline substitutes the Build 21 store
file only. Both use the current Batch 01 matcher. The workload keeps the
production search terms, per-page limits, deduplication, provider and hidden
category predicates, guide retrieval, index building and ranking. It mirrors
their composition rather than running the full iOS service. Neither input uses
a provider account, feed or real address.

“Cold” here means a reopened catalog and guide connection and first match,
with warmed OS filesystem caches. It does not simulate reboot or iOS launch.
Navigation and search timings cover host data work only; the main-actor
schedule timing covers aggregation and collapsed rows, not SwiftUI rendering.
No favorites synchronization, provider readiness, network, playback, touch,
first frame or device memory was measured. Report tail quantiles with sample
counts, not as an iPhone service level. The synthetic guide deliberately
contains more matching keys than join to a visible channel, to exercise
the three bounded lookup chunks.

## What the query plans showed

The old query planned `channel_order (provider=? AND generation=?)` and
evaluated `lower(trim(guide_id))` while walking active channels in provider
order. The raw `channel_guide` index was not a match for that expression.
On this workload the three guide-key chunks took 78.320 ms median. Leaving
the planner free to choose after adding an expression index still selected
the ordinal scan on the Mac SQLite engine. Use the normalized expression
index explicitly for this lookup; retain the raw index for exact-ID callers.

With the new index, SQLite seeks by provider, active generation and the
normalized expression, then sorts the matching rows within each chunk. The
original SQL normalization, active-generation join, hidden filters, ordinal
order, key chunking and cap stay in place. This change neither widens recall
nor adjusts ranking. It does not unify the existing SQLite and Swift
normalization rules for non-ASCII or non-space whitespace.

An offline backup of the old synthetic catalog took one normalized index
creation and a checkpoint in about 0.10 s with the host CLI. Its database
file grew from 61,956,096 to 67,317,760 bytes (5.1 MiB). Catalog open already
runs outside the iOS main actor, but existing users can still wait for
first open to finish; measure that migration and ongoing import cost on iPhone.
Reopen samples below are **after** index creation, not migration timings.

The baseline name lookup had its own FTS virtual-table list and still
used an ordinal scan; median 118.519 ms across the event's phrase pages.
Leave this path alone in this batch: an FTS-first rewrite should be tested
against both rare and dense prefixes, ordering, visibility and per-phrase
caps before changing it. The additional guide-window read was 2.901 ms
median in this fixture, not the main cost. The channel page and schedule
proxies do not justify changing view invalidation or navigation.

## Paired host results

MacBook Air M2, 8 GiB, Swift 6.4 `-O`, Apple SQLite 3.51, one paired run.
There were 242 guide candidate keys in the workload. Values are milliseconds;
percentiles use nearest rank (p99 is the maximum for 25 and 75 samples).

| Operation | n | Before p50 / p95 / p99 | After p50 / p95 / p99 |
|---|---:|---:|---:|
| Reopen catalog + guide and first event | 25 | 209.813 / 269.090 / 299.425 | 134.095 / 169.044 / 171.683 |
| Warm Sports end-to-end data preparation | 75 | 204.738 / 263.969 / 327.926 | 125.381 / 164.961 / 301.038 |
| Warm normalized guide-ID lookup (three chunks) | 100 | 78.320 / 102.165 / 124.332 | 0.326 / 0.356 / 0.400 |
| Warm Sports name pages + deduplication | 75 | 118.519 / 129.786 / 148.532 | 118.096 / 130.722 / 192.385 |
| Extra Sports window read on SQLite guide | 75 | 2.901 / 3.029 / 3.206 | 2.898 / 2.977 / 3.117 |
| Navigation proxy: first visible channel page | 100 | 0.097 / 0.104 / 0.120 | 0.098 / 0.104 / 0.121 |
| Search proxy: SQLite extraction + off-main ranking | 100 | 39.444 / 49.870 / 68.095 | 38.933 / 46.791 / 83.581 |
| Main-actor proxy: aggregate 1,200 schedule entries and build collapsed rows | 100 | 4.342 / 4.616 / 4.793 | 4.354 / 4.455 / 4.712 |

Warm end-to-end p95 fell **38%**. The warm tail still reached 301 ms; name
pages are the largest remaining measured cost. No improvement claim for the
unchanged search or navigation logic; p99 is noisy in these samples. All
workload checksums matched.

Five synthetic holdout events (three with labeled matches, two expected to
abstain): both versions retrieved **7/7** positive candidate feeds, had
offered precision **7/7** and recall **7/7**, and automatic-eligible precision
**6/6** and recall **6/7**. The fourth verified NFL feed was a lower-ranked
backup beyond the three automatic candidates, not a lost listing. Both
negative events abstained. Visible alternate and regional feeds stayed in the
set; neither hidden category, the foreign provider nor the inactive generation
leaked. This is five engineered cases, not production precision or provider
coverage. The next useful data is a dense/rare name-query comparison, an iOS
first-open/import check, and separately authorized provider-separated labels.

Verification: 16 SQLite checks per side, 128 general Sports checks (digest
`8900b992155cc1b0`), 41 channel/search checks and 766 Build 14 playback checks
passed. ShellCheck and `git diff --check` passed. No full iOS Release compile or
device/simulator run in this host batch. Local `main` started and ended at
`1f80b5c067b0965e1c8f72bd62971ee14b9b46e2`; work remains uncommitted and the
existing dirty changes and engine pin were preserved.

## Release gate

No IPA was requested or created. See the [Nullsign source decision](NULLSIGN-SOURCE-DECISION.md)
for component-by-component evidence, relinking requirements and the options
for the owner. Keep working on performance while the publication gate is held.
