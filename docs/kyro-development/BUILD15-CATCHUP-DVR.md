# Build 15: provider archive and DVR evidence

## Provider archive

The client implements Xtream path and PHP timeshift requests. Their start is
floored to a minute, then formatted in panel time (not the device time zone).
The duration is an integer count of minutes, rounded up. Xtream EPG Unix
timestamps identify programme boundaries; provider local strings can
cross-check the panel offset. EPG times describe schedules, not measured
broadcast boundaries. M3U archive attributes are recognized but not playable.

Channel retention is advertised in days, not verified coverage. The existing
programme policy excludes the oldest 15 minutes and the first minute of a
programme. The panel may send `has_archive`; explicit false means unavailable.
Neither an affirmative flag nor advertised retention confirms that every
requested minute will play. The timeshift URLs have no programme ID, so a
request can span programme boundaries, but panels can reject or truncate it.
The existing URL-format fallback is bounded. Actual archive ingestion delay,
live delivery delay, duration caps, gaps, and behavior near the live edge
remain unmeasured for private providers. An HTTP response alone would not
confirm that the media timeline matches the requested timestamp.

During private testing, the owner can tune a catch-up channel
near a known programme boundary, compare a visible clock or known cue against
wall time, and note when Start Over becomes available and plays. Try rewind
across that boundary, seek toward live, then Return to Live. Keep only clock
deltas, outcomes and the redacted playback report; omit provider, URL and
account information. Repeat on one different panel and a no-archive channel.

## Local DVR: safety gate did not pass

The pinned engine (`f470d8dc610537929c83ef31877287e9d2ad9d28`) exposes native
loopback and opt-in software retention, separate from remote HLS's server-side
range. `setNativeLiveDVRLimits` and `setSoftwareLiveDVRLimits` take a
capacity sample with a monotonic expiry. Missing or low capacity withdraws
optional history; seekable ranges depend on resident media. Native loopback
retains segments; software uses a packet spool. Engine load/stop owns the
session lifecycle and source park/resume can keep retained media.
The public time axis exposes `seekableLiveRange` and `isAtLiveEdge`.
`SegmentCache` sweeps old session directories with bounded enumeration
and skips directories whose liveness marker is held. `PacketRingBuffer`
invalidates its index on teardown, then removes its scratch directory
asynchronously. These are source findings, not measured cleanup guarantees.

**Blocker:** `LiveDVRLimits.maximumBytes` caps the optional retention allowance,
not all writes. `nativeLiveDVRMandatoryBytes` explicitly excludes muxer staging,
init/subtitle data, AVPlayer buffers and recording output. Neither interface
provides a synchronous hard quota covering all routes and transient output.
There is no Build 15 DVR setting or prototype, and the pin and patches are
unchanged. Existing playback caches are not a user recording library.

For planning only, 8 Mbit/s is about 300 MB per five minutes or 3.6 GB per
hour before overhead. Follow-up: establish a bounded per-session write budget,
verify cache placement/backup exclusion and stale-session cleanup, then
measure sustained writes, low-space eviction, network loss, PiP/background
behavior and A/V sync on device. No storage or endurance measurements were
made in this assignment.

## Candidate behavior and acceptance checklist

Direct rewind uses a channel timeline independent of EPG. Its provider request
starts at or before the conservative two-minute safety point, floored to a
minute. That policy is not a provider measurement and a landing can be
earlier than ten seconds. The rolling live edge is distinct from the archive
snapshot end; the first transition offers up to an hour of history subject
to advertised retention. Subsequent skips use Build 14's seek coordinator,
including latest-target accumulation and in-place seeks. At the safe edge
the viewer can return to the live stream. Live delay and actual media time
are not inferred from URL acceptance.

For owner-operated private acceptance:

- [ ] Upgrade privately over Rooms Build 14; confirm settings, login,
  widgets, notifications, URL routing and backup export/import still work.
- [ ] Start Over from current programme in portrait and landscape; verify
  beginning against a known cue and confirm that missing, unavailable or
  upcoming entries do not offer a shortcut.
- [ ] Rewind directly, repeatedly press back across a programme boundary,
  then fast-forward and Return to Live. Check the position against a known
  clock; record first-frame and seek timings on two providers.
- [ ] Repeat while intentionally paused; verify resumes happen only after
  Play. Try an archive rejection and verify recovery or Watch Live.
- [ ] Switch channels or press Stop during opening and during an archive
  seek. Confirm no stale load or audio comes back.
- [ ] Minimize to PiP and restore in live and archive. Verify orientation,
  transport, real Stop, and no transient seek/buffer/reconnect overlays.
- [ ] Repeat Sports Hub's unexpected-pause check and the nine previously
  passed Build 14 checks. No automatic Sports failover is included.

Scope: the change is in the Rooms iOS player and uses the existing Xtream
contract. No Silo server change is required. Android, Roku, Web and tvOS
are outside this private iOS milestone; parity has not been evaluated on
those clients.
