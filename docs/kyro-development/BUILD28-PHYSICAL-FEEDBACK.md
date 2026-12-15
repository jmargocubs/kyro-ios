# Build 28 owner recording and Build 29 acceptance

The owner identified the 3:40 recording as Build 28. The recording does not
show the installed build number in Settings. Build 28 is the verified public
Nullsign baseline, and the owner reported excellent switching with no perceived
speed regression, not instrumented timings. No device or Simulator was operated
by the development agent. Do not distribute the original recording or frames.

| Time | Evidence and response |
| --- | --- |
| 0:00–0:17 | Live TV landing and Catch Up entry are intact. The Guide's pinned channel column uses ~160 of 384 px (42%). Build 29 targets ~119 at the same width (31%); preserves full wrapped names, accessible status, and Catch Up badges. |
| 0:38–0:57 | FOX ONE first connects, then PiP works once the source is ready. That working handoff remains in use. |
| 1:03–1:24 | Christmas search leads to the intended channel. While it connects, the chevron changes the watch screen to its embedded Guide with FOX ONE rows. The previous minimize fallback directly selected Guide; the embedded Guide accepted a stored handoff from any origin. Now minimize keeps the current view and waits up to ten seconds for the same tune's AVKit PiP source. Only a watch cover launched by Guide may inherit Guide filters. |
| 1:55–2:15 | Date menu starts around 6 p.m. at ~7 p.m.; the Guide grid's lookback is one hour, rounded out to the previous half-hour. It is not the provider's archive retention. The earlier-program detail sheet says Watch Channel Live; that action is not replay. |
| 2:17–2:32 | Cinemax Classics shows multiple earlier replay rows, opens a finished programme with the portrait scrub bar, and returns live. This demonstrates available replay well beyond an hour on this channel. It does not prove frame-accurate landing. |
| 3:11–3:40 | Cinemax East has morning listings with replay buttons. Portrait live lacks the over-video schedule bar shown in landscape at ~3:30. Build 29 adds the same read-only schedule meaning in portrait when the programme is known. |

## What's verified about archive depth

- Catch Up remains separate from the grid. Channel eligibility comes from
  Xtream's per-channel `tv_archive` flag and positive `tv_archive_duration`
  in days. Unknown duration, unsupported playlist types, an unknown panel
  timezone, and an explicit false programme flag do not imply playable replay.
- The player merges a six-hour EPG lookback with one cached per-channel
  `get_simple_data_table` response using UTC programme timestamps. The panel
  clock, not the device clock's timezone, formats provider request times.
  The listings request has no pagination parameters, is bounded to 2 MiB,
  parses up to 400 nearest entries, and the UI keeps up to 160 entries. The
  channel catalog itself pages by eligible channel, not by time. None of
  these limits is a global one-hour archive limit. Don't guess endpoint
  paging parameters or switch timeshift URL formats to chase missing listings.
- Catch Up now shows the earliest listed replay option or distinguishes
  listings with no replay option. A replay option is not proof that the
  provider still serves the media. For an affected channel, review its
  privacy-safe `archive_listings` counts/retention, `archive_zone_mismatch`
  if present, and replay first-frame/failure results; no credentials or URLs.
- Live rewind is a user-initiated provider archive request on a known eligible
  programme around one minute back (provider minutes, not exact seconds).
  It requires a positive per-programme archive flag and uses the same session
  and Return to Live route as ordinary replay. No new live buffer, engine
  change, guessed seekability, or additional automatic network fetch/tune.

## Owner checks on the next IPA

1. Confirm the build number. Open Live and verify the existing landing,
   section order, Catch Up and collapsible categories. Compare channel and
   sports switching to Build 28.
2. In the Guide on iPhone, verify longer names wrap completely (also at larger
   text sizes) and that the badge, program titles, and date jumps stay readable.
3. On Cinemax in portrait, tap the video to show a read-only progress bar.
   On an unlisted station, verify there's no invented bar. Rotate: landscape
   should look and behave as before.
4. Where Rewind live via Catch Up appears, use it, try the existing archive
   skips/scrub, then Return to Live. Test a channel without replay: no rewind
   or live scrub. On a station that previously stopped at ~one hour, compare
   the Guide grid to the separate Catch Up list; note the earliest listed
   replay and whether it starts.
5. Play FOX ONE, then search Christmas and choose Best Christmas Movies.
   Tap minimize during connection and once playing; verify it never opens the
   old FOX ONE list. If the stream becomes PiP-ready within ten seconds,
   PiP should open over the original browser. Switch or close first to confirm
   pending PiP does not follow the next tune.
