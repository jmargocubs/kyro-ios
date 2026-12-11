# iPhone performance acceptance — owner-run after the release gate

Do not use a simulator for this checklist. No install, launch, recording, or
interaction by an agent without authorization for that testing session. Use
the exact verified candidate and retain the Build 14 playback baseline for
the cases it supports; for current UI and provider behavior record the
comparison build separately. Do not substitute a different build mid-run.

## Setup and recording

- Record build/hash, device and iOS, refresh rate, Low Power Mode, thermal
  state, network and approximate channel/guide sizes. Use the same provider,
  programme, device settings and network for alternating baseline/candidate
  trials. Alias providers and feeds; never share URLs, credentials or raw
  log entries that contain them.
- Split app-cold (owner relaunches with catalog intact), catalog/guide-cold
  (normal refresh, not deleting saved data), and warm return. Mark first app
  open after an update separately to catch the additive index creation. Keep
  legitimate provider failures in the results with a reason, not just the
  successful trials.
- Record event start/end, success/failure, press count, measured time and
  redacted diagnostic outcome for each trial. Use one clock or an annotated
  local recording for frame comparisons. An app `ready`/engine event is not
  necessarily the first presented frame. Time from tap to first usable view
  or correct moving picture. Report transient sampling limitations, median,
  p95, p99 and maximum; with fewer than 100 samples p99 may just be the
  maximum. Prefer 20–30 trials per interactive split and save the full
  denominator. No need to repeat a provider timeout continuously.

| Area | What to measure and verify |
|---|---|
| Launch / tabs | Tap icon → first usable Home (not splash); distinguish cached rows from refresh. Switch Home → Live TV → Categories → Guide → Sports → Home. Time completion, first usable row, artwork continuity, guide return focus/scroll and uncached vs warm behavior. Confirm no hidden categories leak into channel discovery. |
| Frame pacing / resource soak | Owner repeats the same tab/search/scroll loop for 30 minutes. If separately authorized, use Instruments or equivalent frame timing plus memory sampling at start, 5/15/30 minutes and idle after return. Record frame interval distribution, hitches/long frames against device refresh rate, memory/thermal change, and missing/stale artwork on reuse; compare recording overhead separately. |
| Search / stale results | Rare and broad prefixes, rapid typing/deletion, leave mid-search, switch provider/visibility and return. Measure input → correct visible results. Verify old results, artwork or selection never replace the newer view. Include same-network search and a large catalog. |
| Live TV startup and switch | Tap → first sustained correct picture and audio (audio only for audio streams), on first session and warm reuse. Capture redacted tap-to-request and request-to-ready where available. Exercise same-provider and cross-provider switches, rapid A→B→A, and PiP handoff; track failed opens and stale frames separately. |
| Catch Up | Same archive episode on Build 14 and candidate. Mark tap, visible acknowledgement, requested target, and first correct video/audio at the target. Record error vs target; test single and repeated skips, alternating direction, pause/resume, near boundaries and Return to Live. Do not infer landing from fake-engine receipt. No transient buffering overlay. |
| Sports / release regression | Recheck the ATP duplicate-card case, collapsed league counts, labeled alternates and unavailable events. Do not play a hidden feed. If the first three ranked retries fail while a fourth valid feed exists, record the redacted trace and manual fallback outcome, not a speculative cap change. Run three five-minute sessions for unexplained pauses. |

Provisional targets are navigation ≤100 ms, startup ≤2 s, and switch/seek
≤1 s when the provider permits. These are not claims of success. Hold stable
promotion if the candidate loses behavior or masks real provider failures.
