# Build 17: restore Build 14 and acknowledge seek buttons

The owner rejected Builds 15 and 16, reinstalled Build 14, and confirmed its
catch-up seeking is noticeably better. Build 17 uses that application baseline
instead of trying to repair or optimize the newer playback paths.

## Provenance and deliberate differences

The owner-tested IPA's recorded source and development tag both resolve to
`9512456956af84adad9c0fb1571d80d93e59eed9`, tree
`9bf4f744cecd56a28ab38bb88044d87221eb7a60`. The implementation commit is
`a905e6a489a4ee91b009b9fa048c89833f92f09c`. The original IPA was verified
against SHA-256 `00444dddf3af4117d328173b22586e80a34765b15c25a0bba80bd74460681204`
and the archive command records iOS Release, arm64, 1.0.166 (14), and the Rooms
identity overrides. The AetherEngine revision remains
`f470d8dc610537929c83ef31877287e9d2ad9d28`, patched tree
`c5190561f76ee38f8759dbcb34f88ec1793f1575`.

Before editing UI, the entire tracked runtime tree (`iosApp/iosApp`) and
engine inputs matched the tag. After the UI work, the allowlist inside the
runtime tree is exactly:

| File | Difference from Build 14 |
|---|---|
| `LiveTVInlinePlayerChrome.swift` | Adds the shared, iOS-only archive button style, visual acknowledgement and optional local signposts. Other buttons keep Build 14 behavior. |
| `LiveTVFullScreenChrome.swift` | Applies the shared button to the existing archive-only rewind and forward actions. Same size, symbols, position and +/-10 call. |
| `LiveTVWatchView.swift` | Applies it to the existing portrait archive buttons. A read-only position badge no longer participates in hit testing. |

The four iOS product build numbers are 17. Rooms version, bundle IDs, app
group, keychain group, backup type, background task IDs, URL scheme, build
channel and Rooms define are retained as tracked equivalents of Build 14's
command-line overrides. Historical unsigned archive signing overrides are
not a signing configuration change. Packaging/normalization code, dependency
notices, and the host test infrastructure remain outside the runtime
restoration. No Build 15 or 16 Start Over shortcut, direct rewind entry,
channel-wide timeline, or transition changes remain. The original guide
and fullscreen channel steps are unchanged, including Build 14's guide Start
Over where available. No DVR or engine changes.

`run-build17-runtime-parity-host-checks.sh` enforces the allowlist. The
comparative suite additionally checks the service, archive models/listings,
seek coordinator, controller/session, and Aether adapter against Build 14.
No seek, provider, loading, recovery, PiP, buffer, or overlay code changed.

## Input audit and tests

- **Confirmed UI defect:** both archive skip sets were plain buttons without
  an explicit press treatment or activation acknowledgement. They already had 44 pt
  (portrait) and 52 pt (fullscreen) rectangular targets; there is no evidence
  they were undersized. The shared style preserves those rectangles and glyph
  sizes. Native press-down scales to 0.93, and each registered activation
  requests a separate 140 ms fading highlight. Reduce Motion disables the
  scale; the opacity cue remains. The production action dispatches synchronously
  once per activation, with no animation wait, task, gesture replacement or
  extra transport command. The highlight means **received**, not **landed**.
- **Verified in source, not a reproduced missed touch:** there is no seek
  pending disable, delay, or pre-coalescing on the button path. Fullscreen
  hides hit testing with the chrome. Portrait's scrub drag is scoped to its
  26 pt bar; background tap and scrims sit behind the controls. The decorative
  position badge and new highlight do not take hits. Parent SwiftUI/AVKit
  arbitration, near-edge taps, auto-hide races, and rendering of rapid flashes
  require the owner's phone; there is no evidence yet tying them to missed taps.
- **Diagnostics:** `ArchiveSkipInput` signposts show the native pressed-state
  proxy, button activation, visual acknowledgement *request*, and synchronous
  dispatch. The last three share an ID and a fixed orientation/direction
  label. The existing session journal supplies coordinator receipt and serial,
  refusal/re-request/supersession, engine confirmation or settled-clock
  reconciliation and landing delta. Keep these separate from the first
  rendered highlight and actual moving picture, which require screen/device
  evidence. No provider URL, account, telemetry upload, or extra logging
  on the engine path was added.
- **Host command boundary:** 160 direct Build 14-style and 160 acknowledged
  Build 17 calls into the same coordinator; the pending target changed
  synchronously for each. The consolidated run measured 0.167 µs median /
  0.250 µs p90 for the direct path and 2.833 µs median / 5.625 µs p90 for
  the acknowledgement path. A six-press alternating burst got six separate
  acknowledgements and dispatches while the fake engine was held, landed at
  the accumulated target, and made no provider request or reload. The direct
  call is a reference for the old action path, not a recorded phone touch.
  The comparable tagged Build 14 fixture separately verifies actual
  coordinator parity. Neither test asserts rendered frames or phone latency.

The consolidated run passed 46 suites, including 765 playback and input
checks. The optional engine-proposal FFmpeg measurement was skipped because
the local FFmpeg executable would not start.
The unsigned arm64 Release build passed. The app and all three extensions
were verified at 1.0.166 (17), minimum iOS 18.0; the app's Rooms display,
group, keychain, URL, backup, background-task and channel metadata matched
the Build 14 archive. No device or simulator was used and no IPA was built.

## App-wide audit and priority

The audit used tracked source, existing host workload fixtures, and an ImageIO
host probe. No loaded user library, provider endpoints, or physical device
were sampled. No broad optimization was made.

| Area | Classification and evidence | Recommended next step |
|---|---|---|
| Playback input and archive | **Confirmed UI defect** fixed above. **Requires device:** main-actor scheduling, gesture arbitration, provider/decoder delay and visible landing cannot be separated from owner anecdotes by the fake engine. | P0: same-programme A/B on device with the Input signposts and redacted playback journal; change no seek code. |
| Podcast writes and playback | **Measured host:** routine progress already uses a utility queue and recent-position file. With 5,001 checkpoints the fixture measured 7.84 ms median for synchronous encode-only and 0.014 ms for the current caller and enqueue, excluding the worker. **Suspected:** synchronous initial loading, full library `persist()`, listening-ledger encoding, and synchronous restore can still burden the main actor with large state. Not every playback tick writes full JSON. | P1: signpost warm/cold library load, subscription changes, bulk marks/restore, worker queue depth, and file writes independently before changing persistence. |
| Artwork, movie/TV browse and scrolling | **Measured host:** in-memory 1,000 × 1,500 JPEG, 20 measured iterations per path after five warm-ups. Full ImageIO decode: 3.343 ms median and 6,000,000 decoded row bytes; 512 px: 3.282 ms and 704,512 bytes. This measures sample raster size and host decoding, not RSS, scrolling, or network latency. Nuke already requests sized thumbnails, reuses re-signed artwork, throttles prefetch and bounds the iOS decoded cache at 256 MiB / 400 entries. **Suspected:** requested-size churn, lazy shelf construction and warmups can still coincide on fast flings. | P1: measure decode/cache misses, warm and cold movie/TV scroll and detail return, thumbnail sizes, heap and memory warnings. Audit isolated image consumers before changing the shared pipeline. |
| Global search, keyboard and Rooms navigation | **Measured host:** Rooms/search fixture and cancellation checks exercise the local query path; global search cancels stale work and debounces before fan-out. **Requires device:** SwiftUI keyboard focus/animation, tab transitions, retained room memory, combined-result invalidation and actual keystroke-to-frame are not covered. | P1: record first key, result arrival, first visible result, tab switch and return scroll position with warm and cold cache; compare device overlay body counts. |
| Live TV guide | **Measured host:** first page and count in a 26,880-channel fixture took 1.6 ms median; search took 5.2 ms median excluding 180 ms debounce (five runs each). Visible guide uses lazy rows, bounded queries; archive listings coalesce in-flight work by channel and cache results. **Suspected:** guide-row churn and EPG publication under rapid flings; no repeated request shown for this audit. | P1: capture 15 minutes of guide browsing with EPG updates and tune/switch timings; correlate render counts with DB/query and request counts. |
| Sports Hub | **Requires device:** source uses lazy shelves, schedule cache and coalesced league/day loads with polling limited to active scope. Observed generation changes can re-evaluate rows; this audit did not prove over-invalidation or duplicate requests. | P2: compare visible body counts and polling during a busy slate/room switch; run the outstanding unexpected-pause check. |
| Radio browse and long sessions | **Suspected:** Radio histories/collections encode on preference mutations and some cached input is decoded synchronously; browser actor/caches and existing fixtures cover ordering, not rendering or growth. Retained room state, image caches, feed caches, and playback lifetimes can affect resident memory; no leak demonstrated. | P2: measure RSS, memory warnings and open requests over 30 minutes of radio, podcasts, Sports, video and repeated room changes. Run the same sequence after leaving playback. |

One artwork bypass worth checking is `AudioNowPlayingCoordinator.fetchArtwork`:
it cancels superseded requests but uses `URLSession.shared` and constructs a
UIKit image on the main actor instead of requesting a sized Nuke thumbnail.
That is an observed code path, not proof of a decode hitch.

Visual changes are iOS-only and preserve the existing stream/API contract; no
Android, Roku, Web, tvOS or server changes are needed for this correction.

## Owner acceptance and packaging gate

1. Compare Build 14 and Build 17 on the same iPhone, channel and completed
   programme. Check single skips, five rapid presses in both directions,
   alternating and paused seeks, then seeks outside buffered data. The visual
   cue should appear on each registered tap without waiting for the picture.
2. Cover portrait and landscape, tap centre and near the target edges, wait
   through auto-hide, and test Reduce Motion. Check Play/Pause and the scrub
   bar separately, and sample native pressed → highlight → picture with the
   same recording conditions in both builds. Do not report timings as measured
   unless the required video or Instruments trace is available.
3. Verify Stop, Return to Live, channel startup and switching, background/PiP
   minimize and restore, and no new buffering or seeking messages. Confirm
   existing settings and backup continuity. The Sports Hub unexpected-pause
   test remains outstanding.

Review the report before packaging. Do not accept Build 17 on host evidence
alone; the owner must confirm no catch-up regression versus Build 14.
