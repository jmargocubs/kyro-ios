# Sports autoplay rejection audit (iOS)

## Fixed evidence rubric
Judged independently of matcher output. A positive has sufficient evidence if its fixture supplies:

- A current, station-specific guide near the event start with an exact matchup, including unambiguous schedule codes, fully rendered player names in either order, or the fixture's distinct tennis surnames; or
- A dedicated slot with both identifiable participants and an agreeing dated, zoned kickoff; tennis also needs the tournament. An expired or unrelated guide overlay adds no evidence and does not erase a dedicated slot's own evidence.

The rubric excludes description-only cases without broadcaster/identity corroboration, expired guide-only cases, undated or unzoned slots, double typo leads, generic finals without a tournament and both-initial slots with no independent feed evidence. This fixes **71 sufficient positives out of 109 before scoring** (48 full/reverse/refresh-due guide or dedicated dated/expired-overlay/unrelated-overlay cases, 16 short/alternate guide cases, six additional zoned tennis rows, one localized soccer guide). The frozen inputs are synthetic and single-channel. In particular, they do not demonstrate that real providers correctly assign unique guide IDs or trustworthy league categories.

## Baseline per-case inventory

One row for every covered-but-not-auto positive (42), uncovered positive (3) and false advisory negative (8). **Headline evidence** is the legacy parser's count of strong sides, explicit pair and veto; the first candidate may instead be supported by a description or fuzzy lookup. All rows were emitted by the iOS host harness.

| Sport | Fixture | Baseline | Source | Headline evidence | Root cause | Decision |
|---|---|---|---|---|---|---|
| nfl | short-guide | covered-manual | guide | strong=0, both=true, matchup=true, veto=false | Weak aliases only despite exact schedule codes; station-specific current guide and explicit league corroborate. | Actionable |
| nfl | summary-only | covered-manual | guide | strong=0, both=false, matchup=false, veto=false | Generic headline plus description; no event broadcaster or independent channel identity supplied. | Abstain |
| nfl | expired-guide | covered-manual | guide | strong=2, both=true, matchup=true, veto=false | 48-hour-old guide; no independent current slot identity. | Abstain |
| nfl | undated-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Participant pair only; no trustworthy zoned kickoff or airing programme. | Abstain |
| nfl | two-typos | covered-manual | channelName | strong=0, both=false, matchup=false, veto=true | No exact side identity or verified timing; overlaps a labeled negative surface form. | Abstain |
| nfl | near-name-negative | false-lead | channelName | strong=0, both=false, matchup=false, veto=true | Weak two-sided spelling similarity without timing; cannot tell this feed from a positive by that signal. | Manual false positive |
| nba | short-guide | covered-manual | guide | strong=0, both=true, matchup=true, veto=false | Weak aliases only despite exact schedule codes; station-specific current guide and explicit league corroborate. | Actionable |
| nba | summary-only | covered-manual | guide | strong=0, both=false, matchup=false, veto=false | Generic headline plus description; no event broadcaster or independent channel identity supplied. | Abstain |
| nba | expired-guide | covered-manual | guide | strong=2, both=true, matchup=true, veto=false | 48-hour-old guide; no independent current slot identity. | Abstain |
| nba | undated-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Participant pair only; no trustworthy zoned kickoff or airing programme. | Abstain |
| nba | two-typos | covered-manual | channelName | strong=0, both=false, matchup=false, veto=true | No exact side identity or verified timing; overlaps a labeled negative surface form. | Abstain |
| nba | near-name-negative | false-lead | channelName | strong=0, both=false, matchup=false, veto=true | Weak two-sided spelling similarity without timing; cannot tell this feed from a positive by that signal. | Manual false positive |
| collegeFootball | summary-only | covered-manual | guide | strong=0, both=false, matchup=false, veto=false | Generic headline plus description; no event broadcaster or independent channel identity supplied. | Abstain |
| collegeFootball | expired-guide | covered-manual | guide | strong=2, both=true, matchup=true, veto=false | 48-hour-old guide; no independent current slot identity. | Abstain |
| collegeFootball | undated-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Participant pair only; no trustworthy zoned kickoff or airing programme. | Abstain |
| collegeFootball | two-typos | covered-manual | channelName | strong=0, both=false, matchup=false, veto=true | No exact side identity or verified timing; overlaps a labeled negative surface form. | Abstain |
| collegeFootball | near-name-negative | false-lead | channelName | strong=0, both=false, matchup=false, veto=true | Weak two-sided spelling similarity without timing; cannot tell this feed from a positive by that signal. | Manual false positive |
| mlb | short-guide | covered-manual | guide | strong=0, both=true, matchup=true, veto=false | Weak aliases only despite exact schedule codes; station-specific current guide and explicit league corroborate. | Actionable |
| mlb | summary-only | covered-manual | guide | strong=0, both=false, matchup=false, veto=false | Generic headline plus description; no event broadcaster or independent channel identity supplied. | Abstain |
| mlb | expired-guide | covered-manual | guide | strong=2, both=true, matchup=true, veto=false | 48-hour-old guide; no independent current slot identity. | Abstain |
| mlb | undated-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Participant pair only; no trustworthy zoned kickoff or airing programme. | Abstain |
| mlb | two-typos | covered-manual | channelName | strong=0, both=false, matchup=false, veto=true | No exact side identity or verified timing; overlaps a labeled negative surface form. | Abstain |
| mlb | near-name-negative | false-lead | channelName | strong=0, both=false, matchup=false, veto=true | Weak two-sided spelling similarity without timing; cannot tell this feed from a positive by that signal. | Manual false positive |
| nhl | short-guide | covered-manual | guide | strong=0, both=true, matchup=true, veto=false | Weak aliases only despite exact schedule codes; station-specific current guide and explicit league corroborate. | Actionable |
| nhl | summary-only | covered-manual | guide | strong=0, both=false, matchup=false, veto=false | Generic headline plus description; no event broadcaster or independent channel identity supplied. | Abstain |
| nhl | expired-guide | covered-manual | guide | strong=2, both=true, matchup=true, veto=false | 48-hour-old guide; no independent current slot identity. | Abstain |
| nhl | undated-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Participant pair only; no trustworthy zoned kickoff or airing programme. | Abstain |
| nhl | two-typos | covered-manual | channelName | strong=0, both=false, matchup=false, veto=true | No exact side identity or verified timing; overlaps a labeled negative surface form. | Abstain |
| nhl | near-name-negative | false-lead | channelName | strong=0, both=false, matchup=false, veto=true | Weak two-sided spelling similarity without timing; cannot tell this feed from a positive by that signal. | Manual false positive |
| atp | alternate-guide | uncovered | none | strong=2, both=true, matchup=false, veto=true | Comma in surname-first name splits the title; exact complete players in the current guide support recovery. | Actionable |
| atp | summary-only | covered-manual | guide | strong=0, both=false, matchup=false, veto=false | Generic headline plus description; no event broadcaster or independent channel identity supplied. | Abstain |
| atp | expired-guide | covered-manual | guide | strong=2, both=true, matchup=true, veto=false | 48-hour-old guide; no independent current slot identity. | Abstain |
| atp | undated-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Participant pair only; no trustworthy zoned kickoff or airing programme. | Abstain |
| atp | two-typos | covered-manual | channelName | strong=0, both=false, matchup=false, veto=true | No exact side identity or verified timing; overlaps a labeled negative surface form. | Abstain |
| atp | near-name-negative | false-lead | channelName | strong=0, both=false, matchup=false, veto=true | Weak two-sided spelling similarity without timing; cannot tell this feed from a positive by that signal. | Manual false positive |
| atp | 24h-unzoned-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Clock lacks timezone; cannot corroborate the schedule. | Abstain |
| atp | bare-finals | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Ambiguous finals header omits tournament identity; zoned time alone is insufficient. | Abstain |
| atp | both-initials | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Both sides have initial-only given names; no listed broadcaster or independent corroboration. | Abstain |
| wta | alternate-guide | uncovered | none | strong=2, both=true, matchup=false, veto=true | Comma in surname-first name splits the title; exact complete players in the current guide support recovery. | Actionable |
| wta | summary-only | covered-manual | guide | strong=0, both=false, matchup=false, veto=false | Generic headline plus description; no event broadcaster or independent channel identity supplied. | Abstain |
| wta | expired-guide | covered-manual | guide | strong=2, both=true, matchup=true, veto=false | 48-hour-old guide; no independent current slot identity. | Abstain |
| wta | undated-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Participant pair only; no trustworthy zoned kickoff or airing programme. | Abstain |
| wta | two-typos | covered-manual | channelName | strong=0, both=false, matchup=false, veto=true | No exact side identity or verified timing; overlaps a labeled negative surface form. | Abstain |
| wta | near-name-negative | false-lead | channelName | strong=0, both=false, matchup=false, veto=true | Weak two-sided spelling similarity without timing; cannot tell this feed from a positive by that signal. | Manual false positive |
| wta | 24h-unzoned-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Clock lacks timezone; cannot corroborate the schedule. | Abstain |
| wta | bare-finals | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Ambiguous finals header omits tournament identity; zoned time alone is insufficient. | Abstain |
| wta | both-initials | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Both sides have initial-only given names; no listed broadcaster or independent corroboration. | Abstain |
| soccer | summary-only | covered-manual | guide | strong=0, both=false, matchup=false, veto=false | Generic headline plus description; no event broadcaster or independent channel identity supplied. | Abstain |
| soccer | expired-guide | covered-manual | guide | strong=2, both=true, matchup=true, veto=false | 48-hour-old guide; no independent current slot identity. | Abstain |
| soccer | undated-slot | covered-manual | channelName | strong=2, both=true, matchup=true, veto=false | Participant pair only; no trustworthy zoned kickoff or airing programme. | Abstain |
| soccer | two-typos | covered-manual | channelName | strong=0, both=false, matchup=false, veto=true | No exact side identity or verified timing; overlaps a labeled negative surface form. | Abstain |
| soccer | near-name-negative | false-lead | channelName | strong=0, both=false, matchup=false, veto=true | Weak two-sided spelling similarity without timing; cannot tell this feed from a positive by that signal. | Manual false positive |
| soccer | football-localization | uncovered | none | strong=2, both=true, matchup=true, veto=true | Generic American-football veto also triggers on the soccer headline prefix; explicit soccer channel category corroborates the exact clubs. | Actionable |

The eight two-typo positives and eight near-name negatives remain manual only. Several pairs literally share the same input. No threshold, exclusive network assumption or user confirmation can separate identical evidence. The existing user-confirmed feedback remains scoped and manual. Provider-specific alias learning should wait for privacy-safe observations with validated league, fixture identity, exact source scope, and conflicting/rematch examples; feedback alone is neither a station identity nor evidence of the current programme.

## Changes and measured results

Recovered four pro team-code cases using only the complete schedule-code pair, a current near-start airing and explicit league evidence; two complete surname-first tennis titles; and one exact soccer pairing with an ambiguous `Football:` headline and explicit soccer metadata. The existing shared-listing, current-guide conflict, doubleheader and live-window gates still apply. No score, title-similarity threshold, broadcaster exclusivity or saved confirmation was changed.

| Frozen fixture metric | Batch 4 | Audited |
|---|---:|---:|
| Candidate coverage, Top-1 and Top-3 (one channel per case) | 106/109 | 109/109 |
| Correct automatic recognition, all positives | 64/109 | 71/109 |
| Correct automatic recognition, fixed sufficient subset | 64/71 | 71/71 |
| False automatic recognition | 0/74 | 0/74 |
| False advisory leads | 8/74 | 8/74 |

The independent multi-feed host slate has twelve stations (three labeled sufficient targets and nine negative stations). Coverage went from 1/3 to 3/3; Top-1 from 0/3 to 3/3; Top-3 from 1/3 to 3/3; and automatic recognition from 0/3 to 3/3. No negative feed entered an automatic queue. The adversarial listings include shared guide IDs, conflicting opponent/league, missing league metadata, future airtime and an extra tennis participant. This is regression evidence, not a live provider precision estimate.

### Host timing

40 warm samples per policy per catalog, interleaved with order alternated on the same sparse, indexed workload. A direct repeat of the compiled binary produced:

| Channels | Batch 4 p50/p95 | Audited p50/p95 |
|---|---:|---:|
| 5k | 0.821/0.986 ms | 0.825/0.895 ms |
| 10k | 0.779/0.832 ms | 0.783/0.818 ms |
| 20k | 0.780/0.824 ms | 0.779/0.821 ms |
| 40k | 0.811/0.877 ms | 0.816/0.870 ms |

The first run's 40k p95 was 2.508/4.019 ms, so a change in tail latency is not established. Whole-process peak RSS across both policies and all harness cases was 86.6 MiB on repeat and 131.8 MiB on the first run; the previous Batch 4 harness observed 129.4 MiB. These figures cannot isolate per-policy allocation or establish a memory regression. No provider, device or SQLite latency is inferred.
