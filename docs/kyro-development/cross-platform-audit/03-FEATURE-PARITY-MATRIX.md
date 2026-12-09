# 03 · Master feature parity matrix

The authoritative, complete matrix is machine-readable:

- [feature-parity.csv](feature-parity.csv) — 97 rows, one per feature.
- [feature-parity.json](feature-parity.json) — same data as objects.

The [Build 19 Radio capability matrix](../BUILD19-DEVELOPMENT.md#radio-capability-and-fallback)
records the iOS shared-feed change and the read-only tvOS follow-up. The
original audit snapshot below remains unchanged.

Columns: `Feature, FunctionalArea, iOSStatus, tvOSStatus, SourceEvidence,
RelevantCommitOrFile, PhysicalAcceptance, PreferredImplementation,
RecommendedDirection, PortingComplexity, RegressionRisk, Priority,
Dependencies`.

`RecommendedDirection` is one of: Port iOS to tvOS · Port tvOS to iOS ·
Share underlying implementation · Keep separate · Improve both independently ·
Already equivalent · Defer · Investigate further.

## Distribution

| Direction | Count | Meaning |
|---|---|---|
| Share underlying implementation | 33 | Same concept, different or drifted code; unify the proven parts. |
| Keep separate | 28 | Platform-specific by design or protected. |
| Investigate further | 9 | Real gap or asymmetry; needs a device check or a decision. |
| Defer | 8 | Not now; unproven, platform-inappropriate, or owner-deferred. |
| Improve both independently | 8 | Same goal, separate implementations; fix each on its own merits. |
| Already equivalent | 10 | Equivalent at the feature level; check device acceptance separately. |
| Port iOS to tvOS | 1 | Concrete iOS-only capability. |

| Priority | Count |
|---|---|
| P0 | 2 |
| P1 | 12 |
| P2 | 33 |
| P3 | 50 |

## The rows that need action first (P0–P1)

| Feature | iOS | tvOS | Direction | Why now |
|---|---|---|---|---|
| Album-art licensing policy | Fully | Fully | Already equivalent | Neither client displays unlicensed promotional covers in Radio. |
| Protected Build 14 catch-up/seek | Fully | N/A | Keep separate | Regression risk; owner-accepted. |
| AetherEngine pin | f470d8dc+patches | c74ec2f2 | Keep separate | Protected; different patches. |
| Session ownership state machine | Fully | Fully | Keep separate | Protected on iOS. |
| Playback error recovery | Fully | Fully | Improve both independently | Reliability first. |
| Sports broadcast ranking | Fully | Missing | Port iOS to tvOS | File is already written to be shared. |
| Sports automatic fallback | Partial | Fully | Investigate further | Different maturity; device check. |
| Radio XMPlaylist identity | Fully (Build 18 source) | Fully (Exp 11) | Already equivalent | Exact identity with provider decorations removed. |
| Radio search ranking | Fully (Build 18 source) | Fully | Already equivalent | Full local catalog, bounded results, independent UI. |
| Radio playback ownership | Fully (Build 18 source) | Fully | Keep separate | iOS claims at autoplay; tvOS uses its own ownership boundary. |
| Shared networking core | Partial | Partial | Share underlying implementation | Drift is the largest maintenance cost. |
| API v2 surface | Fully | Fully | Share underlying implementation | Contract parity. |
| Performance instrumentation | Partial | Partial | Improve both independently | No device baseline exists. |

## Reading the statuses

- **Fully implemented** — wired and reachable.
- **Partially implemented** — works but lacks a refinement present on the other side.
- **Experimental** — in source, not owner-accepted, may need a second decode or signing.
- **Disabled** — present but deliberately not enabled.
- **Missing** — no implementation on this branch.
- **Platform-inappropriate** — intentionally absent because the platform differs.
- **Requires device** — cannot be settled from source.

## Recommended-direction rationale

- **Share underlying implementation** is used where the *model* is the same
  (EPG, search index, pairing crypto, settings transport) but the *view* must
  stay platform-native. Do not merge the views.
- **Keep separate** covers playback, engines, the two shells, PiP, widgets/Top
  Shelf, background audio and the two radio presentation languages.
- Experimental 11 supplied the radio porting candidates. The Build 18 rows
  record iOS source parity, not device acceptance.
- **Port iOS to tvOS** is used only for the sports broadcast ranking file,
  which its own header says should be identical on both.

## How to update the matrix

Edit the JSON, then regenerate the CSV with the same column order. Keep the
status vocabulary and the direction vocabulary fixed; add new rows rather than
reusing an existing row for a different feature.
