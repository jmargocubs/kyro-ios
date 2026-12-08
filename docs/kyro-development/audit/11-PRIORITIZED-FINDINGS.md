# 11 · Prioritized findings register

Baseline `95124569` (Build 14). Ranked by priority within each band. Severity: Critical, High,
Medium, Low, Info. Confidence: how sure the facts are (High = read directly in source, archive or
public metadata; Medium = inferred from several sources; Low = hypothesis). Complexity: S, M, L.

Classifications: **Protect** (working well), **Improvement**, **Defect** (confirmed),
**Incomplete**, **Architectural risk**, **Research**.

"Owner-approved" marks directions the owner has already chosen. Everything else is a
recommendation awaiting approval.

## Band 1 · Act first

### L-01 · Public AGPL binaries without Corresponding Source
- **Area:** Licensing and distribution · **Classification:** Defect (compliance) · **Severity:** High · **Confidence:** High on facts; legal reading needs counsel
- **Description:** Kyro X Rooms Builds 3 to 13 and other Kyro IPAs are offered to the public through the catalog and public GitHub releases; their exact source is not published.
- **Evidence:** `artifacts/build14-release.O7IW1k/provenance.json` (`"sourceVisibility": "private; source not included"`); public `source.json` (checked 2026-12-08); `gh` repository visibility public; newest public iOS branch 147 commits behind Build 14; `LICENSE` sections 0, 2, 6(d).
- **Files:** `LICENSE`, `APPSTORE-EXCEPTION.md`, `scripts/ci/package-release-source.py`
- **User impact:** None in the app; legal and reputational exposure for the owner.
- **Resolution:** Owner chooses private-only distribution, or publishes the matching source archive next to each public IPA (09 Part B).
- **Complexity:** S (private-only) to M (source archives) · **Dependencies:** owner decision · **Regression risk:** None to the app
- **Acceptance:** Either no Kyro binary is publicly offered, or each offered binary has a working "Corresponding Source" link next to it that rebuilds that exact build.

### L-02 · Modified AetherEngine (LGPL-3.0) source not published; notices name the wrong revision
- **Area:** Licensing · **Classification:** Defect (compliance) · **Severity:** High · **Confidence:** High
- **Description:** Two Kyro patches modify the engine; notices claim the shipped engine is Silo's `f470d8dc`.
- **Evidence:** `scripts/prepare-aether-audio-engine.sh`; `Packages/Patches/*.patch`; `THIRD_PARTY_NOTICES.md` "AetherEngine"; provenance `aetherEnginePatchedTree c5190561`.
- **User impact:** None in the app.
- **Resolution:** Under any distribution that conveys binaries, publish the patched engine (fork or patches with instructions) and correct the notices for Kyro.
- **Complexity:** S · **Dependencies:** L-01 decision · **Regression risk:** None
- **Acceptance:** Notices name a public source that reproduces `aetherEnginePatchedTree` for each build.

### P-01 · No rewind from live in the player (owner-approved)
- **Area:** Live TV · **Classification:** Incomplete · **Severity:** High (top owner priority) · **Confidence:** High
- **Description:** Live mode is never seekable; skips and the bar appear only during archive playback.
- **Evidence:** `LiveTV/LiveTVPlayerChromeLayout.swift:57-64`.
- **User impact:** Viewer must open the guide and pick a programme to rewind.
- **Resolution:** Design in 03 §4: capability check, first rewind becomes a Start Over continuation through the Build 14 coordinator, time-window requests across programme boundaries, forward to live edge, LIVE returns.
- **Complexity:** M · **Dependencies:** P-03, P-04 measurements · **Regression risk:** Medium (archive paths; strong fixtures)
- **Acceptance:** On a catch-up channel, skip-back from live starts archive playback within 2 s without opening any list; repeated skips use the Build 14 behaviour; forward reaches the live edge and returns to live; LIVE always returns; PiP survives; all Build 14 checks still pass.

### P-02 · Start Over only reachable from the programme list (owner-approved)
- **Area:** Live TV · **Classification:** Incomplete · **Severity:** High · **Confidence:** High
- **Evidence:** `LiveTV/LiveTVWatchView.swift:827-842`; `LiveTVService.playFromArchive` (`LiveTV/Archive/LiveTVArchivePlayback.swift:317`).
- **User impact:** Feature exists but is hard to find; full-screen and landscape players lack it.
- **Resolution:** One button in the existing chrome when the current programme is catch-up playable; one tap; no dialog, screen or menu (03 §4).
- **Complexity:** S · **Dependencies:** P-04 (confirm on provider) · **Regression risk:** Low
- **Acceptance:** Button visible only when playable; one tap plays from the programme start in all player layouts; hidden during Start Over; Return to Live works.

### P-07 · Sports Hub unexpected pause: fixed in code, not device-verified
- **Area:** Sports / playback · **Classification:** Research · **Severity:** High · **Confidence:** Medium
- **Evidence:** `BUILD14-PLAYBACK-RELIABILITY.md` §2; controller `LiveTV/LiveTVModels.swift:1425-1700`.
- **User impact:** Sports events could stop until Play is pressed.
- **Resolution:** Owner runs Build 14 checklist item 2 (three events, five minutes each). If a pause recurs, export Playback Diagnostics at once; the log names the source.
- **Complexity:** S · **Dependencies:** owner time · **Regression risk:** None
- **Acceptance:** Three events play five minutes without Play; any pause has a diagnostics export.

### TD-01 · Official release identity exists only in a script
- **Area:** Release engineering · **Classification:** Architectural risk · **Severity:** Medium · **Confidence:** High
- **Evidence:** Build 14 `archive.log` overrides; `iosApp/project.yml` 1.0.167 (167); the held-back legacy Build 167.
- **User impact:** Risk of building or publishing the wrong app identity, which would collide with the Legacy Migration listing.
- **Resolution:** Track a Rooms `xcconfig` and release script; keep bundle IDs and signing unchanged.
- **Complexity:** S · **Dependencies:** none · **Regression risk:** Low
- **Acceptance:** A tracked command produces an archive whose `Info.plist` matches Build 14's identity fields byte for byte.

### TD-06 · Tracking documents and baseline references are stale
- **Area:** Process · **Classification:** Defect (documentation) · **Severity:** Medium · **Confidence:** High
- **Evidence:** `STATUS.md`, `RELEASES.md` (2026-11-29, Build 157); `CLAUDE.md`/`AGENTS.md` name Build 13.
- **Resolution:** Refresh with Builds 9 to 14 (commit, SHA-256, delivery, acceptance) and name Build 14 as the provisional baseline.
- **Complexity:** S · **Dependencies:** none · **Regression risk:** None
- **Acceptance:** A reader can find every Rooms build's commit, hash and acceptance in `RELEASES.md`.

### P-05 · Local DVR is in the pinned engine; Build 14 report says otherwise
- **Area:** Playback · **Classification:** Research (plus documentation correction) · **Severity:** Medium · **Confidence:** High
- **Evidence:** `Packages/AetherEngine/README.md` "Live TV / DVR"; `Packages/AetherEngine/docs/api.md` (`dvrWindowSeconds`, `setNativeLiveDVRLimits`, `seekableLiveRange`); Kyro live load `LiveTV/LiveTVPlayerView.swift:51`; `BUILD14-PLAYBACK-RELIABILITY.md` §10 ("Needs ... an engine change").
- **User impact:** Instant short rewinds and rewind on channels without catch-up are within reach.
- **Resolution:** Correct the roadmap; prototype after M2 behind an off-by-default setting with a 10 to 15 minute lease.
- **Complexity:** M · **Dependencies:** M2 accepted; device storage and battery measurement · **Regression risk:** Medium (live path)
- **Acceptance:** Rewind inside the window ≤ 300 ms; no leftover files after stop or force quit; battery and disk-per-hour recorded.

## Band 2 · Next

### P-03 · Archive requests are tied to one programme
- **Area:** Live TV · **Classification:** Incomplete · **Severity:** Medium · **Confidence:** High
- **Evidence:** `LiveTVArchiveRequest.shifted` clamps to `[0, duration − 60 s]` (`LiveTV/Archive/LiveTVArchiveModels.swift:274-281`).
- **User impact:** Cannot rewind past a programme start in one gesture; EPG overruns cut off.
- **Resolution:** Time-window request kind for time-shift.
- **Complexity:** M · **Dependencies:** P-01 · **Regression risk:** Medium
- **Acceptance:** Rewinding across a programme boundary continues without a stop; catch-up of a chosen programme unchanged.

### P-04 · Provider behaviour at the live edge is unmeasured
- **Area:** Live TV · **Classification:** Research · **Severity:** Medium · **Confidence:** Medium
- **Evidence:** `minimumElapsed = 60` (`LiveTVArchiveModels.swift:215`); 30 s edge clamp (`LiveTVArchivePlayback.swift:58-61`); Start Over not named in the owner's Build 14 passes.
- **Resolution:** Owner confirms Start Over on three channels; opt-in edge probe in Live TV Diagnostics records archive lag and live delay.
- **Complexity:** S · **Regression risk:** None
- **Acceptance:** Documented archive lag and live delay for the owner's provider.

### L-03 · In-app Source Code link and notices describe Silo, not Kyro
- **Area:** Licensing · **Classification:** Defect · **Severity:** Medium · **Confidence:** High
- **Evidence:** `Screens/Settings/SiloLegalLinks.swift:5`; `SILO_SOURCE_URL` empty; `THIRD_PARTY_NOTICES.md`.
- **Resolution:** Set `SILO_SOURCE_URL` per build when source is published; Kyro-specific notices.
- **Complexity:** S · **Dependencies:** L-01 · **Regression risk:** None
- **Acceptance:** About › Source Code opens the build's own source.

### L-04 · Static FriBidi (LGPL-2.1) relinking relies on an unpublished archive
- **Area:** Licensing · **Classification:** Defect · **Severity:** Medium · **Confidence:** High
- **Evidence:** `THIRD_PARTY_NOTICES.md` "Source-based relinking".
- **Resolution:** Covered by the L-01 source archive.
- **Complexity:** S · **Dependencies:** L-01 · **Acceptance:** Archive contains the SwiftLibass sources and rebuild notes.

### P-08 · Sports has no automatic failover after a stream starts
- **Area:** Sports · **Classification:** Improvement · **Severity:** Medium · **Confidence:** High
- **Evidence:** start-only queue, 12 s per attempt, 30 s budget (`Kyro/Sports/Playback/KyroSportsPlaybackCoordinator.swift:151-153, 407-460`); "never tried automatically" comments.
- **User impact:** A feed that dies mid-game needs manual Other Streams.
- **Resolution:** One bounded automatic switch to the next verified or credible feed after the Live TV retune ladder is exhausted; respect a viewer-chosen feed; journal it.
- **Complexity:** M · **Dependencies:** P-07 accepted first · **Regression risk:** Medium
- **Acceptance:** Fixture: dead feed mid-game switches once to the next; viewer choice is not overridden; no loops.

### P-09 · Video and Live TV exclusivity not centralised
- **Area:** Playback · **Classification:** Research · **Severity:** Medium · **Confidence:** Low (theoretical)
- **Evidence:** `Kyro/Radio/KyroRadioPlaybackMachine.swift:276-284`.
- **Resolution:** One device check: Live TV in PiP, then start a movie. Only if both play, add Live TV ↔ video yield rules.
- **Complexity:** S · **Regression risk:** Low · **Acceptance:** Starting either stops or pauses the other.

### S-01 · Global ATS exception
- **Area:** Security · **Classification:** Improvement · **Severity:** Medium · **Confidence:** High
- **Evidence:** `iosApp/iosApp/Info.plist:66`.
- **Resolution:** Evaluate media-only exception plus app-level HTTPS rules for non-IPTV APIs; device test IPTV first.
- **Complexity:** M · **Regression risk:** Medium (IPTV playback) · **Acceptance:** IPTV, catch-up, radio and podcasts play; non-IPTV APIs refuse `http`.

### PF-02 / PF-03 · No usable device performance baseline for Rooms
- **Area:** Performance · **Classification:** Research · **Severity:** Medium · **Confidence:** High
- **Evidence:** `BUILD12-LIVETV-PERFORMANCE.md` (n = 1 to 3, Build 11); no Rooms launch numbers.
- **Resolution:** Owner runs a scripted 15-minute session and exports the journal (07 §5 step 1).
- **Complexity:** S · **Acceptance:** Median and p90 for each metric in 07 §5, at least 10 samples.

### PF-01 · Extensions carry full 39-language string tables
- **Area:** Performance / packaging · **Classification:** Improvement · **Severity:** Low · **Confidence:** High
- **Evidence:** Build 14 archive: 39 `.lproj` per extension, 262 KB English `Localizable.strings` each, about 14 MB per extension.
- **Resolution:** Limit extension string sources to what they use (`project.yml` includes `iosApp/Localizable.xcstrings` whole).
- **Complexity:** S · **Regression risk:** Low (extension text) · **Acceptance:** Each extension under 1 MB of strings; notifications and Live Activity text unchanged.

### T-01 · No aggregate test gate
- **Area:** Testing · **Classification:** Improvement · **Severity:** Medium · **Confidence:** High
- **Resolution:** `scripts/run-kyro-gate.sh` with fast and full tiers mapped by feature.
- **Complexity:** S · **Acceptance:** One command, one exit code, under 3 minutes for the fast tier.

### T-02 · Inherited `SiloTests` never run for Kyro
- **Area:** Testing · **Classification:** Research · **Severity:** Medium · **Confidence:** High
- **Resolution:** One approved, focused simulator run per consolidated build.
- **Complexity:** S · **Acceptance:** Results recorded; failures triaged as Kyro, Silo or environment.

### M-02 · Podcast library is one UserDefaults blob written on the main actor
- **Area:** Podcasts / data integrity / performance · **Classification:** Architectural risk · **Severity:** Medium · **Confidence:** High
- **Evidence:** `Kyro/Podcasts/KyroPodcastLibrary.swift:261, 798-808` (`@MainActor`, `try? JSONEncoder().encode`).
- **Resolution:** Measure `podcastCheckpointWrite` on the owner's library; then file or SQLite store with atomic writes and migration.
- **Complexity:** M · **Regression risk:** Medium (user data; backup formats) · **Acceptance:** No data loss across upgrade; write ≤ 5 ms or off the main actor; backups unchanged.

### P-13 · Engine pin about 23 releases behind
- **Area:** Playback · **Classification:** Architectural risk · **Severity:** Medium · **Confidence:** High
- **Evidence:** pin 7.56.0 + `a6fbf0a1`; upstream 7.79.1 (2026-12-07); Silo fork 14 commits ahead.
- **Resolution:** Evaluation checkout in M4: rebase Kyro patches, engine tests, benchmark. No merge without a measured win.
- **Complexity:** L · **Regression risk:** High · **Acceptance:** Benchmark shows no regression in any metric and a win in at least one.

### TD-03 · Silo upstream drift
- **Area:** Maintainability · **Classification:** Architectural risk · **Severity:** Medium · **Confidence:** High
- **Evidence:** last merge 2026-11-23; 52 file conflicts last time.
- **Resolution:** Monthly review of upstream commits; integrate fixes that matter; never restyle Silo files.
- **Complexity:** M per cycle · **Acceptance:** `kyro-upstream-integration.md` updated each cycle.

### TD-02 · Concurrency checking off
- **Area:** Code quality · **Classification:** Architectural risk · **Severity:** Medium · **Confidence:** High
- **Evidence:** Swift 5 mode; 52 `@unchecked Sendable`, 14 `nonisolated(unsafe)`, 86 `Task.detached`.
- **Resolution:** Targeted checking for Kyro folders, fixed in batches.
- **Complexity:** M · **Regression risk:** Medium · **Acceptance:** Zero targeted-concurrency warnings in `Kyro/` and `LiveTV/`.

### P-10 · PiP bound to AetherEngine
- **Area:** Playback · **Classification:** Architectural risk · **Severity:** Low now (Medium if a second engine is pursued) · **Confidence:** High
- **Evidence:** `Screens/Player/iOS/PictureInPictureCoordinator.swift:18`.
- **Resolution:** Only if M4 recommends a second engine.

### U-01 · Several shells in code
- **Area:** UI / maintainability · **Classification:** Architectural risk · **Severity:** Medium · **Confidence:** High
- **Evidence:** Rooms, Standard, legacy (`kyro.navigation.legacyShell`), iPad layout.
- **Resolution:** Owner decision: remove legacy now; decide on Standard.
- **Complexity:** M · **Regression risk:** Medium · **Acceptance:** Rooms host checks pass; links, widgets and shortcuts open the right page.

### U-06 · No Rooms screenshot baseline
- **Area:** UI · **Classification:** Research · **Severity:** Medium · **Confidence:** High
- **Resolution:** Owner screenshot set on the iPhone 16 Plus before the UI milestone.
- **Acceptance:** Baseline stored in the repository (no private data visible).

## Band 3 · Later or when convenient

| ID | Area | Classification | Severity | Confidence | Description and evidence | Resolution | Cx | Risk | Acceptance |
|---|---|---|---|---|---|---|---|---|---|
| P-06 | Playback | Architectural risk | Low | Medium | Live TV owns no Now Playing; external pauses unattributed; 1 s recovery grace (`BUILD14` §13) | Watch the diagnostics; consider Live TV Now Playing only if pauses are misattributed | M | Medium | Headphone pause on Live TV stays paused |
| P-11 | Playback | Research | Low | High | Seek confirmation bounds chosen, not measured (`LiveTVArchiveSeekPolicy`) | Tune from device seek journals | S | Low | Bounds justified by data |
| P-12 | Live TV | Incomplete | Low | High | M3U catch-up advertised only (`LiveTVArchiveModels.swift:36`) | Only if the provider uses M3U | M | Low | M3U archive plays |
| U-04 | UI | Improvement | Low | High | English Kyro strings in a 39-language app | Owner: declare English-only or localize | S/L | Low | No mixed-language screens |
| U-03 | UI | Improvement | Medium | High | Live TV chrome drawn separately per surface | Align through `LiveTVPlayerChromeLayout` | M | Medium | Same controls everywhere |
| U-05 | UI | Improvement | Low | High | "START" vs "Start Over" vs "Return to Live" wording | Small vocabulary | S | None | Labels consistent |
| U-07 | UI | Improvement | Low | Medium | Dynamic Type capped in the switcher; AX sizes untested | Include in baseline | S | Low | Usable at AX sizes |
| U-08 | UI | Research | Low | Medium | No small-screen checks | One pass with approval | S | None | No clipping |
| M-01 | Podcasts | Incomplete | Low | High | Trim Silence suspended since Build 161 | Fix with device test or remove | M | Medium | No dropouts over 1 h |
| M-03 | Radio | Incomplete | Low | High | IPTV radio metadata and EQ need engine work; Music Choice OCR experimental | Revisit with P-13 | M | Medium | — |
| M-04 | Letterboxd | Improvement | Low | High | No disk cache; refetch on cold launch (`reuseWindow` 30 min) | Cache last feed | S | Low | Page shows content offline |
| M-05 | Notifications | Research | Low | Medium | Remote push under sideload signing unverified | Device check; hide what cannot work | S | Low | No dead settings |
| M-06 | Shell | Improvement | Low | High | iPad gets the older layout | Owner decision | L | Medium | — |
| M-08 | Live TV | Improvement | Low | Medium | Many Live TV entry surfaces | Covered by U-03 | — | — | — |
| M-09 | Sports | Research | Medium | Medium | Match accuracy on the real lineup unmeasured | Count wrong/missing/duplicate matches on one busy day | S | None | Error rate recorded |
| PF-04 | Performance | Research | Low | High | Podcast writes on main actor (see M-02) | Measure first | S | None | Number recorded |
| PF-05 | Build | Improvement | Low | High | 13 files over 2,000 lines slow compiles | Split Kyro-owned ones only | M | Low | — |
| PF-06 | Letterboxd | Improvement | Low | High | Cold-launch refetch | See M-04 | — | — | — |
| PF-07 / T | Packaging | Defect | Low | High | 614 `._` files in the Build 14 IPA | Strip in packaging | S | None | 0 in `ipa-members.txt` |
| TD-04 | Code | Improvement | Low | High | Mixed build-number comments | Prefix future references | S | None | — |
| TD-05 | Config | Improvement | Low | High | Stale `com.continuum.play.downloads-refresh` (`Info.plist:10`) | Remove | S | Low | Downloads refresh still runs |
| TD-07 | Shell | Improvement | Low | High | Legacy shell retained | With U-01 | M | Medium | — |
| TD-08 | Live TV | Improvement | Low | High | 2,500-line Live TV files | Mechanical split after M2 | S | Low | Checks green |
| TD-09 | Tests | Improvement | Low | High | Host-check cast warning (`LiveTVModels.swift:2087`) | Protocol method | S | Low | Clean output |
| T-04 | Tests | Improvement | Medium | High | No real-media playback fixtures | Local fixture server | M | None | Benchmark runs offline |
| T-06 | Process | Improvement | Medium | High | Acceptance results not in the repository | Record in `RELEASES.md` | S | None | Every build has a row |
| L-05 | Trademark | Research | Low | Medium | `Silo.app` product name, README Silo TestFlight link and screenshots | Check against `TRADEMARK.md` before public distribution | S | Low | No Silo identity in a distributed build |
| D-02 | Data | Improvement | Low | High | Statistics only survive via `.kyromigration` | Export reminder | S | None | — |
| S-03 | Security | Info | Low | High | Keychain `AfterFirstUnlock`, not device-only | Note | — | — | — |

## Protect (working well)

| ID | What | Evidence | Protection rule |
|---|---|---|---|
| W-01 | Live TV pause attribution and bounded recovery | `LiveTVModels.swift:1425-1700`; 121 checks | Build 14 suite must pass on every Live TV change |
| W-02 | Archive seek coordinator | `LiveTVArchivePlayback.swift:93-310` | Same; time-shift reuses it, does not replace it |
| W-03 | One Live TV session and engine for Live TV and Sports | `LiveTVModels.swift:1825`; Sports driver | No second player for any Live TV feature |
| W-04 | Panel clock and archive URL builder | `LiveTVArchiveModels.swift:101-353` | Keep zone checks; never log URLs |
| W-05 | Shared Now Playing arbiter and radio/podcast exclusivity | `AetherVideoNowPlayingCoordinator.swift:26`; `KyroRadioPlaybackMachine.swift:243` | New audio owners go through both |
| W-06 | Live TV search ranking; Meilisearch server order | channel relevance checks; `BUILD9-MEILISEARCH-ORDER.md` | Do not re-sort server results |
| W-07 | Sports broadcast ranking and stream health | 114 checks | Ranking digest compared on change |
| W-08 | Letterboxd TMDB-ID verified matching | `LetterboxdSocialView.swift:445-472` | Never open a title on a title-only match |
| W-09 | Privacy-safe journal and redacted diagnostics | `KyroLifecycleJournal.swift` | Labels only; redaction on export |
| W-10 | Backup and migration coverage | `KyroMigrationBackup.swift:139-154`; 51 checks | New stored data gets a backup decision |
| W-11 | Shared image pipeline | `PosterImageCache` (Nuke) | No ad-hoc image loading |
| W-12 | Host-check harness | 51 scripts | Every Kyro change adds or updates a behavioural check |
