# Build 19 — archive skip feedback and Radio metadata

Development only. No Build 19 IPA, publication, simulator or physical-device
interaction. Private packaging and physical acceptance are separate gates.

## Starting point and artifact evidence

Kyro X — iOS, canonical Local project `jmargocubs/kyro-ios`, branch `main`.
Start: `55b2f6784f98d25cfcffe15152864e136b35eb49`, a documentation-only
descendant of the Build 18 tag. No competing Kyro iOS assignment, existing
Build 19 implementation, or tracked edit was found at preflight. The unrelated
Xcode build observed at preflight completed before starting the Release build.
The pre-existing untracked Build 18 IPA was left untouched.

| State | Evidence |
|---|---|
| Build 14, last owner-accepted playback baseline | Tagged source `9512456956af84adad9c0fb1571d80d93e59eed9`. [Prior archive audit](BUILD17-RESTORATION-AND-RESPONSIVENESS.md) records IPA checksum `00444dddf3af4117d328173b22586e80a34765b15c25a0bba80bd74460681204` and 1.0.166 (14), Rooms, unsigned arm64 Release overrides. Do not infer the packaged config from the tag's raw 1.0.167 defaults. |
| Build 17, prior private packaged candidate | Recorded source `a550bf859767d7fd3fa7ad9d09388c97926ec483`. Its tracked config carries forward the Build 14 Rooms overrides and stamps 1.0.166 (17). Its only runtime deltas from the Build 14 tag are the three archive-chrome files. Build 14 and 17 IPA bytes were not reverified in this run. |
| Build 18, latest local packaged artifact found, not accepted | Tag `5c3f0e8851d23adfba0ef353b8a4861a7c2081cc`. The local 49,814,704-byte IPA has a valid ZIP, arm64 executable, display name Kyro X, bundle `com.cubbiestream.kyro.rooms`, 1.0.166 (18), iOS 18.0 minimum, and no embedded app profile. IPA SHA-256: `e0eb496e95787e515a94d4df703094f30bf117098be654e9380e252cd330ca33`. Its executable SHA-256 `d095d6866d70344f451638c8b426060fc6b08c1980c27740e2784dc229758274` differs from the Build 18 report's standalone compile. Exact source-to-IPA linkage and distribution beyond the owner test are not independently verified. Owner report: 16 pass, 6 fail, 3 untested; not an approved baseline. |
| Build 19, current development | Local checkpoint `kyro-ios-v1.0.166-build19-dev` only. No candidate IPA. |

Build 17 → 18 preserved the archive controls, seek coordinator and session
implementation, adding only the Live TV catalog projection and accessor in
that subsystem. Build 19 preserves the Build 14 seek/session and engine inputs:
same pending target, clamping, ±10 seconds, local seek, coalesced provider
re-request, seek landing rules and return to live. No direct live rewind, DVR,
new Start Over, catch-up routing, PiP or loading-overlay change.

## Archive findings and diagnosis

- **Source-level gap:** The hide timer restarted at activation, not on native
  press-down. Its deadline could disable an in-progress touch. Both the
  portrait and fullscreen skip buttons now extend the existing idle deadline
  at press-down; activation still calls the same synchronous action once.
- **Source-level gap:** Portrait buttons were built inside the one-second
  position timeline. The buttons now sit outside that timeline, so position
  refreshes do not depend on rebuilding the transport subtree. This does not
  prove SwiftUI had discarded state or touches.
- **Feedback:** The native button draws an immediate high-contrast outline at
  press-down and holds it for 240 ms after activation. A repeated activation
  extends the hold; it does not wait for the prior highlight or seek. The
  rectangular targets stay 44/52 pt, the highlight does not take hits, and
  Reduce Motion removes the glyph scale. VoiceOver still gets the named native
  buttons. The highlight acknowledges input, not seek success.
- **What was not reproduced:** The background tap layer sits behind the
  controls, decorative scrims and the position badge do not take hits, the
  progress drag is local to the bar, and the buttons are not disabled while a
  seek is pending. Chrome is intentionally not hittable when hidden. Neither
  source nor fake-engine traces establish the physical failure's cause:
  SwiftUI/AVKit gesture arbitration, frame delivery, main-thread delay, a
  clamped target, provider refusal or delayed engine landing remain possibilities.

For an owner capture, use **Live TV Settings → Diagnostics → Prepare Playback
Diagnostics → Share Playback Diagnostics**. New `livetv archive_skip_pressed`
and `archive_skip_activated` lines use fixed orientation/direction labels and
show native pressed state and activation/acknowledgement/dispatch request.
Correlate adjacent session `seek_request` serials with `seek_landed`,
`seek_reconciled`, refusal, supersession and re-request events. Instruments'
`ArchiveSkipInput` signposts separately mark acknowledgement and dispatch.
Neither trace sees the raw touch or proves a frame was rendered. A short
owner screen recording can show the highlight and actual video landing.

## Radio capability and fallback

| Source | Reads on the playing session | Limits and fallback |
|---|---|---|
| SiriusXM IPTV | Exact XMPlaylist directory identity; shared public feed for broadcast song and artist. Existing song-level guide/recognition still take precedence. | Global two-minute request floor plus cache/Retry-After, fresh feed reuse on switches, no older-page crawl. No fuzzy season aliases or local IPTV channel numbers used for identity. Inactive seasonal stations may not appear in the public directory. Listings are labeled unconfirmed, age out and never enter history as observed listening. Station logo instead of third-party promotional art. |
| Music Choice IPTV | Existing opt-in foreground screen-text reader on frames from the same playing connection. Vision results require catalog validation; a second confirmation is needed for history. Existing song-level guide and opt-in recognition remain available. | Not general stream metadata. No frames, ambiguous layouts or unavailable catalog leave the logo/station, not a guessed song. OCR is off by default and foreground-only. Shazam requires a correctly authorized signing team; no signing change. |
| iHeart custom stations | Existing provider service for eligible numeric station IDs and in-band metadata from the AVPlayer item. | Use matched responses only. An expired provider track now releases the in-band path even if the provider request loop is asleep or backing off. Artwork falls back to station logo unless paired embedded artwork is available; no new provider artwork fetch. |
| Radio Browser, public and custom internet stations | ICY StreamTitle and HLS/ID3/common timed metadata via the existing AVPlayer item. Complete structured title/artist outrank a composite ICY string in the same event. | A failed metadata load or artist-only fragment no longer clears the title. A parseable song with paired eligible embedded artwork can show the cover; otherwise the station logo remains. Radio Browser provides station metadata, not a general current-song API. |
| Stingray/other provider IPTV | Valid song-level EPG or existing opt-in recognition; Aether exposes only an open-time container snapshot. | No midstream ICY/ID3 feed on the pinned engine path. Do not show the static snapshot as a current song or open a second stream to fill the gap. |

Active Radio subscriptions retain the existing station/generation checks and
cancellation. Artwork decode stays bounded and tied to the current recording.
XMPlaylist no longer makes every station switch wait for a different
single-station request if a fresh shared feed is available. A cache miss,
expired song, backoff, unmatched ID or a relay out of step with the broadcast
can still produce no match. A single public probe returned HTTP 200,
`max-age=120`, 1,000 results across 173 reported channel IDs, and no next page.
This is host endpoint evidence, not an IPTV or installed-app test.
The public directory showed Christmas Spirit as channel 79 and advertised a
600-second cache lifetime. The inherited five-minute server-date guard can
reject an otherwise fresh CDN directory response if it arrives with an older
origin Date; the sampled directory was fresh. Compare that guard with HTTP
Age before relaxing it, and check for `endpoint=directory reason=server_clock`
in any owner reproduction.

References: [XMPlaylist API guidance](https://xmplaylist.com/docs),
[API schema](https://xmplaylist.com/api/spec), [terms](https://xmplaylist.com/tos),
[Apple timed metadata](https://developer.apple.com/documentation/avfoundation/avplayeritemmetadataoutput),
and [Radio Browser station schema](https://docs.radio-browser.info/).
No paid API key, second playback connection, scraping or new artwork service.

## Presentation and platform parity

Radio now shows song, then artist, with the station/live status secondary in
Modern Stream, Crimson Noir and Classic Walnut. Without a song, the station
is the heading. A matching embedded cover takes the artwork slot; otherwise
the station mark remains. Scrollable layouts let names wrap; no additional
marquee or playback-driven text animation. Live TV handoff actions now follow
the core Radio controls. Theme/background, transport, favorites, EQ, sleep
and station navigation use the existing paths.

Read-only tvOS reference: `af07a38ad8943533761d0585b5c6dcb442dcbf26`.
tvOS shares strict station identity and timed metadata concepts but still
uses the one-station XMPlaylist path, and its native Radio UI/engine routing
are separate. Candidate follow-up: port the shared-feed cache and metadata
handling independently after iOS acceptance. Music Choice screen-text
validation stays iOS-only research. Touch and press acknowledgement are
iOS-specific. No server API or Silo Android, Roku or Web behavior changed:
these flows belong to the private Kyro clients.

## Host regression evidence

- Build 14 playback: 766 checks passed. The direct vs acknowledged action
  benchmark measures only activation-to-dispatch on the host. Six rapid
  activations were counted individually while the fake engine was held.
- Comparative playback fixtures: Build 14 and candidate traces matched,
  including paused seeks, refusal, coalesced request, landing and cancellation.
- XMPlaylist: 83 checks passed, covering recorded station replies, synthetic
  shared-feed channel isolation, switch reuse, expiry, identity conflict and
  backoff. The Music Choice catalog policy and search host checks also passed.
- Build 18 Radio fixtures passed for the prepared search index, metadata
  matching/cache/cancellation, playback ownership and Radio Browser outage.
  Search checked 26,880 synthetic rows; this is not a physical-device timing.
- Static protection check: no changes to the Build 18 seek/session, engine
  pin/patches, station playback machine, standalone search, Sports, startup
  or video player sources. `git diff --check` passed.

### Unsigned arm64 Release

XcodeGen and the `Silo` Release build succeeded with
`-destination generic/platform=iOS -jobs 2 ARCHS=arm64 CODE_SIGNING_ALLOWED=NO`
on Xcode 27.1 (27A9275). The app identifies as **Kyro X**, **1.0.166 (19)**,
`com.cubbiestream.kyro.rooms`, arm64, iOS 18.0 minimum. Notification Service,
Downloads Activity and Widgets match the build/version, minimum OS and
architecture under the existing bundle ID prefix. The app and extensions
were unsigned, with no embedded provisioning profiles. Main executable
SHA-256: `30e25376087c2a6baf73881f2bc7debb4d97fae4c6ab12cf0cb103cb97e341dd`.
Compile-only evidence; it does not exercise installation, signed capabilities,
on-device rendering, provider behavior or playback.

## Owner checklist before physical acceptance

1. A/B on one catch-up programme against Build 14. In portrait and fullscreen,
   tap each direction once, then six times rapidly, including alternating
   directions. Test near the idle hide deadline, with VoiceOver and Reduce
   Motion, and near the programme boundaries. Distinguish missing highlight,
   no accepted target, unchanged/clamped target and delayed picture.
2. Repeat across an out-of-buffer provider seek, paused playback, PiP,
   Return to Live and channel switch. Confirm no transient seek/buffering
   overlay and export the relevant timestamps if it fails.
3. Sample Christmas Spirit, Hits 1, Classic Vinyl and a station without a
   listing. Record station switching A → B → A; check labels, track expiry,
   album art vs station fallback, and no cross-station or false history.
4. With screen text enabled, sample two Music Choice stations in the
   foreground. Check Station Info status. For a refusal, share only an
   explicitly captured frame you have reviewed. For radio metadata, share
   only the relevant `radio xm_*`, `track_changed`, `track_artwork`,
   `musicchoice_ocr` and `iptv_metadata` lines from **Copy Playback and Sports
   Log** after review; do not include private provider or account information.
5. Check iHeart and a known ICY or HLS station, then a no-metadata station.
   Verify long song/artist names and the station fallback at large text
   sizes. Check EQ, sleep, favorites, Lock Screen, audio ownership handoff,
   search typing, Home and podcast resume against the Build 18 behavior.
