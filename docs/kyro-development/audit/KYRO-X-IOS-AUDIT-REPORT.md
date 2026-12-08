# Kyro X iOS · Consolidated audit report

For the owner. Readable on its own; technical detail and file references are in documents 00 to 12
in this folder.

- **Audited:** Kyro X iOS `1.0.166 (14)`, branch `kyro/ios`, commit `95124569`
  (`kyro-ios-v1.0.166-build14-dev`), implementation commit `a905e6a4`.
- **Date:** 2026-12-08.
- **Method:** source reading, the Build 14 release archive, public GitHub metadata, nine host test
  suites. No simulator, no device, no builds, no code changes.

## 1. Overall assessment

Kyro X is a large, capable personal media app: 371,000 lines of Swift across iOS, tvOS and macOS,
of which roughly a third is Kyro's own (Live TV, Sports, Radio, Podcasts, Letterboxd, Rooms). The
parts Kyro wrote recently are the best structured: decisions live in small, testable types, and
those types have host checks that pass. The risks are less in the code than around it: how builds
are produced and distributed, and how far the fork drifts from Silo and AetherEngine.

## 2. Strongest existing features (protect these)

1. **Build 14 Live TV playback.** One session and engine for Live TV, catch-up and Sports; every
   pause has a known source; engine pauses are not locked; recovery is bounded. 121 checks pass.
2. **Catch-up seeking.** Latest press wins, held data seeks locally, five presses cost one
   provider request, exact landing on the second. Owner-confirmed as nearly instant.
3. **Provider time handling.** The provider's time zone is cross-checked two ways before any
   catch-up is offered.
4. **Search ranking.** Live TV channel ranking and server-ranked Meilisearch results.
5. **Sports matching and ranking.** Evidence per stream, health penalties, 114 checks.
6. **Letterboxd matching.** Opens a film only after an exact TMDB ID match.
7. **Privacy-safe diagnostics.** Labels-only journal and a redacted, shareable export.
8. **Backups.** `.kyrosettings` and encrypted `.kyromigration` cover podcasts, radio statistics
   and Letterboxd.

## 3. Most important confirmed defects

| ID | Defect | Why it matters |
|---|---|---|
| L-01 | Public AGPL binaries (Rooms Builds 3 to 13 and others) without their source | Licence compliance (needs a decision; legal advice if public) |
| L-02 | Kyro's AetherEngine patches unpublished; notices name the wrong engine revision | LGPL compliance |
| L-03 | About › Source Code links Silo's repository, not Kyro's | Misleading source pointer |
| TD-06 | Status and release records stop at Build 157 | Nobody can reconstruct Rooms builds from the repository |
| PF-07 | 614 `._` metadata files inside the Build 14 IPA | Packaging hygiene |

No confirmed functional defect was found in Build 14's code. The Sports Hub pause is fixed in
code but unverified on the phone.

## 4. Highest-impact improvement opportunities

1. **Start Over button in the player** (owner-approved, small).
2. **Rewind directly from live** on catch-up channels (owner-approved, medium).
3. **Local DVR window** for instant short rewinds and rewind on channels without catch-up
   (engine already supports it).
4. **Sports mid-game failover**: one automatic switch to the next good feed.
5. **Track the official build configuration** in the repository so the wrong identity can't be
   built by accident.
6. **One test command** for all Kyro checks.

## 5. Performance findings

- Device numbers are thin: Build 11 Live TV fresh start median 1.16 s (n = 3), catch-up 0.94 s
  (n = 2). Kyro's own code is under 0.2 s of that; the rest is the engine join and provider.
- No device numbers exist for Rooms launch, room switching or Search.
- The Build 14 package is 50 MB (115 MB installed); about 28 MB of that is duplicate translation
  tables in two extensions.
- The podcast library is saved as one large value on the main thread on every change; the app
  already measures it, so measure before changing.
- Targets proposed: Live TV start median ≤ 1.2 s, held-data seek ≤ 300 ms, cold launch to Home
  ≤ 1.5 s (07 §5).

## 6. Playback engine recommendations

- **Keep AetherEngine.** It already does raw MPEG-TS live, forward-only archives, PiP, HDR and
  Dolby Vision, and has a DVR window Kyro doesn't use.
- **Do not adopt KSPlayer.** Free version has no physical iPhone support; 2.3.4 is 21 months old;
  paid LGPL licence has monthly minimums; live rewind is paid.
- **Evaluate the engine upgrade** (pinned about 23 releases behind) in a separate checkout during
  M4, with a benchmark. Upgrade only on a measured win.
- **Multi-engine selection** is a design for later; it needs a PiP abstraction first.

## 7. Seamless time-shifting feasibility

**Feasible on the current engine and Build 14 architecture.** Start Over already works as a
request type; it only needs a button. Rewind from live needs a capability check in the player
policy, one new archive request type that is not tied to a single programme, and an entry into
the existing seek coordinator. Constraints: provider archives start on whole minutes and need a
short delay at the live edge, so the first rewind from live lands about 30 to 60 seconds back
until a local DVR window exists. Measure live delay and archive lag on the phone first.

## 8. Security and licensing findings

- **Security:** no critical issue. Credentials are in the Keychain; stored stream URLs (which
  must contain provider credentials) are file-protected and excluded from backups; response
  caches are off for provider traffic; logs are redacted. ATS is disabled globally for
  `http` IPTV; tightening it for non-IPTV services is worth evaluating (Medium).
- **Data integrity:** podcast library in one UserDefaults value (Medium risk); listening
  statistics survive reinstall only through `.kyromigration`.
- **Licensing:** see section 3. Private use on your own devices carries no source obligation
  (AGPL section 2). Public distribution does (section 6). Options: private-only, or publish the
  exact source (Silo's own `package-release-source.py` already does this) next to each public IPA.
  This is an interpretation of the licence text, not legal advice.

## 9. Proposed milestone roadmap

| Milestone | What | Build |
|---|---|---|
| M0 | Distribution and licensing decision | none |
| M1 | Build 14 baseline documented; Sports and Start Over checks; tracked build config; test gate | none |
| M2 | Start Over button and rewind from live | Build 15 |
| M3 | Measured performance and reliability; packaging fixes; Sports failover | Build 16 |
| M4 | Local DVR prototype, engine benchmark and upgrade evaluation | Build 17 (if needed) |
| M5 | Media gaps: Trim Silence, notifications, Sports matching accuracy | Build 18 |
| M6 | UI/UX consistency from a screenshot baseline | Build 19 |
| M7 | Maintainability and release engineering (spread across builds) | Build 20 |

Each milestone has scope, exclusions, completion criteria and a device checklist in
`12-PROPOSED-DEVELOPMENT-ROADMAP.md`.

## 10. Recommended next development assignment

M1 followed by the first half of M2: record Builds 9 to 14 in the release documents, track the
Rooms build configuration, add the fast test gate, then add the Start Over button and the live
rewind capability to the player policy with host checks, and stop for an owner check-in before
the archive request work. Make the M0 licensing decision before anything else is published.

## 11. Document locations

All under `docs/kyro-development/audit/`:

| File | Content |
|---|---|
| `00-EXECUTIVE-SUMMARY.md` | Plain-language summary |
| `01-APPLICATION-INVENTORY.md` | Features, screens, media types, storage, integrations, status |
| `02-ARCHITECTURE-MAP.md` | Layers, ownership and dependency diagrams |
| `03-PLAYBACK-AND-TIME-SHIFT.md` | Playback audit, time-shift investigation and design, local DVR |
| `04-PLAYBACK-ENGINE-RESEARCH.md` | Engine comparison, KSPlayer, benchmark plan |
| `05-MEDIA-FEATURE-AUDIT.md` | Live TV, Sports, Movies/TV, Podcasts, Radio, Letterboxd |
| `06-UI-UX-AUDIT.md` | Rooms interface (source-based) |
| `07-PERFORMANCE-AUDIT.md` | Measurements, gaps, targets |
| `08-TECHNICAL-DEBT.md` | Code quality and debt |
| `09-SECURITY-PRIVACY-LICENSING.md` | Security, data integrity, licensing and distribution |
| `10-TESTING-AND-DISTRIBUTION.md` | Tests, release engineering, proposed process |
| `11-PRIORITIZED-FINDINGS.md` | Every finding with ID, evidence, severity, acceptance |
| `12-PROPOSED-DEVELOPMENT-ROADMAP.md` | Milestones, decisions, next assignment |
| `KYRO-X-IOS-AUDIT-REPORT.md` | This report |

## 12. Verification evidence and limitations

**Verified this session**

- Preflight: worktree `~/.t3/worktrees/kyro-ios`, branch `kyro/ios`, HEAD `95124569`, tag
  `kyro-ios-v1.0.166-build14-dev`; pre-existing changes (modified `AGENTS.md`, untracked
  `artifacts-build10.uSoBrQ/`, `artifacts-build12.HAugyy/`, `data/`) left untouched.
- Host suites (Mac M2, no simulator, exit codes checked): Build 14 playback 121; Rooms 104;
  Rooms performance 16; channel relevance 11; Sports ranking 114; Live TV failures 44 and startup
  21; migration 51; Letterboxd 22 XCTest cases. All passed.
- Build 14 archive inspected: identity, sizes, frameworks, extensions, `Info.plist`, IPA members.
- Public metadata read with `gh` and the public catalog: repository visibility, releases, Kyro
  catalog entries, engine and KSPlayer versions and licences.

**Not verified**

- Nothing on the iPhone or a simulator; all UI findings are source-based.
- Provider behaviour (live delay, archive lag, Start Over on a current programme).
- Device performance of Builds 12 to 14.
- Lume, VLCKit and libmpv facts not re-checked (marked in 04).
- Legal conclusions: interpretations only.

## 13. Decisions requiring owner approval

1. Licensing route: private-only, or public with matching source.
2. Keep or remove earlier public Kyro builds from the catalog.
3. Update `CLAUDE.md`/`AGENTS.md` to name Build 14 as the baseline.
4. Measure provider behaviour first, or build Start Over immediately.
5. Local DVR prototype and its storage lease (suggested 10 to 15 minutes, off by default).
6. Engine upgrade evaluation in a separate checkout (no merge).
7. Retire the legacy shell; keep or drop the Standard layout; iPad Rooms.
8. English-only Kyro or localized Kyro strings.
9. One focused simulator test run per consolidated build.
10. Sports mid-game automatic failover behaviour.
