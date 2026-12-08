# 06 · UI/UX audit (official Rooms interface)

**Evidence limit.** No simulator or device was used: the project rules forbid routine simulator
runs, and physical-device interaction needs the owner's permission for the session. Every finding
here is **source-based** unless it cites an owner acceptance record. Visual claims about colour,
spacing or rhythm cannot be verified this way and are listed as questions for a device capture,
not as defects. The previous UI/UX audit (`iosApp/artifacts/kyro-uiux-audit-2026-11-12.md`,
untracked) predates Rooms and is mostly superseded.

## 1. Structure as built

- Four rooms (Home, Watch, Live, Listen) plus the system Search tab (`KyroRoomTabBar`), with the
  room's sections as large text in the header (`KyroRoomSectionSwitcher`, 22 pt selected,
  17 pt resting, scaled with Dynamic Type, capped at xxxLarge so the header stays one row).
- Watch and Listen keep opened sections alive (instant return, kept scroll position); Live rebuilds
  so that leaving it stops inline playback (`KyroRoomPages.keepsPages`).
- Sidebar groups by room plus "Kyro X" (Downloads, Settings); hidden features disappear from rooms,
  sidebar, Home and Search without deleting data.
- Design rules (`ROOMS-IMPLEMENTATION.md`): crimson only for the main action, LIVE and progress;
  everything else neutral; Marquee-style large artwork on Home.

This is a coherent structure. Nothing found argues for replacing it.

## 2. What works well (protect)

- **One place per feature.** The room model is pure and tested (Rooms host checks: 104 pass,
  re-run 2026-12-08). Links, widgets and shelves still resolve because every room section maps to
  a global destination.
- **Restraint in the player.** Build 14 removed buffering and seeking pop-ups; only first
  connection and failure draw on video. The owner accepted this.
- **Accessibility groundwork.** Section buttons carry `.isSelected`/`.isHeader` traits and
  identifiers; Live TV controls have labels and hints; reduce-motion respected in the switcher.

## 3. Findings

| ID | Classification | Finding | Evidence | Suggested direction |
|---|---|---|---|---|
| U-01 | Architectural risk | Three iPhone shells in code (Rooms, Standard, pre-Build 27 legacy) plus the iPad layout, all wired through `MainTabView` in `ContentView.swift` (4,815 lines). Every navigation change must be reasoned about in several layouts. | `Kyro/Rooms/KyroRoomsShell.swift`, `Kyro/Shell/KyroUnifiedNavigation.swift` (`legacyShellKey`) | Owner decision: retire the legacy shell now; decide whether Standard stays selectable |
| U-02 | Incomplete | Time-shift controls absent on live; Start Over hidden in the programme list. | `LiveTVPlayerChromeLayout.swift:57`, `LiveTVWatchView.swift:827` | M2 (owner-approved) |
| U-03 | Improvement | Many Live TV entry surfaces (Home, Guide, category browser, portrait watch, full screen, landscape, inline, Sports inline) each with its own chrome file (`LiveTVFullScreenChrome`, `LiveTVInlinePlayerChrome`, `LiveTVWatchView`, `KyroSportsInlinePlayer`). Policy is shared (`LiveTVPlayerChromeLayout`), drawing is not. | `LiveTV/` | Align button order, sizes and labels through the shared layout before adding controls |
| U-04 | Improvement | Mixed-language risk: Kyro strings are English literals (`Text("Live")`) with `SWIFT_EMIT_LOC_STRINGS: NO`, while Silo strings are localized into 39 languages. On a non-English device the app would mix languages. | `iosApp/project.yml`, `Kyro/*` | Owner decision: declare Kyro English-only (and drop unused localizations, see PF-01) or localize Kyro strings |
| U-05 | Improvement (minor) | Wording drift: the timeline chip says "START", VoiceOver says "Start Over"; full screen says "LIVE"/"Return to Live". | `LiveTVWatchView.swift:833-842` | Settle a small vocabulary: Start Over, Live, Return to Live |
| U-06 | Research required | No current Rooms screenshot baseline exists in the repository. Typography, spacing, colour and artwork consistency between Kyro pages and inherited Silo pages cannot be judged from source. | — | Owner captures one screenshot set (each room, a detail page, each player state) on the iPhone 16 Plus; review against the design rules |
| U-07 | Improvement | Section switcher caps Dynamic Type at xxxLarge and scrolls sideways; accessibility sizes beyond that are not tested elsewhere. | `KyroRoomsShell.swift` (`.dynamicTypeSize(...xxxLarge)`) | Include AX sizes in the screenshot baseline |
| U-08 | Research required | Small iPhone layouts: Kyro is developed on an iPhone 16 Plus; no evidence of checks on a 6.1-inch or SE-size screen. Landscape applies only to the full-screen players (earlier owner decision). | owner records | Add one small-screen pass to the UI milestone |

## 4. Premium-feel opportunities (no redesign)

Ranked by value for effort, all keeping the Rooms identity:

1. **Player consistency:** same control set, order and sizes across portrait, full screen,
   landscape and Sports, with Start Over and live rewind in the same place everywhere.
2. **Loading and empty states:** one skeleton style for Kyro and Silo pages; one empty-state
   component with a single action.
3. **Artwork:** one aspect-ratio and corner-radius rule per card type across rooms.
4. **Fewer controls on dense pages:** Radio and Podcasts have the most surfaces; hide rarely used
   ones behind the page menu rather than removing features.
5. **Motion:** keep transitions short and disabled under Reduce Motion, as the switcher already
   does.

## 5. Acceptance for a UI milestone

- Screenshot baseline before and after, same data, same device, light and dark if both are used.
- VoiceOver walk through each room and the player.
- Largest standard and one accessibility Dynamic Type size.
- One small-screen device or simulator pass, with approval.
