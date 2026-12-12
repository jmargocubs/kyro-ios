# Sports Intelligence 2.0 — iOS port

Reference: Kyro X tvOS Build 17, `4711e920902184f70c1df414b9c32893c26e3e69`.
Starting iOS source: `358b1fe78f8c5cd9ba4c808ad189d3d8c7c6052f`,
above published Build 24. This is development work, not a release.

## Autoplay rejection audit

[Per-case inventory, fixed sufficiency rubric and paired measurements](SPORTS-AUTO-REJECTION-AUDIT.md). The audited policy recovered seven safely supported automatic selections without promoting any negative on the frozen or independent multi-feed slates; stronger provider evidence is still needed for the remaining abstentions.

## Batch 5: rolling 48-hour discovery and Notify Me

- The iOS Sports Hub now derives a collapsed **Find Streams · Next 48 Hours**
  shortcut from timestamped scheduled events already in the selected leagues'
  loaded schedule windows. It makes no additional schedule requests, excludes
  live/final/unknown/TBD events and preserves the original day/filter layout.
- Upcoming lookup prewarming considers the next 48 hours, caps work at six
  events and retains only process-local candidate/index inputs keyed by event
  identity/signature and provider/catalog/guide revision. Cache expiry adapts
  as kickoff approaches (30 minutes beyond two hours, five minutes within two
  hours, one minute within 15 minutes), with a foreground rewarm. It never
  stores a playback decision or changes Live Now's strict gate.
- Event Details exposes a separate upcoming Streams sheet. Fresh,
  event-specific guide matches are marked **Scheduled in guide · event-specific
  · stream unverified**; stale, weak and broadcaster-only leads remain
  explicitly **unconfirmed**. Hidden categories are filtered at presentation.
  The sheet has no playback action and does not claim that a stream works.
- Reused Build 151's permission-gated, one-time local game reminder, event deep
  link, deduplication, cancellation and schedule-based rescheduling. The menu
  now says **Notify Me**, keeps the existing 0/15/30/60-minute lead choices, and
  says schedule updates in the background are best-effort. No feed-discovery
  push or guaranteed schedule-change alert was added; iOS chooses whether and
  when to grant background refresh.
- New Sports host regressions cover the 48-hour boundary, deduplication,
  adaptive cache expiry, revision invalidation, and expected-vs-unconfirmed
  feed presentation. Existing notification host checks already cover lead
  choices, route planning, category gates and moved/postponed games; added a
  pure authorization decision check for allow/request/denied states. The Sports
  suite passed **220** checks and the focused notification suite passed **132**.
  The broader Build 151 regression chain later failed at an unrelated Build
  144 podcast coalescing precondition (`refreshes are coalesced`). The iOS
  view/store syntax parse passed before the final permission-decision helper
  edit; the notification host compiler covers that helper. No Xcode target
  build, simulator or device run was performed.

### Provider utility audit (limited)

The local Keychain-backed `kyro-iptv-test` utility authenticated successfully,
reported 27,030 catalog rows, and returned bounded `schedule --hours 48`
samples: 104 NHL and 15 UFC guide-listing rows across at most eight selected
name-matched channels per search; the selected NBA/NFL/MLB/ATP/WTA/EPL queries
returned no rows. These are listing rows, not distinct events or provider-wide
coverage. Its name-only `match` query returned its 50-row cap for three fixture
titles; it is not the iOS production matcher or EPG evidence. No positive or
negative precision, recall, Top-1/Top-3 or autoplay denominator can be inferred.
The utility disables TLS hostname and certificate verification, so further
authenticated EPG probing was stopped. Fix and verify that utility before
additional account queries. No credentials or raw provider records are in this
document.

## Batch 4: explicit local match feedback and cached feeds

- Sports Hub's existing Other Feeds sheet uses the current playback context, not a fresh catalog search. Strong candidates and possible feeds remain separate. Advisory rows from a different provider/catalog/guide generation cannot retune the player. Both types still use the existing player-picker retune route; catch-up and Return to Live were not changed.
- A swipe/accessibility action or the separate current-feed confirmation button is the only way to remember a match. Playing and successfully switching never confirm it. Stored feedback only reorders existing advisory rows within the same event signature and provider; conflicting current guide evidence is not boosted or confirmed. It cannot create a candidate, change identity quality, or add a stream to autoplay.
- Feedback persists a salted key, timestamp and structural evidence-gap code only. No provider URL, channel title or event identifier is written in raw form or sent off-device. Records stop influencing results at six hours, are pruned on load or when saving new feedback, and are capped at 48. Individual confirmation and evidence can be removed together; Sports Settings can clear all feedback independently of playback history.
- Resolution and frame rate retain the existing measured/listed distinction. Language and on-screen home/away labels require explicit listing text; location and regional-network affiliation alone do not add a feed label.

**Batch 4 host evidence:** 204 Sports checks passed. Coverage remained 106/109 and correct autoplay remained 64/109, with 0/74 false automatic selections and 8/74 remaining false manual leads on the shared synthetic labels. The separate cross-sport slate stayed 4/4 Top-1, Top-3 and auto, plus an abstention on its shared-only event. The new tests exercise scoped persistence, erasure, expiry, capacity, label evidence and the real coordinator with a fake retune driver. They do not exercise SwiftUI gestures or a hardware decoder.

| Catalog | Index build | Warm legacy p50/p95 | Warm v2 p50/p95 |
|---|---:|---:|---:|
| 5k | 23.16 ms | 0.201/0.207 ms | 0.775/0.802 ms |
| 10k | 43.48 ms | 0.204/0.216 ms | 0.780/0.809 ms |
| 20k | 91.41 ms | 0.202/0.209 ms | 0.788/0.901 ms |
| 40k | 178.15 ms | 0.197/0.216 ms | 0.759/0.789 ms |

Sparse fixtures, 40 warm samples per configuration. Process peak RSS was 129.4 MiB, not index-only or device memory. This batch did not optimize matcher performance; the 40k median matched the prior 0.759 ms result and the 20k tail varied. Next: independent production-shaped provider slates, false advisory audit, validation of explicit UFC segment and NASCAR session metadata, and full app compile/owner acceptance when permitted. On the Mac there was about 10 GiB free; app/UI integration was parsed for the iPhone target but not built or executed. The published Build 24 was not changed.

## Batch 3: extended schedules and upcoming lookup warming

- Sports Hub's **More Sports Schedules** disclosure connects the pinned
  tvOS route choices for UFC, Formula 1 and NASCAR Cup to the iOS schedule.
  NCAAB already has a normal schedule route; it is not fetched twice. Only
  opening the disclosure, changing sport or refreshing requests a snapshot.
  There is no added polling or media discovery for these rows.
- The parser uses per-competition dates and status. A confirmed live session
  requires a known session label, a valid zoned time, a fresh snapshot and
  explicit in-progress status. The observed [UFC payload](https://site.api.espn.com/apis/site/v2/sports/mma/ufc/scoreboard)
  omitted main/prelim metadata; it is not inferred from weight class or
  order. [F1](https://site.api.espn.com/apis/site/v2/sports/racing/f1/scoreboard)
  distinguishes qualifying, practice and race; the sampled
  [NASCAR endpoint](https://site.api.espn.com/apis/site/v2/sports/racing/nascar-premier/scoreboard)
  lacked an explicit session type. Unknown sessions remain informational.
  This does not wire an automatic playback route for extended sports.
- The visible Sports Hub can prepare up to two upcoming events within two
  minutes. Work is sequential against an already-ready SQLite generation;
  guide reads and index construction use utility priority, and the view task
  cancels on context changes. Cache entries expire after two minutes and
  require the same provider, catalog and guide revisions and schedule
  identity. Only candidate lookup inputs are reused; a live tap still
  evaluates current evidence and ranking. No scheduled event gains playback
  permission by entering the cache.
- For singles, a live, fresh and tightly timed guide summary can now
  corroborate two exact full-name sides only when the primary title names
  the tournament and the channel matches the independent listed
  broadcaster. Wrong stations, stale guides and initials stay manual.
  Suppress contradictory zoned-time annotations only when each fragment
  can be read, not when a string merely looks ambiguous.

Explicit scoped confirmation and local miss telemetry remain open. They
should use real, redacted provider labels and remain advisory-only. Keep
upcoming warming separate from such confirmation and from the live queue.

**Batch 3 host results:** 190 Sports checks passed. In the frozen corpus,
positive discovery remained 106/109, true automatic selection 64/109 and
false automatic selection 0/74. False manual leads fell from 18 to 8:
all eight are near-name collisions with insufficient distinguishing
metadata, so those leads remain explicitly manual. A separate singles
summary fixture recovered one automatic feed, with abstention for stale
guide, wrong tournament or opponent, initials, and the wrong station.

The new independent slate used 19 feeds across NFL, NBA, NHL, soccer and
MLB. Top-1 and Top-3 were 4/4 on positive events, with four correct
automatic events and no false automatic selection. The fifth event had
only a shared guide assignment and received no automatic selection.
These are synthetic fixtures, not verified coverage for the owner's lineup.

| Catalog | Index build | Warm legacy p50/p95 | Warm Batch 3 p50/p95 |
|---|---:|---:|---:|
| 5k | 23.71 ms | 0.194 / 0.206 ms | 0.754 / 0.770 ms |
| 10k | 42.75 ms | 0.198 / 0.204 ms | 0.769 / 0.775 ms |
| 20k | 88.37 ms | 0.198 / 0.204 ms | 0.769 / 0.781 ms |
| 40k | 175.45 ms | 0.200 / 0.216 ms | 0.759 / 0.787 ms |

The clock prefilter avoids regex parsing for slot labels without times.
The sparse 40k median was 0.048 ms lower than the prior Batch 2 run,
but still about 0.56 ms slower than legacy in this run; this comparison
does not isolate the prefilter. Whole-process peak RSS was 116.3 MiB,
not index-only or device memory. No new SQLite timing was measured.
XcodeGen and integration syntax parsing passed; app target and device
validation were not run.

## Batch 2: exact tennis and session identity

- Dedicated tennis slots can enter the automatic queue only when the
  event is live, the tournament matches, one unambiguous zoned kickoff
  agrees, and the two sides resolve uniquely. Singles require at least
  one full name and do not use initials to disambiguate shared surnames.
  Doubles require both partners on each side; order can vary. A fresh,
  currently airing doubles guide row must explicitly identify both pairs.
  Unknown or ambiguous identities stay manual.
- A parsed timestamp that contradicts the scheduled start can suppress a
  manual event lead. Unparsed, conflicting or missing annotations still
  cannot prove autoplay. Do not suppress every spelling collision: some
  positive and negative fixture rows have identical listing text.
- Ported pure classifiers for NCAAB, UFC and F1/NASCAR. They check
  cross-sport conflicts, main card versus prelims, and race versus
  practice/qualifying, with current guide or zoned kickoff evidence.
  They do not add UFC/F1/NASCAR schedule routes, preferences, or automatic
  playback. Existing NCAAB routing is unchanged; boxing is unverified.
- The advisory scorer reuses the match's participant context rather than
  rebuilding aliases. The SQLite comparison now includes a host variant
  with selective name lookup, canonical terms and reused guide rows, the
  same choices the iOS lookup makes. No production provider data is used.

**Batch 2 host results:** On the 183 frozen reference labels, positive
coverage stayed at 106/109; true automatic queues rose from 52/109 to
64/109, false automatic queues stayed at 0/74, and false manual leads fell
from 34/74 to 18/74. The remaining false leads are 10 mixed-timestamp slots
and eight near-name collisions. Some collisions are indistinguishable from
positive rows by title alone. The 45 positive automatic abstentions include
eight each of expired guide, summary-only, typo-only and undated slots.
Do not infer live-provider precision from these labels.

An independent synthetic tennis slate used 11 competing feeds across three
positive events and one negative. Top-1 and Top-3 rose from 2/3 to 3/3 and
automatic event coverage rose from 0/3 to 3/3, with no false automatic feed.
This is a targeted test, not the tvOS 48-event slate or real provider data.

| Catalog | Index build | Warm legacy p50/p95 | Warm Batch 2 p50/p95 |
|---|---:|---:|---:|
| 5k | 21.29 ms | 0.198 / 0.255 ms | 0.773 / 0.808 ms |
| 10k | 43.90 ms | 0.207 / 0.237 ms | 0.764 / 0.810 ms |
| 20k | 86.30 ms | 0.193 / 0.201 ms | 0.754 / 0.765 ms |
| 40k | 174.08 ms | 0.206 / 0.219 ms | 0.807 / 0.820 ms |

The 40k sparse warm median is still about 0.60 ms slower than legacy and
essentially unchanged from Batch 1's 0.792 ms. This run includes advisory
retrieval/ranking and stricter evidence checks, not an isolated timing for
either. Whole-process peak RSS was 130.4 MiB, not index-only or device RSS.

Run `bash scripts/run-sports-broadcast-ranking-host-checks.sh --sqlite-intelligence`
for the production-shaped SQLite proxy. On 100,024 local synthetic channels:
warm catalog-to-rank p50/p95 **8.055/8.168 ms**, of which the separately sampled
name-page workload was **2.290/2.399 ms**. A broad single “Channel” query took
12.119 ms median. The prior 124.6 ms proxy used nonselective paging and did not
reuse the guide rows; it is not evidence of a runtime speedup here. The
selective suite passed all 55 checks: 10/10 labeled feeds retrieved/offered,
2/2 automatic candidates correct on a different eight-event synthetic slate.
The app target and physical playback were not tested.

## What iOS already owns

The iOS Sports Hub draws on ESPN and Sleeper, maps league-specific models,
and uses the selected provider's visible channels and prepared guide window.
SQLite retrieves bounded event candidates before index construction; this
is different from the tvOS corpus's resident full-catalog setup. The iOS
playback coordinator already holds an event context, a bounded sequential
auto queue and an Other Streams sheet. Stream playback observations (such
as resolution and past startup outcomes) are not confirmation of event
identity. Keep the Rooms navigation, player, archive and Return to Live.

## First parity batch

- Canonical broadcaster identities and aliases feed local candidate
  retrieval. Names such as ESPN+ and CBS Sports Network do not inherit
  the parent network's authority. Guide summaries can corroborate a
  current team event only with both strong names, tight timing, a fresh
  guide, a matching named broadcaster and no detected conflict.
- Exact match evaluation remains separate from advisory rank. A bounded
  length-bucket lookup supplies spelling leads; a local trigram score
  and identity evidence order manual leads even when exact feeds exist.
  Broadcaster-only and fuzzy leads are not automatic playback candidates.
  Unzoned or undated dedicated slots remain manually selectable. Doubles
  and duplicate-surname tennis stay conservative pending exact identities.
- The live association cache holds at most 48 results for up to 30 seconds,
  with a shorter expiration at the end of an automatic candidate's guide
  programme. Event signature, provider and catalog/guide generations, and
  ranking input must agree. It uses existing Live Now concurrency; it does
  not add network calls, future-slate polling or a persistent provider cache.
- The discovery sheet distinguishes unavailable, uncertain and no-result
  states without changing the player or archive path. Candidate visibility
  still follows provider and hidden category rules. Other Streams uses its
  existing event context and retune action, with a distinct manual-only
  section for cached leads; broadcaster-only channels stay in discovery.
- One guide listing for distinct station names in the queried projection
  is advisory only. Quality variants of one station are not counted as
  different stations. This is not cross-slate exclusivity and cannot prove
  what happens outside the bounded candidate projection.

## Reusable architecture and remaining integration

Keep models and labels (identity/aliases, schedule revisions, raw evidence,
gate reasons, deterministic scores, advisory rank, bounded cache and
fixture truth) independent of platform UI and playback. Platform adapters
own source health, catalog queries, actual station visibility, guide
freshness, playback attempts and presentation. Do not import tvOS pickers
or its playback engine to share matching.

1. Expand the exact tennis and multi-feed tests to provider-labeled slates.
   Check shared guide
   IDs, regional aliases, exclusivity and incomplete/fresh cross-slate
   evidence before claiming automatic coverage.
2. Wire the extended sport adapters to iOS schedule data with authoritative
   session and start-time metadata rather than guessing from a network name.
   Boxing remains unverified. Treat postponements, doubleheader numbers
   and unknown kickoff as gate inputs, never ranking overrides.
3. Verify the current Other Streams labels and evidence against real
   resolution/fps, home/away, alternate language and broadcaster data.
   Add provider/event confirmation only when the identity is sufficiently
   scoped. Learning must be explicit, reversible, bounded, local and
   advisory-only; playing a feed is not confirmation. Keep diagnostics
   sanitized and local.
4. Measure SQLite projected candidates separately from resident-index host
   tests. Verify warmed generation changes, wrong-station reuse, hidden
   categories, and no extra network requests. Real provider coverage and
   iPhone switching/catch-up need owner-approved inputs and device tests.

## Mac host evidence

Run `bash scripts/run-sports-broadcast-ranking-host-checks.sh --benchmark`.
The optimized run passed **147** assertions and kept the legacy ranking
digest `8900b992155cc1b0`. The ported tvOS synthetic inputs are 183
single-channel labels (109 positive, 74 negative). On iOS, the existing
matcher versus the new policy produced:

| Measure | Existing | New |
|---|---:|---:|
| Positive candidate coverage (one-channel Top-1/3 ceiling) | 98/109 | 106/109 |
| True automatic queues on positive labels | 78/109 | 52/109 |
| False automatic queues on negative labels | 34/74 | 0/74 |
| Negative labels still offered as leads | 34/74 | 34/74 |

Reduced automatic recall is deliberate: same-teams stale, conflicting or
unzoned slots no longer get an automatic attempt. They remain possible
manual leads, not confirmed matches. Zero false autos on these fixtures does
not establish real-world precision. These are not the tvOS 48-event
multi-channel Top-1/3 results, and the 52/109 figure is not comparable to
the tvOS frozen or held-out autoplay percentages. The iOS-specific
corroboration fixture separately recovered one exact, fresh broadcaster
summary match and abstained on stale, conflicting and wrong-network cases.

| Catalog | Index build | Warm existing p50/p95 | Warm new p50/p95 |
|---|---:|---:|---:|
| 5k | 22.22 ms | 0.194 / 0.204 ms | 0.788 / 0.818 ms |
| 10k | 42.73 ms | 0.196 / 0.207 ms | 0.801 / 0.842 ms |
| 20k | 86.53 ms | 0.195 / 0.214 ms | 0.789 / 0.817 ms |
| 40k | 178.82 ms | 0.197 / 0.216 ms | 0.792 / 0.816 ms |

Forty samples per configuration, with the index reused, one event and
deliberately sparse relevant names. Whole-process peak RSS was 124.2 MiB
across all fixtures, not an index-only measurement or iPhone memory result.
No provider or network calls ran. Cache hit/expiry/generation behavior was
asserted, not timed. These timings do not predict device latency, SQLite
candidate lookup cost, busy-slate matching or actual playback startup.

Separately, `--sqlite` passed all 16 catalog/visibility checks with the
existing deterministic policy, including five synthetic held-out events
(7/7 candidate retrieval and 0/2 negative event offers). Its warm
catalog-to-rank p50/p95 was 124.6/165.3 ms; name pages plus dedup alone were
118.2/178.7 ms in a separate sample. This is the stronger lead for the next
performance batch than optimizing the sub-millisecond resident-index match.
It does not exercise the app's LiveTVService integration.

Full unsigned Release compile was deferred: the Mac had about 11 GiB
available versus the 20–25 GiB previously needed to complete a release
compile reliably. The modified integration/UI sources passed Swift syntax
parsing, not app target type checking. XcodeGen regenerated the project;
all 766 Build 14 playback checks passed. No IPA, device, simulator, push,
publication or tvOS write was performed.
