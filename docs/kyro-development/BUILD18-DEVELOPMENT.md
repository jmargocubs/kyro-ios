# Kyro X — iOS Build 18 development

Build 18 passed the unsigned arm64 iOS Release compile and host verification.
It improves radio discovery, song details, and playback handoff without changing
the Live TV player or the iOS navigation. It is not packaged or physically
accepted.

## Source and release state

| State | Evidence |
|---|---|
| Development | Canonical `kyro/ios`; parent `05a47f626eecb089356100a3382cf4b4d7645928`. The local annotated tag `kyro-ios-v1.0.166-build18-dev` points to the exact checkpoint commit containing this report. Resolve it with `git rev-parse 'kyro-ios-v1.0.166-build18-dev^{commit}'`. |
| Protected runtime | Build 17 `a550bf859767d7fd3fa7ad9d09388c97926ec483` is an ancestor. |
| Read-only tvOS comparison | `d52e251dfae6e674a9243405bf7f9966bf9b59c0`, including Exp 11's radio changes. No tvOS edits. |
| Latest packaged iOS | Private Build 17 from `a550bf85`; physical acceptance pending. No Build 18 IPA. |
| Latest owner-confirmed playback | Build 14, `kyro-ios-v1.0.166-build14-dev` at `9512456956af84adad9c0fb1571d80d93e59eed9`. |

The Release-compiled and regression-tested runtime/configuration diff has
SHA-256 `8d80498475ecb0a11ae26de7ce20be6992c5ae112b902b32e4b890c39d439cc3`.
Checkpoint review confirmed the same fingerprint: the binary Git diff of
`iosApp/iosApp` and `iosApp/project.yml` against the parent, excluding the
new `KyroRadioSearch.swift`, followed by the new-file diff for that file.
Documentation clarifications do not change that fingerprint. This is not an
IPA checksum.

Preflight confirmed the T3 project, branch, clean tracked state, and both
required ancestors. The owner's untracked `artifacts-build10.uSoBrQ/`,
`artifacts-build12.HAugyy/` and `data/` were preserved. The tvOS assignment
used its own worktree. Neither compile was active at checkpoint closeout.

## Radio parity

- **SiriusXM.** Ported tvOS's provider/region/quality normalization into the
  existing XMPlaylist client. Exact names, verified guide IDs and deeplinks
  identify a station. Conflicting names or explicit channel numbers fail
  closed. Existing channel-evidence checks, bounded caches, and backoff remain.
  XMPlaylist polls only the current station, stops when paused or replaced,
  and never writes a broadcast listing to listening history.
- **Discovery.** The iOS list now ranks the full enabled local IPTV catalog
  and custom-source indexes rather than ranking a truncated SQL page. Names
  outrank genres; aliases cover Christmas, Xmas, Navidad, and other variants.
  SiriusXM directory genres and descriptions extend seasonal matches. Lists
  show 40 initially and report their totals; expansion shows at most 300
  ranked results per section. The separate Possible Music Channels tier is
  heuristic (at most 5,000 candidates per provider), not part of collection
  counts or Home. Internet Radio remains server-paged.
- **Resilience.** Radio Browser failover distinguishes a service outage from
  an empty or unreachable search. After failover fails, a 60-second minimum
  hold suppresses repeated requests; a longer numeric `Retry-After` wins.
  iOS does not add tvOS's labeled stale-result display. Superseded searches
  cancel their ranking work. Catalog projections omit stream URLs and use
  the existing catalog; custom-source refresh cannot mark an old index current.
- **Playback handoff.** Retained Radio's existing Live TV/Sports, podcast,
  audiobook, and video play claims. Video autoplay now yields Radio even
  when it bypasses explicit Play. A paused preload and browsing do not
  claim audio. No automatic Radio resume after competing media. The audio
  session, route and interruption handlers, remote controls and transport
  state machines remain in place.

The [parity matrix](cross-platform-audit/03-FEATURE-PARITY-MATRIX.md) records
source-level parity separately from device checks. The
[shared manifest](cross-platform-audit/shared-files.txt) declares three
byte-identical utility files; its checker reads Git blobs and neither
synchronizes nor writes the tvOS checkout. Future coordination should use
the ranking rules, exact identification/fallback rules and host fixtures,
not copy iOS or tvOS views or move networking and player code into a core.
These are private Kyro Apple-client changes; no Silo server contract or
upstream Android, Roku or Web behavior changes.

## Metadata and artwork

| Source | Behavior and limits |
|---|---|
| Native ICY/HLS; song-level guide | Existing sources stay authoritative. Artwork is accepted only with title and artist in the same timed event, capped at 2 MB and downsampled off the main actor to 768 px. A new track drops the old cover immediately; the new cover fades in over the station logo in the modern player. No second stream. |
| [XMPlaylist API](https://xmplaylist.com/api/spec) | Uses the free current-station endpoint with a 60-second minimum across station changes, a daily directory cache, server freshness and retry deadlines. Never polls each station or scans historical pages. Broadcast and relay can disagree, so listings stay labeled unconfirmed. No paid endpoint or Spotify artwork. |
| [MusicBrainz](https://musicbrainz.org/doc/MusicBrainz_API), [data license](https://musicbrainz.org/doc/About/Data_License) | Text-only, non-commercial enrichment. Sends artist and song title only. Accepts a missing album only when exact artist and title agree and official releases converge on one album name. Multiple possible albums, truncated search results, missing artist, and edition mismatches stay blank. At least two seconds between starts, one request in flight, bounded memory cache (200 entries), and failure hold. |
| iHeartRadio, Music Choice, Shazam | Existing iHeart song details are optional; native metadata remains available when the service does not identify a song or fails. Retained Music Choice's experimental existing-session OCR and iTunes text validation, and the existing opt-in Shazam path. No new decoder, account, signing service or endpoint for them. |
| [iTunes Search API](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/index.html) | Retained for catalogue text validation in the experimental Music Choice OCR path. The response can still include an artwork URL, but Build 18's Radio player does not request that image or display it in Now Playing or song history. Apple limits this artwork to store promotion under its terms; Kyro's Radio player is not a store promotion surface. |
| [Cover Art Archive](https://musicbrainz.org/doc/Cover_Art_Archive), [API](https://musicbrainz.org/doc/Cover_Art_Archive/API) | Evaluated but not integrated. The public API can return covers by MusicBrainz release ID, but public access is not a blanket licence to reuse the images. Build 18's text-only album match also does not establish which release edition supplied the stream. Build 18 makes no Cover Art Archive requests. |
| Other external artwork | The Radio player does not fetch catalogue covers supplied by Spotify, iHeart or Shazam. Older song history still decodes and uses station marks. Build 18 uses image data sent with the current song by the stream, or falls back to the station logo. Rights and release identification, not speculative traffic limits, drove the external-cover decision. |

The original station logo, fallbacks and song-history schema remain. Build
18 accepts older radio backup records; keep a pre-upgrade backup if rolling
back to a client whose validator predates the new provider keys. The
independent switches are XMPlaylist, MusicBrainz, iHeart song details, stream
artwork, and the existing Music Choice/Shazam controls. Metadata fetches and
image decoding must not block playback. No audio/video connection was added.

## Performance and stability

| Area | What was measured or inspected | What remains |
|---|---|---|
| Large radio catalogs and search input | Host benchmark ranks 26,880 synthetic rows with the same matcher and compares preparing text on every query against reusing prepared text. Final host-suite run: 242 ms vs 68 ms median across seven iterations, with a 163 ms one-time preparation and identical results. Ranking runs off-main and cancels cooperatively. | This is not a timing comparison to Build 17's narrower FTS search, or keyboard/frame latency on iPhone. Measure first-query SQL projection, RSS and visible typing separately. |
| Artwork and memory | Audiobook Now Playing and Radio logos reuse bounded Nuke/ImageIO requests rather than decoding full originals. The 1,280 px square RGBA upper bound is about 6.25 MiB per decoded square, versus about 56.25 MiB for a 3,840 px square. This is a pixel calculation, not measured heap or RSS. Radio Browser's diagnostics buffer is capped at 128 URLs. | Inspect image decode and memory graph during a 30–60-minute session. No leak fix claimed. |
| Requests and JSON | Host fixtures cover cached album hits, obsolete metadata rejection, XMPlaylist request deadlines across switches, and outage holds; no provider traffic during fixtures. SQLite carries only search text/IDs into ranking and fetches streams only for bounded results. | No live-provider latency, energy or app-wide request counts measured. |
| Startup, Home, tabs and navigation | Reviewed prior [Build 17 measurements and call-site audit](BUILD17-RESTORATION-AND-RESPONSIVENESS.md) and the startup, search and artwork paths. Existing Home prefetch and server-ranked Meilisearch remain untouched. | Cold/warm startup, time to usable Home, tab switches, scrolling, SwiftUI invalidation and navigation stalls require Instruments on iPhone. |
| Podcast persistence and background work | Build 17 already measured moving checkpoint encoding off the caller (7.84 ms encode median at 5,001 entries; 0.014 ms caller/enqueue in its host fixture). No evidence justifies rewriting full-library restore or background scheduling this milestone. | Measure restore, large-library writes, profile switching and background refresh on iPhone. |
| Sports Hub unexpected pauses | Reviewed the matching/fallback coordinator and the existing Live TV ownership path; the radio handoff closes a video-autoplay gap but does not establish the cause of Sports pauses. No changes to Sports playback or recovery. | Reproduce with timestamped, redacted playback and interruption events, three games for five minutes each. |

## Protected playback and verification

`scripts/run-build18-host-checks.sh` compares against Build 17. Live TV UI,
state machine, archive, seek and session code, Sports, Meilisearch, signing
inputs, and engine pin/patches are unchanged. The only Live TV additions
are a read-only text projection and its service accessor. The only change
in the video controller is an iOS-only ownership call at autoplay before
the existing load logic. Nothing reintroduces Build 15/16 seek changes,
Start Over, direct live rewind, a channel-wide archive timeline, or DVR.
Tests cover radio search ranking/cap, playback ownership, station generation,
strict album matching, cancellation, cache/backoff and preference round trips;
the XMPlaylist suite uses recorded public fixtures.

- Host regressions: the aggregate run passed 44 suites and flagged two
  historical source assertions. Updated only the obsolete assertions and
  reran both suites successfully: Build 130 (79 checks), and Build 16's
  controlled playback comparison. The latter now excludes just the new
  catalog accessor from its byte comparison and still compares the genuine
  Build 14 and candidate traces, which matched.
- Protected Build 14 playback suite: 765 checks. XMPlaylist: 76 checks.
  Sports broadcast ranking: 114 checks. The optional FFmpeg engine proposal
  benchmark did not run because the installed `ffmpeg` could not start;
  no engine result is inferred.
- The repo's existing host runner omits obsolete release-stamp assertions
  and Build 158/159 checks that require external recorded feed captures.
  The immutable Build 17 source snapshot is superseded here by the
  Build 18 protected delta gate and the controlled Build 14 comparison.

### Unsigned Release compile

XcodeGen succeeded. `xcodebuild build` exited 0 for scheme `Silo`,
configuration `Release`, destination `generic/platform=iOS`, `ARCHS=arm64`,
and `CODE_SIGNING_ALLOWED=NO` with `-jobs 2`. Verified the built
`Silo.app`: **Kyro X**, **1.0.166 (18)**, **arm64**, minimum **iOS 18.0**,
bundle ID `com.cubbiestream.kyro.rooms`, and sideload build channel.
Widgets, Downloads Activity and Notification Service all report build 18
under the existing bundle ID prefix. The executable SHA-256 is
`e66d65463dd148a964c8f8ec1b08803a74bfe599e22ee8c390aff0519173882f`.

The app is unsigned and contains no embedded provisioning profile. The
effective app entitlement setting is `Silo.entitlements`; tracked signing
and entitlement inputs are unchanged from Build 17. The
app plist still declares background audio, fetch, processing and remote
notifications. An unsigned compile cannot verify final signed entitlements,
upgraded keychain/app-group access or physical playback. There was no archive,
IPA, publication, simulator run or physical-device interaction.

## Physical acceptance checklist (owner, after private packaging approval)

1. Confirm the installed name is **Kyro X**, version **1.0.166**, Build
   **18**, and the existing account, providers, favorites, settings backup
   and podcast checkpoints still load. Keep Build 17 as a rollback candidate.
2. Record cold/warm time to usable Home, navigation and tab responsiveness,
   search typing, RSS and warnings over a long mixed session. Verify movie
   and TV search still follows server ranking.
3. Test decorated SiriusXM stations, guide-only identities, Christmas
   discovery, Show All, the possible-music section and Radio Browser outage.
   Verify no wrong station, cover or history entry on quick A → B → A
   switches, and that logo fallback appears when art is absent.
4. Keep Radio playing while browsing and with the screen locked. Start a
   movie, episode, Live TV channel, Sports event and podcast separately.
   Verify audio never overlaps. Test Control Center, intentional pause,
   Bluetooth route changes and interruptions.
5. Confirm Build 17 archive behavior on the same provider/programme: rapid
   rewind and fast-forward, immediate button feedback, provider reload and
   recovery, PiP, Stop and Return to Live with no transient seek/buffer pop-up.
   Repeat on the iPad form factor if available.
6. Run the outstanding Sports pause test separately. A host pass is not
   device acceptance.
