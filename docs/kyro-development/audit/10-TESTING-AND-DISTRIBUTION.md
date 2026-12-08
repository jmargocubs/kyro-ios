# 10 · Testing and release engineering

**Outcome.** Kyro's host checks are its real safety net and they work: nine suites re-run for this
audit passed (482 checks and 22 XCTest cases, no simulator). What is missing is structure: the
checks are organised by build number rather than by feature, there is no single gate, the
inherited XCTest bundle is never run in the Kyro loop, and release records stopped at Build 157.
The release identity depends on a script outside version control.

## 1. Current test assets

| Asset | Size | How it runs | Run in the Kyro loop? |
|---|---|---|---|
| Host checks (`scripts/run-*-host-checks.sh`) | 51 scripts | `xcrun swiftc` compiles production files plus a check file; no simulator | Yes, per build |
| `SiloTests` XCTest | 471 files, about 152,000 lines | Needs a simulator | No (simulator runs need approval) |
| `UITests` | Silo UI tests, Live TV fixture route | Simulator | No |
| AetherEngine tests | Upstream package tests | `swift test` on the Mac | Only when the engine changes |
| Device acceptance | Owner checklists per build | iPhone 16 Plus | Yes |

### Re-run for this audit (2026-12-08, Mac M2 host, exit codes checked)

| Suite | Result |
|---|---|
| `run-build14-livetv-host-checks.sh --build14-only` | 121 passed |
| `run-rooms-host-checks.sh` | 104 passed |
| `run-rooms-performance-host-checks.sh` | 16 passed |
| `run-channel-relevance-host-checks.sh` | 11 store checks passed (plus ranking checks) |
| `run-sports-broadcast-ranking-host-checks.sh` | 114 passed |
| `run-livetv-failure-host-checks.sh` | 44 + 21 passed |
| `run-migration-host-checks.sh` | 51 passed |
| `run-letterboxd-host-checks.sh` | 22 XCTest cases, 0 failures |

Not run: the older per-build chains (Build 12 back to 121), `SiloTests`, UI tests, engine tests.
Known from earlier notes: the Build 133 script exits non-zero on an old protected-files diff and
one Build 144 source contract fails; both predate Build 14.

### Behavioural vs source-contract tests

Most Kyro checks drive real types with fakes (controller, session, coordinator, ranking, Rooms
model). A minority read source text to assert a call exists ("source contracts"). Those break on
harmless refactors and pass on wrong behaviour; Build 14 had to update four of them. Prefer
behavioural checks; keep source contracts only for things that cannot be driven on the host (for
example "the player view calls Stop").

## 2. Gaps

| ID | Finding | Recommendation |
|---|---|---|
| T-01 | No aggregate gate. To know whether a change broke Radio or Podcasts one must know which build scripts cover them. | Add one tracked runner (`scripts/run-kyro-gate.sh`) with tiers: **fast** (Live TV playback, Rooms, ranking, migration, failures; about 2 minutes), **full** (all feature suites). Map scripts to features, not builds |
| T-02 | `SiloTests` never runs for Kyro. Inherited Silo behaviour (resume, downloads, auth) is unprotected in the Kyro context. | With approval, one simulator run per consolidated build, `-only-testing` for the player, downloads and APIv2 suites, recorded in the build report |
| T-03 | No CI for `kyro/ios` (source is local only). | Acceptable for now; the gate in T-01 is the local substitute. If source becomes public (L-01 option 2), CI can follow |
| T-04 | No playback fixtures for real provider media (MPEG-TS captures, archive endpoint). | Build a local fixture server (recorded TS, minute-aligned archive endpoint) for the benchmark (04 §5) and future regression tests |
| T-05 | Missing regression coverage for Start Over from the player, live rewind, PiP across live/archive, mid-game Sports failover | Write these with the features in M2/M5 |
| T-06 | Device acceptance results live in chat and memory, not in the repository for Rooms builds. | Record each acceptance in `RELEASES.md` with the checklist and outcome |

## 3. Release engineering

| Topic | State | Finding |
|---|---|---|
| Build numbering | Rooms line 1.0.166 (1 to 14); legacy line 1.0.1xx; committed project says 1.0.167 (167) | TD-01, TD-04 |
| Tags | `kyro-ios-v1.0.166-build14-dev`, `-build13-dev`, `-build9-accepted`, `kyro-x-ios-v1.0.166-build9/10-released` | Two naming schemes; adopt one: `kyro-ios-v<version>-build<N>-{dev,released,accepted}` |
| Provenance | `provenance.json` per build (commit, tree, engine commit and patched tree, SHA-256, size) in untracked `artifacts/` | Good. Copy the JSON into `RELEASES.md` rows |
| Archive verification | Bundle ID, version, build, min OS, arm64, ZIP integrity, SHA-256 checked before publishing | Add: no `._` files (614 in Build 14); extension localization size |
| Signing | Unsigned IPAs re-signed by Nullsign/Feather on device | Push entitlement cannot work under re-signing (M-05) |
| Private delivery | T3 thread attachments (Build 14) | Works; matches the owner's "consolidated builds" preference |
| Public distribution | Public catalog and public release assets | Blocked on the licensing decision (L-01) |
| Rollback | Tags per build; Build 9 accepted branch; earlier IPAs kept | Good. Record the rollback IPA for each acceptance |
| Mac constraints | 8 GB RAM; one heavy Xcode job at a time; `-jobs 2`; shared DerivedData | Host checks fit; keep simulator runs rare and scheduled |
| Stale records | `STATUS.md`, `RELEASES.md` end at 2026-11-29 (Build 157) | TD-06 |

## 4. Proposed process (consolidated builds)

1. **Milestone branch policy:** stay on `kyro/ios` with ordinary commits (workspace rule).
2. **Per change:** feature host suite plus the fast gate.
3. **Per consolidated build (one per milestone):** full gate; one approved focused `SiloTests`
   simulator run; unsigned Release archive with the tracked Rooms configuration; archive checks
   (identity, arm64, min OS, no `._`, sizes); `provenance.json`; build report in
   `docs/kyro-development/`.
4. **Delivery:** private attachment to the owner first. Public catalog only after the licensing
   decision and only with matching source if public.
5. **Acceptance:** owner checklist on device; result, date and diagnostics export (if any)
   recorded in `RELEASES.md`; tag `...-accepted`.
6. **Rollback:** previous accepted IPA and tag named in the build report.
