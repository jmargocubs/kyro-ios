# Build 20 — compact iPhone Live TV and Sports schedules

Build 20 implements the [approved navigation-first Live TV direction](cross-platform-audit/10-COORDINATED-ROADMAPS.md)
on iPhone and the independently expandable Sports league rows shown in the
owner’s reference recording. It does not copy the recording’s filters,
navigation, or detailed event cards. No iPad Live TV layout or tvOS
implementation was changed.

## Source and release state

- Canonical Kyro X — iOS Local project, private `jmargocubs/kyro-ios`, branch
  `main`. Starting commit: `cc4849443c3a10fe407bd622a556537de9ec864c`
  (tag `kyro-ios-v1.0.166-build19-dev`). No tracked user changes or competing
  Kyro iOS assignment at preflight. Build 18/19 packages and the existing Build
  19 checksum file were preserved.
- Latest packaged and published build: [Build 19](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build19),
  1.0.166, SHA-256
  `7c21cf58de56729157e512ecd9524b3020bc631d9de9154f98d7b06824e40321`.
- Latest owner-accepted physical playback baseline: Build 14. The owner
  approved combining the outstanding Build 19 physical regression checks
  with the Build 20 test session, not marking either build accepted.
- Build 20 stops at local development and compile evidence. No IPA was
  created: this assignment prohibits public publication and the standing
  IPA policy mandates auto-publishing any verified build. The catalog is not
  a dependency for development or compilation.
- Development tag: `kyro-ios-v1.0.166-build20-dev`.

## What changed

**Live TV.** A compact iPhone landing page puts channel search and TV Guide,
All Channels, Favorites and Catch Up before a vertical provider category
list. It no longer builds heroes, horizontal shelves, Continue Watching,
Up Next or Recently Watched on that landing page. Rooms Home keeps its
personalized surfaces. The provider switch, normal channel browser, guide,
settings, and shell remain on their existing routes. Empty, loading, offline
and cached-error cases retain distinct messaging. Manage and the row context
menu offer pinning, hiding and provider-scoped ordering; existing pinned
and hidden choices survive. Category counts come from the existing
provider directory, not per-row channel scans.

**Catch Up.** The new destination browses a bounded, searchable local
directory of Xtream channels advertising an archive. It reads the active
catalog generation and does not open streams or poll programme lists while
browsing. Selecting a channel loads its existing archive timeline, grouped
by day, with available and unavailable finished programmes distinguished.
Playback taps recheck eligibility and use the existing programme archive
request and presenter; they do not tune the live feed first. The browser
does not turn M3U advertisements into unsupported playback or offer any new
Start Over/live-rewind entry. A new archive play asks the viewer to close PiP
first rather than disrupting a PiP restore or swapping it to the wrong stream.

**Sports.** Live Now remains in its original position and uses its existing
matching and watch action. In-progress schedule cards remain visible even
if a game has no verified Live Now stream. Remaining games are grouped in
dashboard league order with game counts and existing league symbols (there
is no existing league-logo source for these headers). League groups begin
collapsed, expand independently, and reset on a filter or date change;
refreshing the same selection does not collapse them. Expanded games keep
their existing detail, context menu, navigation and playback behavior.

## Scope and parity

Build 14’s seek coordinator, request/re-request path, clamping and player
session remain unchanged, as do Build 19’s skip controls and Radio code.
No engine changes, transient buffering overlays, Live TV runtime retune
changes, or Sports matching/playback changes. The new archive predicate is
opt-in and does not affect existing channel or Radio searches. There is no
server/API change and no Android, Roku, Web, or Apple TV UI to port: this is
private Kyro iPhone navigation and client-side schedule presentation. The
archive capability is not a new cross-platform playback contract.

## Host evidence

- 115 Live TV catalog/timeline/quality checks and 23 playback checks passed.
  In the real SQLite fixture, archive paging and FTS excluded unrelated
  providers, M3U advertisements and channels without archives.
- 766 Build 14 playback checks passed. The comparative script matched
  the Build 14 and candidate fixture traces. Its source comparison excludes
  only the additive catalog accessors; the seek and service playback paths
  still compare directly.
- 117 Sports host checks passed, including collapsed-by-default,
  independently expanded leagues, live schedule placement and retained
  game order. Ranking digest: `8900b992155cc1b0`.
- Category-order host probe passed legacy decoding, provider isolation,
  visibility, pin retention and persisted ordering. XMPlaylist's 83
  regression checks also passed.
- Build 18 Radio fixtures passed for identity and metadata cancellation,
  playback ownership, Radio Browser outage, and prepared search across
  26,880 synthetic catalog entries. This is not iPhone responsiveness evidence.
- The protected archive, player, presentation, Radio, Sports matching
  and engine files are byte-unchanged from Build 19. ShellCheck and
  `git diff --check` passed. No simulator, UI recording, provider
  request or physical-device test was run.

### Unsigned Release compile

XcodeGen and `xcodebuild` succeeded for `Silo`, Release,
`generic/platform=iOS`, `-jobs 2 ARCHS=arm64 CODE_SIGNING_ALLOWED=NO`.
The app and Notification Service, Downloads Activity and Widgets
extensions were verified at 1.0.166 (20), arm64, minimum iOS 18.0, unsigned
and without embedded provisioning profiles. The app remains **Kyro X**,
bundle `com.cubbiestream.kyro.rooms`, with the existing extension IDs.
Main executable SHA-256:
`7d5442aa735226e8cd587b741ddbd5e4fbc8c33d3dbedb8f983fd34119d87118`.
This is compile-only evidence, not an install or rendered check.

## Combined owner acceptance checklist

1. Confirm Kyro X 1.0.166 (20) and existing login, providers, favorites,
   podcast resume and settings. Confirm iPhone Home shows search immediately
   and only vertical navigation/categories, with no horizontal shelves.
2. Open search, Guide, All Channels and Favorites; verify results, native Back
   and edge swipe, and that returning from a category lands where expected.
   With two providers, pin/hide/reorder a category, switch, and verify the
   preferences belong to the first provider. Check empty/failed states and
   large text.
3. Open Catch Up on Xtream and M3U. On a supported channel, browse programmes
   without starting video; play a finished item, retry a failure, and check
   Return to Live. Verify unavailable rows do not play. If PiP is already
   running, confirm that the browser explains why a new archive cannot start
   until PiP is closed.
4. A/B one programme against Build 14: portrait and fullscreen, both skip
   directions, six rapid taps, near the hide deadline and programme edges.
   Verify immediate input acknowledgement, actual video landing, provider
   re-request, paused playback, PiP restore, no transient buffering overlay,
   and VoiceOver/Reduce Motion. Use the
   [Build 19 trace instructions](BUILD19-DEVELOPMENT.md#archive-findings-and-diagnosis)
   for any divergence.
5. In Sports, verify Live Now and event playback stay at the top. Expand two
   leagues, collapse one, change date/filter, refresh, and open an event
   detail. Compare counts, filter results and in-progress events; confirm the
   existing pinned player, stats, favorites and stream discovery still work.
6. Run the [Build 19 Radio checks](BUILD19-DEVELOPMENT.md#owner-checklist-before-physical-acceptance):
   SiriusXM switching and unconfirmed listings, Music Choice validation,
   iHeart/ICY and logo fallback. Check ownership handoff, Home, Radio search
   and podcast resume against Build 18.
