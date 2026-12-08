# 04 · Playback engine research

**Outcome.** Keep AetherEngine. Nothing found justifies adding a second engine now. The feature
that made another IPTV app feel fast (live rewind and quick seeks) is available in two cheaper
ways: the existing provider catch-up path (Build 14) and AetherEngine's own DVR window, which Kyro
does not switch on. KSPlayer's free edition no longer supports a physical iPhone, its last
iPhone-capable open release is about 21 months old, and both of its licences carry costs that
do not fit a non-revenue personal app. Run the benchmark in section 5 before any engine decision.

Sources: each project's public repository read 2026-12-08 with `gh api` (read only), plus the
Build 14 report's research of 2026-12-07. Items marked *(known)* are general knowledge not
re-verified this session. No dependency was changed, nothing was purchased, no one was contacted.

## 1. Comparison

| | AetherEngine (pinned) | AetherEngine (upstream latest) | Silo fork latest | KSPlayer | AVPlayer | VLCKit 4 | libmpv |
|---|---|---|---|---|---|---|---|
| Version | 7.56.0 + main to `a6fbf0a1`, Silo `f470d8dc` + 2 Kyro patches | 7.79.1 (2026-12-07) | `db3125af` (2026-12-06), 14 commits past the pin | 5.6.2 (binary core); 2.3.4 last full GPL source (2025-02-20) | System | 4.x *(known)* | 0.39-era *(known)* |
| Raw MPEG-TS live | Yes (FFmpeg remux to loopback HLS) | Yes, plus "paced live sources", "live reopen URL", fMP4 live HLS (release titles) | Same as pin plus startup work | Yes (FFmpeg) | No (HLS only) | Yes *(known)* | Yes *(known)* |
| Archive (forward-only) seeking | Inside held span, else re-request | Same contract | Same | Memory cache for short-range seek (free) | n/a | Demux cache *(known)* | Back-buffer cache *(known)* |
| Live rewind | **Yes: `dvrWindowSeconds`, disk-backed, unused by Kyro** | Yes | Yes | Paid feature | HLS DVR playlists only | Timeshift module *(known)* | Cache window *(known)* |
| Disk caching | DVR window, packet cache | Same | Same | Paid ("Precache data to Hard Drive") | System | *(known)* yes | *(known)* yes |
| Fast channel switching | `.fastZap` join; measured fresh start median 1.16 s (n=3, Build 11) | Same | Same | "Zero-delay" switching is paid | No | No | No |
| Hardware decoding | VideoToolbox via native route; dav1d software AV1 | Same | Same | VideoToolbox | Yes | Yes *(known)* | Yes *(known)* |
| PiP | Native and sample-buffer | Same | Same | Yes | Yes | VLCKit 4 *(known)* | None built in |
| HDR / Dolby Vision / Atmos | Yes | More (DV Profile 20, HDR10 tone mapping) | Same as pin | Through AVPlayer route only | Yes | No *(known)* | No *(known)* |
| Licence | LGPL-3.0 + App Store/DRM exception | Same (`gh` reports NOASSERTION; licence file unchanged in pin) | Same | GPL-3.0, or paid LGPL | System | LGPL-2.1 *(known)* | LGPL-2.1+ or GPL by build *(known)* |
| Binary cost | 11 MB FFmpeg frameworks today | Upstream moved to FFmpeg 9.1 | Same | Second FFmpeg (FFmpegKit), unmeasured | 0 | Large *(known)* | Large *(known)* |

## 2. KSPlayer (priority candidate)

Re-verified 2026-12-08 from the repository:

- Licence GPL-3.0; last push 2026-11-25; tags 5.6.2, 2.3.4, 2.3.3.
- README table: the GPL edition ships the core as a "Dynamic Binary, only macOS、iSimulator、tvOS";
  source for all Apple platforms is the paid LGPL edition. **The current free version does not
  support a physical iPhone.**
- One-time paid features listed: precache to disk, "Live streaming supports rewind viewing" and
  others. The free edition offers "memory cache for fast seek in short time range".
- Paid terms (issue #731, per the Build 14 report): LGPL source licence 9 to 15% of average monthly
  App Store revenue, minimum $15/month plus $90 per developer; binary licence 3 to 15%, minimum
  $5/month plus $50; LGPL users must credit KSPlayer in the app. Kyro has no revenue, so the
  minimums would apply. Not negotiated.

**Version 2.3.4.** Full GPL-3.0 source including `KSMEPlayer`, `VideoToolboxDecode` and a circular
buffer, with FFmpegKit `from: 6.1.3`. It can build for iPhone, but it misses about 21 months of
fixes, FFmpegKit itself was retired upstream *(known)*, and its FFmpeg would be a second copy in
the process. AetherEngine's frameworks are renamed (`AetherLib*`) precisely so another FFmpeg can
coexist; a statically linked second FFmpeg would still risk symbol clashes. Not suitable as a
maintained dependency.

**What explains the other app's responsiveness.** Most likely the paid live rewind and disk
precache, which serve short rewinds from local data. AetherEngine's DVR window does the same thing
and is already in the pin.

**Licensing implications.** GPL-3.0 is compatible with Kyro's AGPL-3.0, but both require
Corresponding Source to every binary recipient. Kyro already has that obligation and does not
meet it today (see 09, finding L-01). Adding GPL code does not change the duty; it removes any
argument that only LGPL relinking applies to the engine layer.

## 3. Lume (architecture reference)

From the Build 14 report (not re-verified): AGPL-3.0; four engines (KSPlayer, VLCKit 4, AVPlayer,
its own FFmpeg engine) in a user-ordered list with automatic fallback when one cannot play a
stream; DVR through a self-hosted recorder. Useful ideas: per-stream fallback order, one control
surface for all engines. Not copied; any code reuse would bring AGPL obligations that Kyro shares
anyway, but this audit recommends ideas only.

## 4. Proposed engine-selection architecture (future, not authorised)

Only worth building if the benchmark shows a second engine wins on real streams.

1. **One seam per media kind.** Live TV already has `LiveTVEngineDriving`. Add the same for
   VOD only if needed. Policy objects (controller, seek coordinator, chrome layout) stay
   engine-free, as today.
2. **Capability-based selection.** Choose by container, codec, live vs archive vs VOD, DVR need,
   and the channel's recorded health, not by a user-ordered list. A user override per channel or
   per kind can sit on top in Settings.
3. **Bounded fallback.** On a start failure classified as "engine cannot play" (not provider
   refusal or network), try the next engine once; record the outcome in channel health; never
   loop.
4. **Shared controls and diagnostics.** The chrome reads `LiveTVPlaybackPosition` and the event
   log regardless of engine.
5. **PiP abstraction first.** `PictureInPictureCoordinator` must accept an engine-provided PiP
   source (P-10) before any second engine.
6. **Independent upgrades.** Each engine pinned by SHA with its own patch set and host checks.

## 5. Controlled benchmark plan

Run once, with an internal build that holds each candidate behind the same adapter. Today the
only candidates worth measuring are: AetherEngine pinned, AetherEngine pinned with
`dvrWindowSeconds`, and AetherEngine upstream 7.79.x (evaluation checkout, no merge).

- **Device and conditions:** the owner's iPhone 16 Plus, charged, cool start, Wi-Fi; repeat with
  Network Link Conditioner profiles (none, 3G-like, 1% loss, 10 s outage).
- **Streams:** five real provider channels (SD, HD, FHD, a sports channel, a channel without
  catch-up) and two archives.
- **Metrics (20 runs each, median and p90):** time to first frame; channel switch; single seek
  latency; five-press burst; landing accuracy; rewind 30 s from live; Return to Live; unexpected
  pauses per hour; rebuffer count and time; recovery after 10 s outage; one-hour stability; CPU,
  memory, thermal state, disk written per hour (DVR); PiP start, restore and continuity.
- **Collection:** existing `startup_timing`, `load_timing`, `livetv_pb` journal lines and
  `scripts/livetv-journal-benchmark.py`; MetricKit for CPU and memory.
- **Report:** documented capability and measured result in separate columns.

## 6. Recommendation

| Option | Recommendation |
|---|---|
| Stay on the pinned AetherEngine | Yes, for now |
| Enable AetherEngine's DVR window | Prototype after time-shift M2, behind an off-by-default setting |
| Upgrade to upstream 7.79.x | Evaluate in M4: rebase the two Kyro patches, run engine tests and the benchmark; adopt only with a clear win (live reopen, paced sources) |
| Move to the Silo fork's newer `main` | Fold into the same evaluation |
| KSPlayer | Do not adopt. Revisit only if the benchmark shows AetherEngine cannot meet the targets and the owner accepts the licence route |
| VLCKit / libmpv | No need identified |
| AVPlayer-only | Not viable for raw MPEG-TS IPTV |
