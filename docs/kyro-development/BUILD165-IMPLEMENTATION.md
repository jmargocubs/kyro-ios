# Build 165: Live TV player, catch-up and Sports player

Branch `kyro/ios-recovered`, on top of Build 164 and the Build 165 Search fix (`e8414b92`, not
touched). iOS only. No simulator was launched, no IPA was built, and nothing was tested on a phone
or against a real provider account.

## 1. Implemented features

- **Catch-up capability (Stage 1).** Xtream `tv_archive` / `tv_archive_duration` and M3U
  `catchup`, `catchup-days`, `catchup-source`, `tvg-rec` and `timeshift` (channel or `#EXTM3U`
  header) are parsed, kept in the channel catalog and shown in Settings → Live TV Diagnostics →
  Catch-up. The panel's clock comes from Xtream `server_info` (named zone, checked against the
  observed offset).
- **Full-screen overlay (Stage 2).** Reference A layout. Bottom-left: logo, channel, programme,
  window, Up next, elapsed / total and a full-width programme bar. Bottom row: Programmes (or
  Game), the quality label (FHD, 4K) on the settings control, Channels and LIVE. Top: Back, Picture
  in Picture and rotate. Centre: Pause, with the channel step (live) or 10-second skips (archive).
- **Programme panel (Stage 3).** In full screen, Programmes slides a strip over the playing
  picture: day tabs, programme cards ("Watch again", "Start over", "Starts in…", or why it is
  unavailable), favorite, the channel picker (search included) and LIVE. On the portrait watch
  screen, Details gains Start Over / Return to Live and a CATCH-UP timeline (Reference B). The
  standalone TV Guide is unchanged.
- **Catch-up playback (Stage 4).** Xtream archive playback of finished programmes inside
  retention, through the one Live TV session and engine, with seeking.
- **Start Over and Return to Live (Stage 5).** Only where the archive can play the programme on now.
- **Sports player (Stage 7).** A scoreboard in the programme block and a Game panel with status,
  line score, venue, broadcast, Other Streams and Channels.

## 2. Commits and files

| Commit | Stage | Main files |
| --- | --- | --- |
| `257f31c6` feat(livetv): detect and store IPTV catch-up capability | 1 | `LiveTV/Archive/LiveTVArchiveModels.swift`, `LiveTVArchiveCenter.swift`, `LiveTVProgrammeTimeline.swift` (new); `LiveTVModels.swift`, `LiveTVService.swift`, `LiveTVChannelCatalogStore.swift`, `LiveTVChannelCatalogImporter.swift`, `LiveTVDiagnosticsSettingsView.swift` |
| `85efae66` feat(livetv): play past programmes, Start Over and Return to Live | 4, 5 | `LiveTV/Archive/LiveTVArchivePlayback.swift` (new); `LiveTVModels.swift` (controller, session), `LiveTVPlayerView.swift` (engine archive route), `LiveTVArchiveCenter.swift` |
| `ee2af67d` feat(livetv): broadcast-style full-screen overlay with programme bar | 2 | `LiveTVFullScreenChrome.swift`, `LiveTVPlayerChromeLayout.swift`, `LiveTVPlayerView.swift` |
| `e5a2d6a4` feat(livetv): in-player programme strip and catch-up timeline | 3 | `LiveTVProgrammePanel.swift` (new), `LiveTVPlayerView.swift`, `LiveTVWatchView.swift` |
| `ed9d2223` feat(sports): scoreboard and game panel in the full-screen player | 7 | `Kyro/Sports/Playback/KyroSportsPlayerScoreboard.swift` (new), `KyroSportsPlaybackCoordinator.swift`, `KyroSportsHubView.swift`, `LiveTVPlayerView.swift` |
| `ecba78e7` test(ios): pin the Build 163 untouched-player check to its own range | 9 | `iosApp/Tests/KyroBuild163HostChecks.swift` |

Tests and scripts: `iosApp/Tests/KyroBuild165LiveTVHostChecks.swift`,
`iosApp/Tests/KyroBuild165PlaybackHostChecks.swift`, `scripts/run-build165-livetv-host-checks.sh`;
the Build 129 and 162 scripts compile the new archive files.

## 3. Provider findings

Verified against the code and Xtream's published response shapes, not against a live panel:

- `get_live_streams` sends `tv_archive` (0/1) and `tv_archive_duration` (days) as numbers or
  strings; both are accepted. A channel with `tv_archive` 1 and no duration is stored without a
  day count and is not offered (retention unknown).
- `player_api.php` `server_info` gives `timezone`, `timestamp_now` and `time_now`. Kyro uses the
  named zone only when it agrees with `time_now − timestamp_now` (to 15 minutes); otherwise the
  observed fixed offset; with neither, no catch-up is offered.
- `get_simple_data_table` lists archive programmes with `has_archive`, base64 titles, a
  panel-local `start` and a UTC `start_timestamp`. It is fetched only when a catch-up channel's
  panel opens.
- Archive URLs: two forms exist and panels differ:
  `/timeshift/{user}/{pass}/{minutes}/{YYYY-MM-DD:HH-MM}/{stream}.ts` and
  `/streaming/timeshift.php?username=…&password=…&stream=…&start=…&duration=…`. Kyro tries the
  path form first and the PHP form once if the first fails before any video, then remembers which
  works per provider. No other endpoint is assumed.
- M3U catch-up templates (`catchup-source` with `{utc}`, `${start}` and similar) vary by provider
  and cannot be validated without one, so M3U catch-up is recorded and described but not played.

## 4. Advertised vs verified

- **Advertised:** what the provider says (`tv_archive`, M3U attributes, `has_archive`). Stored per
  channel; shown as counts in Diagnostics.
- **Verified:** an archive request that reached moving video. Recorded per provider and URL form
  (`liveTV.archive.verification.v1`: format, counts and dates only, no URLs). A failure before
  video counts against that form; failures expire after 30 minutes.
- Nothing has been verified in practice: there was no provider account or device in this work.
  Diagnostics shows "Not tried yet" until a real request is made.

## 5. Archive and timeshift behaviour

- A programme is playable when the channel advertises an archive, the panel clock is known, it
  started at least 60 seconds ago, it lies inside retention (with a 15-minute margin) and the
  listings do not mark it unavailable. Upcoming programmes never play.
- Catch-up loads with `isLive: false`, `sequentialOrigin: true` and the programme's declared
  length. Seeks inside what the engine holds go to the engine; anything else re-requests from
  that minute. Start Over never seeks closer than 30 seconds to the broadcast.
- One session and one engine throughout: the live connection closes before the archive one opens,
  and Return to Live closes the archive first. An archive that plays to its end returns to live
  instead of freezing.
- Failures show Retry and Watch Live; live-only playback still has no rewind, skip or draggable bar.
- "Provider timeshift" in Xtream is this same archive path; there is no separate API.

## 6. Local DVR findings (Stage 6, deferred)

- AetherEngine has a disk-backed software DVR window (`LoadOptions.dvrWindowSeconds`, bounded by
  a quarter of free space and at most 2 GiB, plus `SoftwareDVRRetentionOptions`). Kyro has never
  enabled it: live channels load with no DVR window.
- The engine has no recording or export API, so a local recording feature would be new engine
  work.
- Enabling the DVR window would make pause and rewind real for every channel. It would also keep
  the provider connection open and write to disk the whole time a channel plays, which affects
  storage, battery and the provider's connection limit. None of that can be validated without a
  device and a long session.
- **Recommendation:** defer. Prototype later behind a Labs switch with a short window (for example
  10 minutes) and measure disk, memory and thermal behaviour on the iPhone 16 Plus first.

## 7. Live TV design changes

- Kyro's crimson LIVE red, the electric-blue accent for CATCH-UP / START OVER tags, dark glass
  controls and deep bottom scrim.
- Live-only playback: the programme bar shows broadcast progress with no thumb, the channel step
  sits around Pause, and LIVE is a status rather than a button.
- Archive playback: draggable bar (Start Over shades how far the broadcast has got), 10-second
  skips, "35:04 behind live", and LIVE as Return to Live.
- The programme block updates once a second only while the controls are visible, rolls to the
  next listing at the boundary, and never shows a provider placeholder ("No EVENT Today") or a
  stale guide as a programme; then it shows only the channel.
- Tap-to-hide, auto-dismiss, VoiceOver pinning and the Build 162–164 orientation behaviour are
  unchanged. The strip and game panel hide the overlay while open; a tap on the picture closes them.

## 8. Sports improvements

- Scoreboard in the logo slot: logos, abbreviations and scores (away, then home). There is no score
  for tennis or for a game without one.
- Text beside it: league and stream, matchup, status line.
- Game panel: LIVE badge and status, league · venue · broadcast, line score when the provider
  sends periods, Other Streams (the existing sheet and stream matching) and Channels.
- Freshness comes from the Sports Hub's existing feed and pinned-event refresh. The hub hands
  its newest copy of the playing event to the playback coordinator, which keeps only a changed
  copy of the same event. The player starts no polling, no paid services are used, and the Sports
  Hub layout is unchanged.
- Stats in the player were not added. They need the Stats tab's per-league services, which run
  only inside the hub.

## 9. Performance measurements (host, macOS)

- Archive capability lookup: 0.034 ms per channel (SQLite primary-key read, asserted < 5 ms).
- Capability is written in the same transaction as each catalog batch; orphan archive rows are
  pruned 1,024 at a time with the existing orphan pass.
- Channel catalog paging and search are unchanged (Build 162 suite: 26,880-channel All Channels
  first page + count 3.0 ms; search 7.6 ms; channel up 1.5 ms).
- Caches: capability 256 channels; listings 8 channels for 10 minutes (failures 2 minutes); one
  request in flight per channel; listing parse runs off the main actor and is capped at 400 rows.
- Overlay: 1 Hz redraw only while visible; guide lookups read the in-memory resident window,
  never disk, on the main actor.
- No on-device frame-time or memory measurements were taken.

## 10. Tests

`bash scripts/run-build165-livetv-host-checks.sh` (no simulator):

- Build 165 Live TV: 126 checks (parsing, panel clocks and DST, M3U attributes, real SQLite
  storage, URL construction with escaped credentials, availability, request math, verification,
  listings, timeline, overlay and panel policy, Sports wiring contracts).
- Build 165 playback: 32 checks (the real controller and session with a fake engine: archive
  tune, URL-form fallback, Retry, end returns to live, one engine, seeks, position maths).
- Regression chain, all passing: Build 165 Search 14, Build 164 200, Build 163 96, Build 162 114
  and Radio 22, Build 161 109, Build 146 73, and Build 129 66.

## 11. Release compile

**Passed: `** BUILD SUCCEEDED **`, 0 errors, no warnings in Build 165 files**, at `ecba78e7`, after
`xcodegen generate` picked up the new files:
`xcodebuild build -project iosApp/Silo.xcodeproj -scheme Silo -configuration Release -destination 'generic/platform=iOS' -jobs 2 CODE_SIGNING_ALLOWED=NO`.
It ran 16:07–17:10 on 2026-12-02, after another agent's build had finished; shared DerivedData was
reused, with no clean, archive or IPA. Log: `artifacts/build165/release-compile.log`. (The wrapper
script reported exit 1 only because zsh reserves `status`; the build itself succeeded.)

## 12. Remaining device acceptance

- Catch-up on a real Xtream account that advertises an archive: path vs PHP form, zone and DST
  correctness at programme boundaries, seeking, playing to the end, retention edges.
- Start Over on a programme in progress; Return to Live from both.
- That the provider does not count the archive and live connections twice when switching.
- Overlay layout on iPhone 16 Plus in landscape and portrait, Dynamic Type, VoiceOver.
- The programme strip and the portrait CATCH-UP timeline with real listings.
- The Sports scoreboard updating while the hub refreshes, and the Game panel's line score.
- Picture in Picture and orientation behaviour during archive playback.

## 13. Deferred items and blockers

- M3U catch-up playback (templates cannot be validated without a provider).
- Local DVR / pause-rewind for live channels (Stage 6).
- Stats in the Sports player panel.
- Full-screen access to the standalone TV Guide from the strip (the channel picker and the watch
  screen's Guide tab cover browsing).
- Archive playback on the inline Sports player and on tvOS (tvOS out of scope).
- No blockers for review. Device acceptance needs an approved IPA.
