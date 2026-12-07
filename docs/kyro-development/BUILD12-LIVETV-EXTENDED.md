# Build 12 extended Live TV validation

## Build 11 provenance

The [published Build 11 release](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build11)
points to catalog-repository commit `3c85d3c7ade1137b95a126985d4a8a4508720aff`. Its
[binary provenance manifest](https://github.com/jmargocubs/feather-apps/blob/3c85d3c7ade1137b95a126985d4a8a4508720aff/releases/kyro-x-ios-v1.0.166-build11.json)
records Kyro source `b3b7c8cc3faae506b67a46ee79d4a9cc7bd0bd53` and tree
`b0da11d5ce4d831a934c3431e8a831759746ad28`. The local Git tree matches, and
`git merge-base --is-ancestor b3b7c8cc HEAD` passed on staging. The downloaded IPA
passed ZIP verification and matched the manifest and GitHub asset: 49,998,853 bytes,
SHA-256 `5c02e8bf69cf8bfd36362a86e8fbdda5f11e29bd6091c8f74f83f1b34dc09c05`.
The executable is arm64. Its plist is `com.cubbiestream.kyro.rooms`, 1.0.166 (11),
minimum iOS 18.0. Its binary contains the Build 11 event matching text and not
Build 12's archive-landing marker. This corroborates the manifest; it is not a
bit-reproducible rebuild. The release asset exists, but the Rooms catalog still
advertises Build 10 first. No catalog changes or validator bypass were made.

## Archive seek corrections

- The production adapter now uses the engine's seek ticket, not the absence of a
  synchronous rejection, to confirm landing. A native timeout may still recover
  on the same connection; it is logged as unconfirmed rather than successful or
  automatically retried through the provider.
- Same-minute waits keep their pending target and never reopen the same URL.
  Minute-aligned reloads keep the requested position while waiting for an exact
  seek. Both use the regular seek serial: a newer intent or a different load
  invalidates them. The same request's one-shot URL-format fallback preserves
  the target, but an old engine completion cannot update the replacement.
  The 8 s landing retry budget limits scheduling; an in-flight positioning
  call still uses the engine's own timeout/recovery budget.
- The Xtream request minute now accounts for programme starts with nonzero
  seconds. Landing correction uses the actual minute-aligned start on the
  engine axis. The target is passed as exact even on software routes that
  would normally snap to a nearby keyframe.
- The in-place request, fallback and exit fences are independent of Sports
  matching. This changes the Kyro iOS archive path and diagnostics, not the
  server protocol or Android, Roku or Web behavior.

## What timestamps actually mean

The pinned engine's `hasFirstFrameReadyForDisplay` is load-scoped. On the
native path it comes from `AVPlayerLayer.isReadyForDisplay`; the software
path mirrors renderer readiness. AirPlay may substitute item readiness
when there is no local picture. Journal `display_ready_ms` is **not**
decode completion, compositor presentation or visible motion. The
benchmark also accepts the initial Build 12 spelling `first_frame_ms`
with that same definition.

`motion_ms` is the accepted engine playing phase, not an observed image
change. The Connecting overlay is removed from SwiftUI's view tree when
the state leaves connecting, but the rendered removal can lag that state
change. Neither the journal nor headless host proves that the overlay had
already disappeared or that the new frame was visible. Keep the current
overlay gate until device video confirms that earlier removal would not
expose black, stale video, or an indiscriminately early buffering state.

The Build 11 journal has 3 fresh starts (median/p90/max 1158/1951/1951 ms),
1 switch (3163 ms), 2 catch-up starts (959/981/981 ms), and 2 inferred
returns to live (1720/2402/2402 ms). The current script uses the conventional
sample median, not the earlier lower middle sample. Match only like-named
tune and archive metrics across builds under the same conditions; keep the
heuristic return metric separate from Build 12's load-to-playing metric.
No Build 12 physical comparison exists yet.

## Fast-join experiment design

The macOS host linked the same AetherEngine pin (`f470d8dc610537929c83ef31877287e9d2ad9d28`)
and existing Kyro patch set, unmodified. A loopback-only origin served synthetic
3.6 Mbps CBR H.264/AAC MPEG-TS with fixed 1, 2 and 4 s GOPs and reproducible
mid-GOP offsets. Each option was measured with the same two origin seeds: one
fresh engine and one stop/reload on that engine. This measures host readiness
and phase, not iPhone launch, provider behavior, or switch teardown overlap.

- Healthy: 3 s initial media burst, then real time.
- Strict: real time from the first byte.
- Delayed: 3 s burst, 1 s delay before response, and 0–360 ms seeded jitter
  added to the origin's 50 ms pacing ticks.
- Impaired: 1.12× throughput ceiling, 0–440 ms added jitter, and a 4 s
  no-data gap after 8 s.

`.fastZap` waits for two finalized segments by default. Automatic grace
uses a measured segment duration clamped to 0.5–2 s, and can end early
when another keyframe cannot arrive in time. Zero drops that extra wait,
not the two-segment minimum. A positive one-segment threshold is a separate
and riskier knob. These are loopback join controls, not knobs for native
remote HLS, audio-only, or sequential provider archives; standard live joins
instead favor a full holdback. A playable origin can therefore still be far
from sub-second under zero grace.

### Results

Display readiness, cold / reused engine, in ms. Each cell has one of each
(`n=2`); p90 and max for a cell both equal the larger observation. These
are paired scenarios, not production percentiles.

| Fixture | Automatic | Zero | 0.75 s |
|---|---:|---:|---:|
| Healthy 1 s GOP | 1409 / 1085 | 187 / 57 | 968 / 835 |
| Healthy 2 s GOP | 5038 / 4915 | 3024 / 2915 | 3376 / 3197 |
| Healthy 4 s GOP | 9155 / 7272 | 8867 / 6936 | 9130 / 7266 |
| Strict 2 s GOP | 8063 / 7853 | 6044 / 5861 | 6366 / 6180 |
| Delayed, jittered 2 s GOP | 6207 / 5997 | 4230 / 3994 | 4571 / 4282 |
| Capped, jittered 2 s GOP with gap | 7649 / 7362 | 5663 / 5232 | 5721 / 5534 |

All 36 joined with no phase/load errors in 12–17 s observation windows.
On healthy 2 s GOP with automatic grace, source-open was 17–59 ms and
probing took another 3–5 ms; routed → session constructed took 4.83–4.86 s.
With strict delivery the probe alone took 1.73 s, then route →
constructed took 6.05–6.09 s. The configured 1 s origin delay also
appeared at source-open. These are fixture measurements, not evidence
that a real provider spends a particular amount of time in DNS or redirects.

Automatic had no observed post-join interruptions. Both reduced-grace
options interrupted in **both** impaired trials: zero 1.20/2.18 s and
0.75 s 1.27/1.93 s. The fixture originated the outage, but it did not
cause a reported source failure in those sessions; the viewer-facing
cost was a resumption wait. End-of-trial process physical footprint was
about 31–41 MiB, not peak memory. The experiment does not resolve battery,
device CPU, long-duration reliability or production-provider bandwidth.

Zero often saves about 2 s on the 2 s GOP; the 4 s GOP remains slow
because grace is not the dominant wait. Only the favorable 1 s GOP
case reliably beat 1 s in this tiny sample. Keep automatic in production.
If an iPhone A/B is approved, propose a default-off debug setting for
the raw TS loopback path only: Automatic / 0.75 s / Zero, with the
normal two-segment floor on all three. Include an adverse-network
block and reject any setting that materially increases interruptions,
regardless of its startup median.

In a separate 4 s GOP follow-up, allowing one finalized segment of at
least 3 s at zero grace reduced readiness to 4.93/2.90 s versus
8.87/6.94 s with the two-segment floor. Each one-segment trial registered
one short interruption (32/28 ms), versus none in the earlier paired
two-segment observations. It is promising for long GOPs, but do not
include it in the first on-device A/B. The two-trial follow-up process
used 0.39 s user + 0.37 s system CPU over 25.10 s, with roughly 56 MiB
peak RSS. This is a host smoke measurement, not a CPU comparison of
the three grace policies.

## What a safe timeshift prototype would require

The engine has the local primitives: session-relative `seekableLiveRange`,
`behindLiveSeconds`, `seek(to:)` and `seekToLiveEdge()`. The native loopback
route retains finalized fMP4 on disk; the software route can spool packets
to disk with bounded memory for indices and active decode. Native bypass HLS
uses the origin's DVR window, if present, not a local retention lease.

In two loopback host trials with a requested 5-minute window, after 24 s of
wall time the advertised seek range was 15 s. An 8 s rewind reached the
engine's landed event in 56 and 138 ms. Edge return took 76 and 80 ms to
complete the seek and satisfy the edge flag. The cache reported 9.49 MiB
after the operation. The request-counted rerun served exactly one origin
GET across tune, rewind and edge return; it registered one brief (~21 ms)
interruption, while the other run had none. These are engine events, not
iPhone tap-to-moving-picture measurements, and do not test full-window
retention or disk pressure.

Duration is a request, not guaranteed history. For 5, 15, 30 and 60 minutes,
the wire-rate estimate at 3.6 Mbps is 135, 405, 810 and 1,620 MB; at 12 Mbps
it is 450, 1,350, 2,700 and 5,400 MB. These are planning estimates, not
measured spool sizes. The default native session budget is at most 2 GiB
and a fraction of available space; the playable window can shrink much sooner.

A native-only Labs prototype should set `dvrWindowSeconds` to nil at
load and obtain a fresh post-ready `setNativeLiveDVRLimits` capacity lease.
That prevents starting optional writes before the app verifies free disk
space. Renew leases after sampling the temporary volume off-main; stop
renewing on tune, end, storage pressure, and unsupported background states.
Expiry withdraws optional history, but the configured ceiling is not a
hard cap on the retained playback cushion, muxer staging, init/subtitle
data, or AVPlayer buffers. Validate cleanup after switching or killing the
app, and ensure the playback cushion remains safe on expiry. Software
requires separate load-time `softwareDVRRetention` and route-specific
lease validation.

Use the **current resident range** to decide local vs provider seek. Local
seeking should stay on the existing source; provider catch-up still replaces
it and needs a separate, discontinuity-aware mapping from engine session
time to programme wall time. Returning from retained history must seek to
the engine's safe edge; returning from a provider archive still opens one
new live stream. Validate long-session eviction, low-disk behavior and
expiry during pause, background and PiP, and A/V continuity around
discontinuities before exposing any Labs toggle. The app has no proved
iPhone lease/lifecycle integration yet. No DVR setting was shipped.

## Ordinary Live TV and additional delay

Ordinary Live TV already has a separate, bounded, on-device reliability
store. It mirrors Sports' recent-failure and stall thresholds and reuses
the source-unavailable classification without mixing ranking history.
It orders only quality versions of the selected station; it does not
probe or automatically tune other stations. Archive, Sports and Radio
are excluded. Leave that isolation intact. The synchronous history
encoding at the playing transition is a profiling candidate, not a
proven pre-frame bottleneck.

Kyro calls stop before starting the new load; the pinned engine interrupts the
old reader and completes drain, socket close, and cache removal off the main
actor. This avoids waiting for teardown but does not by itself prove zero
transient TCP overlap. No speculative provider connection or earlier overlay
dismissal was added.

## Physical acceptance procedure

Use the same iPhone, display mode, provider, channel/codec set and network for
both builds, with device testing separately authorized. Interleave matched
blocks where feasible. Keep route and engine-cold/warm cohorts separate.
Aim for at least 20 attempted operations (not 20 successes) in each important
cohort:

1. Fresh app launch to first tune; warm fresh tune; warm switches on a fixed
   round-robin playlist. Include rapid switches where only the last target
   may play; record those cancellations separately.
2. Start Over, a completed programme from today, one from yesterday, and
   Return to Live. Keep entry point, time since programme start and provider
   fixed across the paired blocks as much as possible.
3. In-place seek and provider re-request as separate cohorts. Alternate
   direction, tap quickly, scrub during a pending seek, verify a non-minute
   target and same-minute request counts. Include deliberate refusal,
   timeout, channel switch, archive end, and Return to Live during a seek.
4. Record standardized observation windows after each start for stalls and
   underruns. Record overlay disappearance and first visibly changing picture
   separately from software timestamps, using an external high-frame-rate
   recording for the timing subset. Mark black/stale frames and A/V overlap.
5. Check PiP/background → foreground, audio continuity, route changes,
   storage pressure, all Live TV entry points and Sports matching with
   live events. Check VOD, Radio and global search after leaving Live TV.
6. Export existing journals read-only after authorization and run
   `python3 -I scripts/livetv-journal-benchmark.py baseline=baseline.log#11 candidate=candidate.log#12`.
   Keep failed, cancelled and timed-out operations in the attempt
   denominator. Report n, median, nearest-rank p90, max, failure count,
   and rebuffer duration. Profile CPU/memory/energy in a separate block
   so instrumentation overhead does not affect the latency run.

## Regression and packaging gate

The expanded host suite passed the 69 Build 12 checks (including seek
timeout, same-minute holds, URL-format fallback, and exit fencing).
The wider host run passed the legacy failure, startup, Build 146–166,
Sports ranking, channel relevance and ranking-store checks. Successful
fake-engine fencing is not a live-provider or PiP playback acceptance.

The fresh generic-device `Silo` Release build completed with
`CODE_SIGNING_ALLOWED=NO` and `-jobs 2`. The compiled app is arm64,
`com.cubbiestream.kyro.rooms`, 1.0.166 (12), minimum iOS 18.0;
`codesign -dv` confirmed it is unsigned. This is compile evidence, not an
archive or an install.

No package, publish, source push or physical device access was made for this
extended milestone. Preserve the current staging branch and build references;
authorize one testing IPA separately if the code and device test plan are accepted.
