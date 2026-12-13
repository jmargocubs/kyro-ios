# Kyro X — iOS roadmap

**Feature freeze:** Kyro X is feature-complete for the owner's use. Keep the
accepted UI and batch Build 22 with reliability work. Prioritize correct Sports
matches, responsiveness and stability, then Live TV startup/switch and archive
seek. Ship no new feature to reach a benchmark. Resolve catalog validation
and source distribution before packaging; use owner-run iPhone acceptance
against Build 14 before calling a preview stable.

The owner authorized a reviewed public source release. The [publication preflight](docs/kyro-development/PUBLIC-SOURCE-PREFLIGHT.md)
keeps the existing repository private and records the blockers for a clean
public snapshot. The [public roadmap draft](docs/kyro-development/PUBLIC-ROADMAP-DRAFT.md)
has not been published.

Standing release direction (2026-12-12): every new verified iOS IPA is
authorized for prompt Nullsign catalog publication after exact-source, license,
notice/relink, rights, catalog-validation and Pages gates. No per-IPA approval is
required. This does not authorize pushing or merging the private app branch.

The owner authorized a focused Sports matching parity milestone. See
[Sports Intelligence 2.0 for iOS](docs/kyro-development/SPORTS-INTELLIGENCE-V2-IOS.md)
for the local baseline, remaining parity work and automatic-playback safety
gates. This does not reopen general feature or UI redesign work.

The owner has separately authorized a focused rolling 48-hour upcoming-event
broadcast discovery and local Notify Me milestone. Keep it on the existing
Sports/event-details and notification paths; iOS background refresh remains
best-effort, and this authorization adds no server, push service or spend.

Audit: 2026-12-10. Scope: canonical private `jmargocubs/kyro-ios`, local
`main`, iPhone first. This is a source, fixture, release-record and catalog
audit, not a new app or device test. Host test counts below come from the
linked checkpoints; no provider catalog, account, or production data was read.

## Release state

| State | Evidence |
|---|---|
| Latest development source | Build 26 Radio diagnostics is committed at `e3788540` (release snapshot `b354a0da4b824c0a26780dc3fb41c206ab2a8efe`), a descendant of Build 25's exact public source `370ea3467ddcb1ec9edc6b3ecb29dfae74656c10`. Canonical `main` is 20 commits ahead of `origin/main`; the private app branch was not pushed or merged. |
| Historical Build 19 facts | The public Build 19 release is the older IPA published 2026-12-09 (catalog buildVersion 19; GitHub asset 61,647,983 bytes). Separately, the historical development tag `cc4849443c3a10fe407bd622a556537de9ec864c` was rebuilt locally on 2026-12-12 for owner testing (61,647,819 bytes, SHA-256 `6c32911fc478195d809d1c76b1bb8513af96956cbc36b2422266c760984a9807`). These are not byte-identical artifacts. Build 19 is an ancestor of published Build 24, not a source change after it. Builds 22 and 23 were privately packaged and are not the latest public release. |
| Packaged and public | [Build 26 IPA and matching source](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build26), version 1.0.166, unsigned arm64, iOS 18.0+, 62,092,145 bytes. IPA SHA-256 `52563a4c62c410126f89d98b9be46f12ed84bf70326d38c9cb3ae54305d42e50`; source archive SHA-256 `1d4342221d27ccf53ddf10a6fe487215132b6cde7ea8e4b6e2211e4d63646be4`. The live Nullsign catalog, public release asset digest and direct download match; catalog validation and Pages deployment passed. Actual modified AetherEngine and FriBidi recipient relink passed. |
| Owner-tested | Build 25 owner reports Sports matching and channel switching work very well. Radio track metadata appeared on roughly half of six Music Choice/SiriusXM channels; Shazam showed a generic service error and Music Choice OCR reported no readable panel. Build 26's diagnostic/retry fix is not yet physically tested. Catch-up acceptance remains unconfirmed. Build 14 (`9512456956af84adad9c0fb1571d80d93e59eed9`) remains the last recorded accepted playback baseline; Builds 15 and 16 were rejected. |

The next candidate uses `CFBundleVersion` **27**. A forward release must
descend from Build 26's exact source commit or document an explicit reviewed
integration. Keep `MARKETING_VERSION` and bundle identity unchanged. Compilation,
packaging, publication, and physical acceptance are separate milestones. Build
26 has not been installed or physically tested; do not start another redesign
until the owner accepts it on-device. Radio's actual Shazam service failure and
Music Choice OCR panel remain undiagnosed without sanitized on-device evidence;
do not invent song metadata or relax song-match validation. Build 26 surfaces a
sanitized domain/code and retries the previously observed `com.apple.ShazamCore-102`
after a bounded cooldown. This ShazamKit use reads the existing decoded stream,
not the microphone. Apple's ShazamKit catalog is an App ID service
([enablement](https://developer.apple.com/help/account/services/shazamkit/)),
not a plist entitlement key; whether it is enabled for this App ID is unverified.

### Catalog repository instruction proposal (not applied)

No `AGENTS.md` was found in the feather-apps checkout, its local Git history,
or GitHub main. Do not recreate it from assumptions or edit the dirty catalog
checkout during iOS reconciliation. Proposed repository-specific rules for
owner review: preserve dirty work and release tags; inspect `STATUS.md` and live
catalog before changes; keep private source history and secrets private; make
catalog metadata, IPA, source archive, checksums, and release tag agree exactly;
preserve schema, validation, and Pages deployment gates; honor the standing
owner authorization for prompt Nullsign publication of each new verified iOS
IPA after exact-source/license review and all validation, without per-build
approval; never force-push
or bypass failed checks. AGPL/LGPL obligations should be recorded separately
from internal controls such as clean-recipient rebuild/relink tests.

## Feature audit

| Surface | Implemented / evidence | Not yet established |
|---|---|---|
| Rooms, Home and Search | [Rooms shell](iosApp/iosApp/Kyro/Rooms/KyroRoomsShell.swift), [Rooms search](iosApp/iosApp/Kyro/Rooms/KyroRoomsSearch.swift) and [server search](iosApp/iosApp/Screens/Search/SearchViewModel.swift) are separate paths. Build 18 retained server-ranked search and bounded off-main Radio search. | Keyboard-to-frame latency, scroll return and retained room memory on the phone; iPad Rooms behavior. Do not infer UI improvements from the synthetic ranking benchmark. |
| Live TV and Guide | [Catalog store](iosApp/iosApp/LiveTV/LiveTVChannelCatalogStore.swift), navigation, EPG search and provider-scoped visibility. Build 21 host checks covered paging, search, hidden memberships, recents/favorites and Sports candidates. Records survive hide/unhide. | Real provider refresh from older caches, visible duplicate memberships, Guide repaint, and the combined watch/search/restore path. Searchable category management and a hidden count are not implemented. |
| Archive and player | [Archive browser](iosApp/iosApp/LiveTV/Archive/LiveTVCatchUpBrowser.swift) filters advertised Xtream archive channels with usable stream IDs. [Archive playback](iosApp/iosApp/LiveTV/Archive/LiveTVArchivePlayback.swift) retains Build 14 seek coordination; Build 19 adds immediate press feedback. PiP, switching, diagnostics and transport remain on the established paths. | The owner's empty Catch Up recording did not reveal provider capability; M3U archive playback is unsupported. Verify press delivery, first visible feedback, target landing, repeated presses, channel switching and PiP on device. |
| Sports | [Sports Hub](iosApp/iosApp/Kyro/Sports/KyroSportsHubView.swift), score providers including ESPN and Sleeper NFL, [date/layout projection](iosApp/iosApp/Kyro/Sports/Models/KyroSportsDateBrowsing.swift), IPTV matching and [playback coordinator](iosApp/iosApp/Kyro/Sports/Playback/KyroSportsPlaybackCoordinator.swift). Build 21 independent scores and matching are separate; Build 22 host fixtures cover live/scheduled grouping, identities and dates with ranking digest unchanged. | Confirm the ATP repro with the exact candidate. The earlier unexpected pause is not closed by a layout fix. Assess fallback with redacted session evidence before changing playback. |
| Radio | [Radio Browser](iosApp/iosApp/Kyro/Radio/KyroRadioBrowserClient.swift), IPTV and provider discovery; [XMPlaylist](iosApp/iosApp/Kyro/Radio/KyroXMPlaylist.swift) shared feed, first-party timed metadata, optional iHeart/MusicBrainz enrichment, experimental Music Choice OCR/text validation and opt-in recognition. Build 19 passed 83 XMPlaylist checks; embedded track art or a station logo, no guessed cover. | Relay-vs-listing drift, seasonal aliases, track/cover timing, rapid switch cancellation and ownership/power behavior across actual stations. Music Choice is not universal song recognition. |
| Podcast, audiobooks and media | The [podcast module](iosApp/iosApp/Kyro/Podcasts) has RSS, catalogue discovery, downloads, progress, playlists and audio controls. Existing Silo auth, library, downloads and playback contracts are separate from these Rooms changes; retain server compatibility. | Offline/resume, track handoff, playback speed, podcast retention and warm/cold library behavior need a current candidate smoke pass. No fresh server or feed compatibility claim. |
| User data and integrations | [Backup registry](iosApp/iosApp/Kyro/Settings/Backup/SettingsBackupLiveRegistry.swift), codec/restore tests, [migration](iosApp/iosApp/Kyro/Migration/KyroMigrationBackup.swift) and [Letterboxd](iosApp/iosApp/Kyro/Social/LetterboxdSocialStore.swift) are present. Notifications, widgets and companion pairing have separate entry points. | Presence does not prove end-to-end health. Refresh the old backup coverage audit against current stores; verify scoped restore, older backups, optional integrations and permission-denied/offline behavior. |

Evidence: [Build 17 system audit](docs/kyro-development/BUILD17-RESTORATION-AND-RESPONSIVENESS.md),
[Build 18 performance and Radio](docs/kyro-development/BUILD18-DEVELOPMENT.md),
[Build 19 metadata and archive input](docs/kyro-development/BUILD19-DEVELOPMENT.md),
[Build 20 combined acceptance](docs/kyro-development/BUILD20-DEVELOPMENT.md),
[Build 21 visibility and Catch Up](docs/kyro-development/BUILD21-DEVELOPMENT.md).
Use the [parity matrix](docs/kyro-development/cross-platform-audit/03-FEATURE-PARITY-MATRIX.md)
for functional comparisons. This plan changes no server contract or other client.

## Milestone backlog

| ID / priority | Deliverable | Acceptance criteria |
|---|---|---|
| IOS-REL-01 / P0 | Restore the release gates | Catalog schema and full validation green on the catalog commit; normal Pages run green and live JSON matches committed Kyro iOS metadata. Confirm the matching-source, notices and dependency terms plan for existing and future public artifacts. Record the decision without exposing private data or changing app identity. |
| IOS-SPORT-01 / P0 | Improve matching without guessing | Measure labeled precision, recall and coverage separately for offered and automatic matches, with provider-separated held-out slates and ambiguous/negative cases. Target ≥99% precision, report the denominator and coverage, and abstain when evidence is weak. A small fixture pass cannot establish the target. |
| IOS-PLAY-01 / P0 | Recover the accepted playback baseline | On the same iPhone and archived programme, compare the candidate and Build 14 using repeated skip, pause/resume, near-boundary seeks, live/playlist switches and PiP. Record press feedback and actual landing separately. Three five-minute Sports sessions with no unexplained pause is the initial gate; if it fails, record interruption and player evidence before touching fallback. No transient buffering overlays. |
| IOS-LIVE-01 / P0 | Batch Build 22 and close known Live TV repros | Duplicate ATP card absent from collapsed schedule; matched and unmatched live events exist exactly once per expanded league, scores/status intact, date change collapses leagues, and Live Now/playback unchanged. Compare Catch Up visibility and capability counts before/after one normal provider refresh. Verify hiding on Guide, search, Home, favorites, recents and Sports; unhide restores saved choices and provider scoping. |
| IOS-RADIO-01 / P1 | Verify actual metadata and audio ownership | Run SiriusXM including a seasonal alias, Music Choice, iHeart/ICY, and a station with no song metadata. Confirm song/artist vs station hierarchy, no stale art or track on switch, honest fallback, outage behavior and no extra playback connection. Exercise lock screen, interruption and Radio → Sports/video → podcasts. |
| IOS-DATA-01 / P1 | Protect updates and user data | Use a redacted test dataset: upgrade on the same bundle, restart and restore an older backup; preserve library, subscriptions, progress, downloads, rooms, category rules and settings. Confirm credentials and raw provider URLs are excluded. Smoke Silo auth/browse/subtitles, offline downloads, optional integrations, notifications and widgets without demanding unrelated backend changes. |
| IOS-PERF-01 / P0 | Establish measurable device budgets | Record device, OS, catalog size, cold/warm p50/p95/p99 for navigation first usable frame, startup, channel switch and seek landing; capture a 30-minute memory/network sample. Provisional targets: navigation ≤100 ms, startup ≤2 s, switch/seek ≤1 s where provider permits. Report provider stalls separately, not as excluded successes. |
| IOS-SCOPE-01 / frozen | New features and redesigns | Leave category tooling, iPad Rooms, legacy retirement, Start Over, live rewind, DVR and engine replacement out of this programme. Preserve existing routes, migration, search performance, playback and AetherEngine pin. |

The [first reliability batch and iPhone benchmark checklist](docs/kyro-development/RELIABILITY-BATCH-01.md)
records the matcher baseline and first fix. [Batch 02](docs/kyro-development/RELIABILITY-BATCH-02.md)
covers SQLite guide retrieval; [Batch 03](docs/kyro-development/RELIABILITY-BATCH-03.md)
covers selective Sports name queries and profiles navigation data preparation.
[Batch 04](docs/kyro-development/RELIABILITY-BATCH-04.md) addresses category
summary loading and profiles the host-controlled playback stages.
[Batch 05](docs/kyro-development/RELIABILITY-BATCH-05.md) bounds artwork
bookkeeping and measures hydration, navigation and cancelled search work.
[Batch 06](docs/kyro-development/RELIABILITY-BATCH-06.md) reuses bounded Sports
guide rows and breaks down the navigation/search tail by stage.
[Batch 07](docs/kyro-development/RELIABILITY-BATCH-07.md) controls for Mac load,
confirms Batch 06's gains, and reduces dense ranking time without changing
Unicode matching.
Use the [iPhone checklist](docs/kyro-development/IPHONE-PERFORMANCE-ACCEPTANCE.md)
after release gates clear. Owner-approved, provider-separated labels, device
performance and the production precision target are still open.

## Release gates and stable path

1. **Development checkpoint:** use canonical `main` with no routine branch or
   worktree. Keep existing identities and AetherEngine pin
   `f470d8dc610537929c83ef31877287e9d2ad9d28` plus its two tracked patches.
   Run relevant host suites (Sports, Build 14 playback and affected surfaces);
   run [the consolidated host script](scripts/run-kyro-host-regressions.sh) for
   the batched candidate and record fixture coverage separately from device
   checks. Run one unsigned arm64 Release compile, `-jobs 2`, only when the
   Xcode slot is free. Compile-only work creates no distribution artifact.
2. **Package and test locally:** package the compiled app with
   [the IPA helper](scripts/ci/rooms-ipa.py). Verify bundle and extensions,
   version/build, minimum OS, arm64, unsigned state, ZIP integrity, SHA-256
   and privacy. Give the owner the exact artifact via an authorized channel.
   Public catalog or source readiness does not block local owner testing.
3. **Publish:** require passing catalog validation and an exact, reviewed
   source offer with dependency notices, build/relink inputs and verified
   recipient rebuild per [the source checklist](docs/kyro-development/NULLSIGN-SOURCE-DECISION.md).
   Publish only the sanitized candidate and its matching materials, never
   private history. Use the clean `feather-apps` publisher with
   `--app kyro-rooms` and `--approved` by default, then verify the remote asset
   hash and live catalog. Preserve historical artifacts and existing listings.
4. **Accept or hold:** the owner installs/re-signs and runs the physical
   checklist. Attach the build/hash, device/OS and per-test result to the
   release ledger. Promote the exact accepted artifact to the stable
   baseline locally; no rebuild or renumber merely to label it stable.
   Keep the previous accepted IPA and its rollback/backup notes. If a
   must-pass scenario fails, keep the prior accepted baseline and fix forward.

## Catalog repair status

- The Build 21 [original Pages run](https://github.com/jmargocubs/feather-apps/actions/runs/48633138936)
  failed to discover a finalized artifact; discovery timing was suspected, not
  proven. A [later normal Pages deploy](https://github.com/jmargocubs/feather-apps/actions/runs/48645461633)
  succeeded. Build 21 is live, so no rerun or Pages behavior change is needed now.
- [Validation still failed](https://github.com/jmargocubs/feather-apps/actions/runs/48645461984)
  at catalog commit `3185212f929cccc6de4bc1ce05f6a0b2c5dfb89c`: the test for
  `kyro-rooms` expected the old asset; the expected tag was also stale.
  In a clean clone, update only the local filename fixture and exact
  expected output to `Kyro-X-iOS-v1.0.166-Build1-Unsigned.ipa`, and the
  expected tag to `kyro-x-ios-v1.0.166-build1`. Keep the old cloud input
  fixture to prove historical filenames still normalize. Both schemas,
  the 24 workflow/catalog tests and the pipeline suite passed locally.
- The fixture repair is prepared locally, not pushed. Land only that change
  after checking remote HEAD, then verify Validate, Deploy Pages and the live
  source. No catalog data, publisher guards, production repo edits or release
  assets need to change. If Pages artifact lookup recurs, use run/artifact
  evidence before considering a bounded artifact-availability wait.
