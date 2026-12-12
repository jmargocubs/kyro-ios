# Sanitized Sports Provider Label Audit

Verified 2026-12-12 against the local, owner-supplied sanitized snapshots in
`~/.cache/kyro-iptv-test/`. The catalog and label files are deliberately not
copied into this repository. No live provider request was made.

## Snapshot and sanitation

- Catalog snapshot: 27,030 channels, 3,652 sports/event channels, 7,122
  event-named channels overall (2,000 exported), and 1,389 duplicate groups
  overall (500 exported). There are 17 sampled EPG channels and 219 sampled
  listing rows; this is not full-catalog EPG coverage.
- Labels: schema 1.0, 42 event groups, 150 channel/event labels, 71 positive
  and 79 negative rows across 12 sports and 25 competitions. Catalog snapshot
  timestamps match. Labels declare schedule/provider evidence and explicitly
  state that Kyro's matcher was not used to create ground truth.
- Both files were checked for credential-like fields and URL/stream-address
  values; none were found. This is a bounded structural check, not a proof
  that every free-text note is independently reproducible.

## Label quality and scoring exclusions

- Confidence distribution: 48 positive/high, 23 positive/medium,
  62 negative/high, 1 negative/medium, and 16 negative/low. Treat the 16
  low-confidence negative labels as unknown for scoring, not hard negatives.
- Positive rows include 7 `epg_verified` tags and 45 `event_named` tags
  (tags can overlap). The 23 medium positives are broadcaster-level or
  otherwise less specific than an event-named, independently corroborated
  channel; do not treat them as exact-feed truth for Top-1/Top-3 scoring.
  Evidence is stored as prose/tags rather than normalized source URLs,
  retrieval times, or per-feed airing windows, which limits independent audit.
- One event/channel pair has both positive and negative high-confidence rows.
  Exclude both rows from any score until the label owner supplies a row-specific
  time window and resolves the disagreement. Do not silently pick a polarity.
- Sixteen channel IDs carry both polarities across distinct event groups. This
  is not automatically contradictory because labels are event-scoped; preserve
  event grouping. Eleven of those channels have opposite-polarity event labels
  whose scheduled starts are less than six hours apart. Do not collapse labels
  to a provider-wide channel polarity. The label schema has no per-label
  airing interval beyond the parent event start.
- The export is partial (sampled event-channel and EPG data); several sports
  and competitions do not map to the current iOS league model. A complete
  provider precision/recall or event-group held-out result cannot be claimed
  from counts alone. No provider-specific matcher change is justified by this
  audit.

## Baseline and regression evidence

The existing production matcher host suite was run unchanged with its frozen
synthetic corpus and multi-feed holdouts: 220 checks passed. It reports 109/109
synthetic positives covered, Top-1/Top-3 109/109, 71/71 evidence-sufficient
automatic recognitions, and 0/74 false automatic selections; 8/74 negative
examples remain manual false leads. These are synthetic suite metrics, not
measurements against the supplied provider labels.

The same optimized host run exercised a 40,000-channel synthetic catalog:
index build 179.60 ms, warm matcher p50/p95 0.780/1.070 ms, and whole-harness
peak resident memory about 135 MB. Do not compare that RSS to an app-device
measurement. The run made no network requests.

## Disposition

No matcher threshold or identity logic was changed: the provider labels do not
yet support a defensible, independent event-group held-out score, and relaxing
the zero-false-auto policy would be unjustified. Next data revision should
include row-level evidence source/time, explicit feed/airing intervals, an
adjudicated disposition for the one conflicting event/channel pair, and
explicit unknown rather than low-confidence negative where carriage is not
verified. Keep provider exports local and rerun after that revision.
