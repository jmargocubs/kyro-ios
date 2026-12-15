# iOS Live TV & Guide Refinement

**Scope approved; the owner confirmed Build 27 catch-up on-device.**
**The published Build 27 Live TV landing is locked.** Keep what opens on tapping
Live: the default destination, navigation, section order, collapsible-category
behavior, and visual arrangement. The Guide, channel lists, and Catch Up may be
refined downstream. No legacy Home-style landing, hero, On Now duplication, or
optional compact layout for the landing page.

Build 27 is the verified published baseline (47 host suites, unsigned arm64 IPA);
Build 14 remains the physical playback
comparison. See [Build 27 evidence](BUILD27-VALIDATION.md) and the
[owner checklist](IOS-PREMIUM-ROADMAP.md#owner-physical-acceptance-next-verified-radio-candidate).
Do not wait for publication to collect owner feedback from a privately signed
candidate; neither packaging nor publication establishes acceptance.

## What exists and what would change

| Area | Build 27 audit | Proposed incremental refinement after the gate |
| --- | --- | --- |
| Guide navigation and descriptions | `LiveTVGuideView.swift` already has Now, Favorites, category and search controls. Guide progress already exists in more than one presentation. The program sheet renders title, time, subtitle, episode/category and provider summary when present. `LiveTVGuideLayout.swift` renders a windowed slice, not every time cell. | Make day, selected channel and Favorites easier to reach without losing filters, selected date, scroll position or channel identity. Keep the Now shortcut; never treat missing guide dates as empty confirmed schedules. Reuse the existing progress/state and show provider descriptions more clearly in details; no new per-row timer. |
| Program art | `EPGProgram` and the SQLite program projection carry description fields but no program artwork. The detail sheet currently shows a channel logo, not program art. | Treat provider art as a separate data slice, not a UI-only switch. Start with explicit, validated per-program art present in a provider fixture. Prove parser, cache/index round trip and backward compatibility. Match the provider/channel/airing; use existing channel logo or neutral fallback for missing, ambiguous or failed art. Use bounded cached loads in details first, not eager requests for every cell; no third-party lookup or credential-bearing image URL. |
| Channel cards | The existing favorites list already displays current/next data and can remove a favorite via star or swipe. Build 27 landing category behavior stays fixed. | Bring the same bounded now/next data and quick star/category-hide affordances to existing downstream channel rows. Say **Hide Category** if the scope is a category; do not silently add per-channel hiding. Make visible alternate memberships survive a hide and keep saved IDs/preferences intact. Any optional row density applies only inside downstream lists, never to the landing. No new shelf or home feed. |
| Catch-up | `LiveTVCatchUpBrowser` pages channels and checks actual program playability. `LiveTVProgrammeTimeline` already groups earlier/current/upcoming programs; Watch already has progress, skip and Return to Live. | Improve discoverability and labels for earlier programs and the existing seek/Return to Live controls. Reuse the existing archive request/seek coordinator. Show a channel capability indicator only for known support; offer playback only for a confirmed, in-window, playable program. Distinguish expired, unsupported and unknown without implying DVR or adding a new Start Over path. |

**Non-goals:** Home already owns personalized On Now; no duplicate section
and no Home/On Now edits. Station-level “on now” guide metadata stays.
Do not replace navigation, Sport matching, playback, the engine, or
hidden-category architecture. No transient buffering overlays.

The landing regression guard pins the Build 27 root, its two existing form
factor presentations, Live tab/shell routes, and category state/order. It
deliberately leaves downstream Guide and channel-browser bodies outside that
contract. Pending Guide changes did not alter those protected scopes.

## First Guide slice: channel names and Catch Up badges

The owner’s Build 27 recording shows the pinned channel column clipping
different Cinemax and HBO rows to nearly identical names (for example at
0:00–0:02). The compact grid gives the channel cell 100 points including
its logo, spacing and padding, and caps the name at two lines. The row's
only status indicators are currently playing and favorite.

- Keep the **Live TV → Catch Up** tab unchanged. Add a small clock-arrow
  badge in the Guide’s channel cell when that channel meets the same
  local archive-capability rule as the Catch Up tab. Do not fetch
  archives while scrolling. Announce “Catch Up available” in VoiceOver;
  the badge does not promise that every past program can be played.
- Give the full channel name priority over logo size and decorative
  spacing. Allow the pinned column to use more width on narrow phones
  and wrap the exact name, including distinguishing suffixes such as
  East and West. Size the channel cell and corresponding program row
  together so they stay aligned. Keep the full name accessible for
  extreme cases, without making text tiny or using the logo as a substitute.
- Verify with long names, similar logos, no logo, favorite plus Catch Up,
  Dynamic Type, and vertical/horizontal scrolling. Supported and unsupported
  rows should remain easy to tell apart when switching providers or categories.

**Local implementation verified:** channel names wrap without a line limit,
the time grid follows the measured row height, and the badge lookup batches
the loaded channel IDs against the active local catalog. The existing Catch Up
tab and playback controls were not changed. Unsigned iOS Release compilation
and the focused 138 Live TV and 23 playback host checks passed, including
badge parity with Catch Up, provider isolation, active generation refresh,
and exact offsets for unequal row heights. No new IPA or rendered/device test.

## Second Guide slice: jump to a time

On iPhone and iPad, the pinned date follows the day at the left edge of the
programme grid. Tap it to jump to the start of a listed day or an hour in the
current Guide window. The existing **Now** shortcut remains. This scrolls only
the timeline, without changing the selected channel, filters, or playback.
It does not extend the EPG request or imply that every channel has data at
those times. Timezone labels distinguish repeated hours when clocks go back.
Unsigned arm64 iOS Release compilation and 145 Live TV plus 23 playback host
checks passed. No new IPA or on-device verification.

Owner visual checks: cross midnight in either direction, tap an available
time, and use Now to return. Repeat with Favorites and a category selected,
and verify the vertical channel position is retained. Check VoiceOver and
Reduce Motion. Program details and artwork are separate slices.

## Third Guide slice: program details and scheduled progress

The iOS details sheet gives the program title and provider description
separate headings, removes repeated/blank text, wraps metadata tags in compact
layouts, and keeps the live-channel action explicit. A long press (or the
VoiceOver **Program Details** action) opens details for the airing program;
its normal tap still tunes. A tracked bar and accessible percentage distinguish
scheduled progress from playback, and details show the scheduled minutes left.
Past or upcoming listings do not show an airing meter.

The current Guide model and SQLite reader have no verified per-program art
input. Use the existing channel logo or neutral TV placeholder in the
channel header. Do not guess artwork by title, use the channel logo as
program art, or request images from another service. To enable actual program
art, first obtain a credential-free provider fixture with an explicit art field
and unambiguous channel/airing association, then verify its parse/cache path and
non-blocking detail-only fetch.

Owner checks for this batch: long descriptions and tags at large text sizes;
missing text and logo; long-press and VoiceOver Details on the airing program
without tuning; normal tap still tunes; and a program boundary clears the
meter. Check the earlier channel-name, badge and time-jump changes in the
same physical pass before widening the channel browsing scope.
Unsigned arm64 iOS Release compiled; 153 Live TV and 23 playback checks passed,
including duplicate or missing provider text, progress boundaries and
unchanged default tune/details actions. No new IPA or on-device verification.

## Fourth Guide slice: channel row actions

The Watch Guide list uses its existing now/next cards. A separate star button
adds or removes a favorite without tuning, while tapping the card still tunes.
The grid keeps its existing favorite menu and gains a matching VoiceOver action.
Both Guide presentations offer **Hide Category** with a confirmation. It writes
only that provider’s existing category preference, rechecks the provider and
category at confirmation, and never changes playback or deletes saved favorites.
Restore visibility from the existing **Manage Categories** screen.

For the combined physical pass, verify that tapping the star does not retune,
the Favorites filter updates, Cancel leaves visibility alone, and confirming
Hide Category removes that category but not a visible alternate. Check that
the landing layout remains unchanged. No optional density mode was added.

All 13 landing contracts, 157 Live TV and 23 playback host checks, Build 14
transport trace comparison, patched engine check and unsigned arm64 iOS Release
compile passed. No IPA was built or published, and the combined Guide visual
and interaction pass is still open.

## Order and acceptance

1. **Owner gate passed:** the owner confirmed earlier-program playback, repeated
   rewind/fast-forward landing, and Return to Live on Build 27. Build 14 is the
   historical comparison. The new Guide changes still require their own device
   acceptance; this fix does not alter the Catch Up tab or transport.
2. **Guide and cards first:** test day changes across local midnight/DST,
   Now, favorites and channel restoration, VoiceOver, missing descriptions,
   active versus ended progress, collapsed groups, provider change and
   hide/unhide across Guide, search, favorites, history and Sports. For a hidden
   category with a visible alternate, retain the visible alternate.
3. **Artwork if evidence supports it:** present/no-art/malformed/stale fixtures,
   cache round trip and budget, no added requests on channel switch. Compare
   host large-catalog/query measures; don't infer physical switching times.
4. **Catch-up presentation last:** exercise unsupported, expired and ahead-of-live
   boundaries, supported archives, repeated presses and Return to Live while
   preserving Build 14 transport and Build 18 performance. Re-run the protected
   path, host playback and Sports suites, then obtain separate device acceptance.
