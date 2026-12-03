# Build 166: catch-up timeline and compact quality selector

Branch `kyro/ios-recovered`, on top of Build 165 (`ffc2be4f`). iOS only. No simulator was
launched, no IPA was built, and nothing was pushed. Catch-up playback against the real provider
is still unverified; see sections 1, 2 and 9.

## Commits

| Commit | Stage | Main files |
| --- | --- | --- |
| `860f3005` | 1. Provider diagnostics | `Archive/LiveTVArchiveModels.swift` (`LiveTVArchiveListingStats`), `Archive/LiveTVArchiveCenter.swift`, `Archive/LiveTVArchivePlayback.swift`, `Screens/Settings/LiveTVDiagnosticsSettingsView.swift` |
| `96e04fcb` | 2. Portrait timeline | `LiveTVWatchView.swift`, `Archive/LiveTVProgrammeTimeline.swift`, `LiveTVProgrammePanel.swift` |
| `36a27c52` | 3. One-tap playback | `LiveTVWatchView.swift`, `LiveTVService.swift`, `Archive/LiveTVArchivePlayback.swift` |
| `a9df42f8` | 4. Quality selector | `Archive/LiveTVQualityVariants.swift`, `LiveTVQualitySelector.swift` (new), `LiveTVChannelCatalogStore.swift`, `LiveTVService.swift` |
| `61dc09f8` | 5. Full screen | `LiveTVPlayerView.swift` |
| `d71eca24` | 7. Checks and report | `Tests/KyroBuild166LiveTVHostChecks.swift`, `Tests/KyroBuild166PlaybackHostChecks.swift`, `scripts/run-build166-livetv-host-checks.sh`, this report |

All paths under `iosApp/iosApp/` unless stated.

## 1. Provider capability findings

Sources: the paired iPhone 16 Plus's credential-free journal (`kyro-lifecycle.log`, copied over
USB) and the reference screenshots. The channel catalog database was **not** copied: its stream
URLs embed the account's credentials.

- **Catch-up is advertised and the panel's programme list works.** On Build 165, opening a
  channel's watch screen made one `get_simple_data_table` request (2026-12-03 02:07 UTC):
  `ok=true count=51 flagged=10`. So at least one channel advertises `tv_archive`, the panel
  answers the listing endpoint, and it marks programmes with `has_archive`.
- **Only 10 of 51 listings were flagged.** It is not yet known whether that is the retention
  edge, upcoming programmes being counted, or a panel that flags only some programmes. Build 166
  logs the split (flagged / unflagged / unmarked past programmes, how many fall inside the
  advertised window, the oldest flagged age) so the next device run answers it.
- **No archive request has ever been made by Kyro on the phone.** The journal has no
  `archive_request`, `archive_verified` or `archive_failed` line. URL form (path or PHP),
  seeking, Start Over and playback to the end are therefore unverified.
- **Retention per quality version** (from the reference screenshots of the same provider's
  ESPN): 4K "No replay", FHD "2 days of replay", Standard "2 days of replay". So versions do
  differ, and Kyro now reads each version's own `tv_archive_duration`.
- **Provider time zone:** not observable from the Mac. Kyro uses `server_info` (named zone checked
  against `time_now`/`timestamp_now`), and Build 166 logs whether the listing timestamps agree
  with it (`offsets_agree`, plus an `archive_zone_mismatch` line). Nothing is corrected silently.
- **Historical EPG:** available through the panel's list (51 entries in one answer). The guide
  itself keeps only 6 hours of the past.

Advertised vs verified: advertised = catalog flags and `has_archive`; verified = an archive
request reached moving video on this device (Diagnostics → Catch-up, "Archive playback").
Current state: advertised yes, verified no.

### Programme vs video mismatch in the reference (IMG_8880)

The archive for "College Basketball: Alabama at Miami" (8:15–10:15 PM) shows Kentucky at
Virginia, second half, 1:52 left, 39 seconds in. The guide lists Kentucky at Virginia at
6:15–8:15 PM. An hour's zone error would show a different point in a game or another programme,
not the last two minutes of the previous one. This matches the 6:15 game overrunning its slot,
which is normal for live sports. No timestamp correction was made; Build 166 records the
listing-vs-clock agreement so a real offset would show up in the journal.

## 2. Catch-up playback verification

Not verified on a provider. Automated checks cover request construction, the panel zone, URL
forms, one connection at a time, and the session's transitions. Device acceptance is listed in
section 9. New journal lines for that run: `archive_listings` (counts), `archive_zone_mismatch`,
`archive_first_frame` (ms to first frame, programme age), `archive_seek_engine`,
`archive_seek_rerequest`, `quality_switch`.

## 3. Portrait timeline

- Header: close (chevron, stops playback as before), channel name, Channels (swaps the timeline
  for the existing guide, which keeps its state), favorite.
- Player, then the programme playing: title, channel and window, and LIVE (red dot while live,
  scrolls the list to now; grey dot from the archive, Return to Live).
- One newest-first list underneath, grouped Tomorrow / Today / Yesterday / "Monday,
  November 30": up to three upcoming programmes, the one on now (bold, white marker, broadcast
  progress, START when Start Over works), then earlier programmes back through the archive. The
  archive programme playing is red with its own position bar. No date tabs.
- Only programmes inside retention, with a known panel zone and not flagged `has_archive = 0`,
  get a play control. Missing listings stay gaps. A channel without catch-up keeps its schedule
  and says "Catch-up isn't available on this channel".
- The Details tab is gone: its programme line, description (row Details), upcoming schedule,
  Full Screen and Picture in Picture are covered by the new layout.

## 4. One-tap playback

- Tapping an earlier programme (row or play button) plays it in place through the same session;
  live or the previous programme stops first. Title, window, CATCH-UP tag and timeline marker
  follow the session. Details are in the row's menu and a VoiceOver action.
- The portrait player shows position / length, 10-second skips and a scrubbable bar during
  archive playback only. Failures show Retry and Watch Live. A request that cannot be addressed
  (no zone, both URL forms failed recently) says so on its row.
- **Bug fixed:** opening full screen, or restoring from Picture in Picture, over an archive called
  `playPresentedChannel`, which retuned to live and lost the programme and position.
  `LiveTVArchiveContinuity` now keeps an active archive on the same channel.

## 5. Compact quality selector

- The quality label on the player ("FHD ⌃") opens a popover anchored to it
  (`presentationCompactAdaptation(.popover)`), never a sheet: a 264-point dark surface, "Quality",
  a row per version with Kyro's accent checkmark and the version's replay. Tap outside dismisses;
  choosing a version dismisses and switches. Audio, subtitles and picture keep their own control.
- Versions are separate provider channels, found locally with one exact-token catalog search and
  a strict rule: names identical apart from trailing quality tags, same provider, and a shared
  category or guide ID, or a quality category. "ESPN 2", "ESPN Deportes", "CA: ESPN" never group.
- AetherEngine exposes no adaptive level selection, and live IPTV streams here are single
  renditions, so there are no adaptive levels to list. The popover says each version is a separate
  provider channel and shows the engine-detected quality separately ("Stream detected as FHD").
- An untagged channel with no versions shows the detected label; the popover then has one row.

## 6. Quality switching

- Live: tunes the chosen version (same session, favorites untouched, original IDs kept).
- Archive: plays the same programme from the same minute on that version (Xtream addresses
  whole minutes), one connection at a time. A version that cannot play it (no archive, retention
  too short, replay unknown, no panel zone) is disabled with the reason. The archive is never
  switched back to live silently.
- The per-programme `has_archive` flag comes from the original version's list; the target
  version is judged on its advertised retention. If its archive refuses, the normal URL-form
  fallback, Retry and Watch Live apply.

## 7. Performance

- Version lookup: 4.5 ms in a 20,006-channel SQLite catalog (host), bounded to 120 rows, once per
  channel per player surface; no provider requests.
- Programme lists: still one cached `get_simple_data_table` per archived channel (10 minutes,
  failures 2 minutes, one request in flight). Portrait and full screen share that cache.
- The timeline is a `LazyVStack` rebuilt on the minute clock; only the playing archive row ticks
  every second, and the archive chrome ticks once a second only while the controls show.
- One engine and at most one provider connection across live → archive → archive → version
  switch → live (checked with a counting fake engine).
- The watchdog deadlock correction and playback controller timing were not touched.
- No on-device frame-time or memory measurements were taken.

## 8. Automated tests

`bash scripts/run-build166-livetv-host-checks.sh` (no simulator):

- Build 166 Live TV: 84 checks: listing statistics and offset agreement, timeline ordering,
  day grouping and long dates, retention edges, `has_archive`, unknown zone, no invented rows,
  now-playing identity, full-screen/PiP continuity, quality name parsing, version grouping
  (including the near-miss names), per-version replay text, archive switch choices and
  retention per version, retargeted URL in the panel zone, the real SQLite lookup (exact tokens,
  provider scope, injection, bounds, 4.5 ms), and the popover / full-screen / one-tap wiring.
- Build 166 playback: 17 checks through the real controller and session: live → archive,
  archive → archive, seeking, archive version switch at the same minute, Return to Live, live
  version switch, Start Over identity, one engine and one connection.
- Regression chain, all passing: Build 165 Live TV 126, Build 165 playback 32, Build 165 Search
  and Radio favorites 32, Build 164 200, Build 163 96, Build 162 114 and Radio 22, Build 161 109,
  Build 146 73. Log: `artifacts/build166/host-checks.log`.

Two Build 165 source-text checks were updated to the moved portrait code (same contracts).

## 9. Release compile

**Passed: `** BUILD SUCCEEDED **`, no errors, no warnings in Build 166 files**, at `61dc09f8`
after `xcodegen generate` picked up the two new files:
`xcodebuild build -project iosApp/Silo.xcodeproj -scheme Silo -configuration Release -destination 'generic/platform=iOS' -jobs 2 CODE_SIGNING_ALLOWED=NO`.
Shared DerivedData reused; no clean, archive or IPA. Log: `artifacts/build166/release-compile.log`.

## 10. Remaining physical-device acceptance

On the iPhone 16 Plus with the Xtream account, after the Build 166 IPA:

1. Open ESPN FHD. Diagnostics → Catch-up: "Last programme list", "Marked in the archive",
   "Guide times agree".
2. Play a programme from yesterday: first frame, picture matches the listing, `archive_verified`
   (which URL form). Seek with the bar and the skips (`archive_seek_engine` or `_rerequest`).
3. START on the programme on now; Return to Live from both.
4. Tap another earlier programme while one plays.
5. Quality: FHD → Standard during an archive (same point), 4K shown as unavailable; switch while
   live.
6. Full screen and back, rotation, and Picture in Picture during an archive: same programme and
   position.
7. Let an archive play to its end (returns to live).
8. Check whether the provider counts a second connection during switches.
9. A channel without catch-up: schedule only, no play controls.
10. Pull `kyro-lifecycle.log` over USB and read the `archive_*` and `quality_switch` lines.

## 11. Deferred and blockers

- Provider playback verification (needs the device run above).
- M3U catch-up playback (templates unvalidated); local DVR (not authorized).
- Adaptive quality levels (not exposed by AetherEngine; none in the current streams).
- A seek after a version switch lands on the minute, not the second.
- Per-version `has_archive` flags would need a second programme-list request; not made.
