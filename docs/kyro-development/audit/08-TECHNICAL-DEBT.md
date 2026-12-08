# 08 · Code quality and technical debt

**Outcome.** Kyro's own code is in better shape than its size suggests: policy is separated from
views in the critical paths (Live TV controller, seek coordinator, chrome layout, Rooms model,
Sports ranking), and those parts have host checks. The debt sits in three places: the release
identity lives only in a script, the codebase is a fork that drifts from Silo and AetherEngine
every week, and concurrency checking is off. No rewrite is justified.

## 1. Metrics (source, `iosApp/iosApp`, all platforms)

| Metric | Value |
|---|---|
| Swift files / lines | 1,117 / about 371,000 |
| Files over 2,000 lines | 13 (largest: `PlayerViewModel.swift` 13,349; `DownloadManager.swift` 4,932; `ContentView.swift` 4,815; `DiagnosticsCoordinator.swift` 3,241; `HTTPClient.swift` 3,079; `LiveTVService.swift` 2,658; `LiveTVModels.swift` 2,554) |
| Swift language mode | 5 (`SWIFT_VERSION: "5"`), no strict concurrency setting |
| `@unchecked Sendable` / `nonisolated(unsafe)` / `Task.detached` | 52 / 14 / 86 |
| `static let shared` singletons in `Kyro/` and `LiveTV/` | 75 |
| Kyro preference keys | about 83 |
| Host-check scripts | 51 (`scripts/run-*-host-checks.sh`) |
| XCTest files | 471 (mostly inherited from Silo) |
| TODO/FIXME in Kyro and Live TV | 0 |

## 2. Findings

| ID | Classification | Finding | Evidence | Recommendation | Complexity / risk |
|---|---|---|---|---|---|
| TD-01 | Architectural risk | The official identity (`com.cubbiestream.kyro.rooms`, 1.0.166, `KYRO_ROOMS_EXPERIMENTAL`, sideload channel) exists only as command-line overrides in the release script. A plain build of the committed project produces the Legacy Migration identity 1.0.167 (167). A Build 167 under the wrong identity was already built once and had to be held back. | `artifacts/build14-release.O7IW1k/archive.log`; `iosApp/project.yml`; memory of 2026-12-06 | Commit an `xcconfig` (for example `Signing/Rooms.xcconfig`) and a tracked release script that selects it; keep bundle IDs unchanged | Low / low |
| TD-02 | Architectural risk | Concurrency checking off (Swift 5 mode) with many escape hatches. Data races in playback or persistence would not be caught at compile time. | `project.yml`, counts above | Turn on `SWIFT_STRICT_CONCURRENCY=targeted` for Kyro folders first and fix warnings in small batches; full Swift 6 mode is not recommended while Silo files are shared | Medium / medium |
| TD-03 | Architectural risk | Fork drift. Last Silo merge 2026-11-23 (52 file conflicts then); AetherEngine pin about 23 releases behind with two Kyro patches. Refactoring Silo-owned giant files would multiply future merge conflicts. | `docs/kyro-upstream-integration.md`, `gh api` | Decide a cadence (for example monthly upstream review). Do not refactor Silo-owned files for style; keep Kyro changes in Kyro files and thin hooks | Medium / medium |
| TD-04 | Improvement | Build-number comments everywhere ("Build 165", "Build 14", "Build 12") mix two numbering lines: legacy 1.0.1xx builds and Rooms builds 1 to 14. "Build 14" also names an old legacy build. | source comments | Prefix future references (`R14` or the tag) and record the mapping in `RELEASES.md`; do not rewrite old comments | Low / none |
| TD-05 | Improvement | Stale BG task identifier `com.continuum.play.downloads-refresh` from the pre-Silo name. | `iosApp/iosApp/Info.plist:10` | Remove after confirming nothing registers it | Low / low |
| TD-06 | Process defect | Tracking documents are stale: `STATUS.md` and `RELEASES.md` (2026-11-29) still name Build 157 as the stable baseline and list no Rooms builds; `CLAUDE.md`/`AGENTS.md` name Build 13 as the development baseline. | those files | Refresh in M1 | Low / none |
| TD-07 | Improvement | Legacy pre-Build 27 shell kept for debugging. | `KyroUnifiedNavigation.legacyShellKey` | Remove with owner approval (U-01) | Medium / medium |
| TD-08 | Improvement | Live TV core is two files of 2,500+ lines (`LiveTVService.swift`, `LiveTVModels.swift`) mixing catalog, favorites, Sports driver, controller, session and parsers. Tested, but hard to navigate. | source | Split by type into files with no behaviour change, one commit per move, host checks after each. Only after time-shift lands | Low / low |
| TD-09 | Improvement | Host checks compile production files with `swiftc` directly; one emits a warning that a cast "always fails" because the fake engine stands in for `AetherLiveTVEngine` (`LiveTVModels.swift:2087`). Harmless in the app, noise in the checks. | host run 2026-12-08 | Guard the cast behind a protocol method | Low / low |
| TD-10 | Improvement | Podcast library as one UserDefaults blob (see PF-04, M-02). | `KyroPodcastLibrary.swift:261, 798-808` | File or SQLite store with migration | Medium / medium |

## 3. Practices that work (keep)

- Pure policy types beside views (`LiveTVPlayerChromeLayout`, `LiveTVPlaybackPosition`,
  `KyroRoomsPreferences`, `LiveTVCatchupAvailability`), so host checks run without UIKit.
- Generation counters and latest-wins serials for async work.
- Privacy-first logging (`KyroLifecycleJournal` takes labels and short state words, strips at 160
  characters).
- Backup coverage audits (`SETTINGS-BACKUP-COVERAGE-AUDIT.md`).
- Small, specific commits with reports per milestone.

## 4. High-risk areas for change

1. `LiveTVModels.swift` controller and session (Build 14 behaviour; change only with the Build 14
   suite green).
2. `PictureInPictureCoordinator` and the player surface binding (PiP regressions have recurred:
   Builds 65, 68.1, 69).
3. Settings backup and migration formats (user data).
4. Silo `PlayerViewModel` (inherited, 13,000 lines, little Kyro knowledge).
