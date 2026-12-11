# Kyro X — iOS roadmap draft

Kyro X is an Apple-platform media client. The current iOS focus is reliability
and performance, not expanding the feature set. This draft is for review before
publication and does not certify that a distribution build has passed testing.

## Priorities

1. **Reproducible releases:** Publish complete matching source and applicable
   dependency, notice and rebuild materials for verified distributions.
2. **Launch and navigation:** Measure first usable Home, Live TV and Guide
   screens, timely search, frame pacing and retained memory during long use.
   Preserve visibility preferences, saved state and artwork correctness.
3. **Playback reliability:** Compare first frame and audio, rapid channel
   switches, picture-in-picture and archive seek landing on the same device
   and inputs. Preserve known-good behavior across interruptions and retries.
4. **Sports matching:** Prefer evidence over guesses. Measure precision, recall
   and coverage on labeled, appropriately shareable feeds; report uncertainty
   separately from successful playback.

Suggested issue titles: “Verify release rebuild and relinking”, “Benchmark
first frame and frame pacing”, “Verify repeated archive seek landing”, and
“Measure Sports matching on held-out lineups”. Attach only reviewed, redacted
reproduction details and state whether results came from a host or a device.
