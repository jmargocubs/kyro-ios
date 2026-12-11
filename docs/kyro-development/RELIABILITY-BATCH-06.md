# iOS reliability batch 06: Sports guide reuse and channel search

On the iOS SQLite search route, Sports read the same bounded EPG window once
to obtain candidate channel keys, then again to rank those candidates. The
tap and Live Now now reuse the original programme rows when the guide
generation still matches; a changed generation uses the normal fresh read.
The request time used for guide discovery and ranking is consistent, and
an abandoned lookup cancels its detached read/index work. This is per-event
reuse, not a persistent cache. No Sports ranking, retry cap, visibility rule, UI,
playback, or engine change.

`bash scripts/run-sports-broadcast-ranking-host-checks.sh --sqlite-resource`
compared both paths on the same 100,035-channel and 6,002-programme SQLite
fixture. Warm timings on Mac in milliseconds:

| Operation, 60 samples per path | p50 | p95 | p99 |
|---|---:|---:|---:|
| Separate guide-key and ranking reads | 8.806 | 12.004 | 14.306 |
| Shared bounded guide read | 6.047 | 7.950 | 11.211 |

The host p95 fell about 34% (4.05 ms). Both timed samples selected the same
number of feeds, and all 12 held-out scenarios preserved the ordered offered
and automatic lists and strong/weak guide-row counts. The 128 Sports host
checks passed with ranking digest `8900b992155cc1b0`; the changed iOS sources
passed syntax parsing. No full Release build, simulator, device, or live
provider was used. A fresh paired replay also preserved the feed count
(checksum 240), with p95 14.481 → 8.827 ms (about 39%). Across both runs the
absolute p95 improvement was about 4–6 ms on the Mac.

## Navigation and ranked channel search

The stage breakdown found that rare terms spent most of their query time
walking catalog rows, while a dense ESPN term spent about 29 ms median in
ranking alone. Ranked search now uses the existing bounded FTS probe and
FTS-first plan for sparse terms; dense terms still use the provider-order
plan. It keeps the same result projection, active-provider scope, filters,
limits, and ordering; no schema change is required. The ranker classifies each
repeated category once per query and reuses name tokens when prefix stripping
leaves the name unchanged. Neither change alters Sports ranking or playback.

| Mac host operation | Samples per run | Before p50 / p95 / p99 (ms) | After p50 / p95 / p99 (ms) |
|---|---:|---:|---:|
| Reopen catalog, count, category names, first page (warm OS cache) | 30 | 12.506 / 18.298 / 20.366 | 16.581 / 31.016 / 59.681 |
| Warm navigation/search lap | 160 | 20.829 / 67.959 / 87.512 | 17.842 / 107.956 / 288.037 |
| Rare Buffalo candidate SQL and actor wait | 120 | 9.164 / 19.610 / 21.297 | 0.227 / 0.599 / 3.045 |
| Dense ESPN candidate SQL and actor wait | 40 | 13.088 / 32.034 / 53.705 | 19.155 / 168.720 / 246.708 |
| Dense ESPN ranking and task scheduling | 40 | 28.599 / 30.136 / 36.053 | 23.055 / 39.925 / 51.527 |
| Category summaries | 160 | 10.142 / 18.453 / 25.106 | 14.011 / 54.096 / 106.974 |
| First channel page | 160 | 0.160 / 0.273 / 1.018 | 0.220 / 0.725 / 1.437 |

The rare lookup improved in both median and tail. Dense ranking's median
improved, but the after-run tail widened, including unchanged controls.
Another project had an active Xcode build at post-run preflight. This does
not prove it caused the outliers, and the run does not establish a lap or
dense-search tail improvement. Cancelling all 160 abandoned searches still
returned no stale rows; the lap checksum matched. Process footprint
start/max/end was 19.27/19.64/7.78 MiB before and 19.41/19.73/10.75 MiB after.
That short synthetic loop measures neither app retention nor a device leak.

## Regression and stop point

- 80 SQLite checks and 42 channel search checks passed. The 12 synthetic
  Sports events returned 14/14 labeled feeds, with no offers for 5 negatives.
  The fourth-ranked NFL backup was outside the unchanged automatic cap. This
  is not a real-provider precision estimate.
- The 128 Sports host checks retained digest `8900b992155cc1b0`. The Build 14
  playback chain passed (766 direct checks, plus 21 startup checks). The
  Build 18 Radio behavior checks passed; the historical whole-tree comparison
  against Build 17 was not run. Build 18's server search sources were unchanged.
- Canonical iOS `main` started and ended at
  `1f80b5c067b0965e1c8f72bd62971ee14b9b46e2`. Build 22 and the existing dirty
  state were preserved. An isolated Git index reproduced the exact staged
  AetherEngine tree from `f470d8dc610537929c83ef31877287e9d2ad9d28` plus the two
  tracked patches. No production data, device, simulator, IPA or publication.
- No server or other-client contract changes: this is local to the Kyro X iOS
  SQLite route and ranking implementation; no parity issue is required.

The next useful host check is an idle-Mac replay of the dense SQL and ranking
tail. Launch queue wait, image decode and scrolling/frame pacing, long-session
memory, first frame, switching and seek landing still require the
[owner-run iPhone measurements](IPHONE-PERFORMANCE-ACCEPTANCE.md). Further app
changes need that evidence or a reproducible dense-search regression. Real
Sports coverage still needs authorized, provider-separated labels. The
security and licensing publication hold remains unchanged.
