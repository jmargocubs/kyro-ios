# 03 · Master feature parity matrix

The authoritative, complete matrix is machine-readable:

- [feature-parity.csv](feature-parity.csv) — 97 rows, one per feature.
- [feature-parity.json](feature-parity.json) — same data as objects.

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
| Keep separate | 27 | Platform-specific by design or protected. |
| Investigate further | 9 | Real gap or asymmetry; needs a device check or a decision. |
| Defer | 8 | Not now; unproven, platform-inappropriate, or owner-deferred. |
| Improve both independently | 7 | Same goal, separate implementations; fix each on its own merits. |
| Already equivalent | 6 | Effectively done on both. |
| Port tvOS to iOS | 6 | Isolated tvOS improvements worth carrying across. |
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
| Album-art licensing policy | Partial | Fully | Port tvOS to iOS | Legal/terms; tvOS Exp 11 resolved it. |
| Protected Build 14 catch-up/seek | Fully | N/A | Keep separate | Regression risk; owner-accepted. |
| AetherEngine pin | f470d8dc+patches | c74ec2f2 | Keep separate | Protected; different patches. |
| Session ownership state machine | Fully | Fully | Keep separate | Protected on iOS. |
| Playback error recovery | Fully | Fully | Improve both independently | Reliability first. |
| Sports broadcast ranking | Fully | Missing | Port iOS to tvOS | File is already written to be shared. |
| Sports automatic fallback | Partial | Fully | Investigate further | Different maturity; device check. |
| Radio XMPlaylist identity | Fully | Fully (Exp 11) | Port tvOS to iOS | Fixes real SiriusXM resolution. |
| Radio search ranking | Partial | Fully | Port tvOS to iOS | Isolated, tested, additive. |
| Radio playback ownership | Partial | Fully | Port tvOS to iOS | Prevents two audio sources. |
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
- **Port tvOS to iOS** is used only where Experimental 11 made an isolated,
  tested improvement that iOS does not already match: radio search, XM
  identity, album-art policy, playback ownership, outage messaging.
- **Port iOS to tvOS** is used only for the sports broadcast ranking file,
  which its own header says should be identical on both.

## How to update the matrix

Edit the JSON, then regenerate the CSV with the same column order. Keep the
status vocabulary and the direction vocabulary fixed; add new rows rather than
reusing an existing row for a different feature.
