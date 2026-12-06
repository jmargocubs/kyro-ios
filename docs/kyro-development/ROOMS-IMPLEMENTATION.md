# Rooms: implementation report

Rooms is a second interface for the iPhone app: four rooms (Home, Watch, Live, Listen) and a Search
tab over the same pages, players, stores and saved data as Build 166. **Standard stays the default.**
Choose Rooms in Settings › Layout, and switch back the same way.

Experimental 1 (`com.cubbiestream.kyro.rooms`) ran on an iPhone 16 Plus. Section 14 covers the corrections
made from it, which have not run on a device yet.

- Branch `kyro/design-lab`, baseline `ddf2cc3b` (Build 166 app code at `bae402da`)
- Code: `iosApp/iosApp/Kyro/Rooms/`
- Prototype: `design-lab/index.html`; captures in `design-lab/captures/`

## 1. Design direction

Rooms is the structure. Two ideas come from the other concepts: Marquee's large artwork and restraint
(Home's hero, one crimson action per screen), and Tonight's personal Home and feature switches.

Crimson is spent on the main action, LIVE and progress. Everything else is neutral. Both of the user's
themes (Kyro Signature and Classic Dark) still supply every colour.

## 2. Information architecture

| Tab | Sections (header text) | Also here |
| --- | --- | --- |
| Home | — | What to resume, what is on, favorites, new episodes, server rows |
| Watch | For You · Movies · Series | Watchlist, Favorites, Collections, Calendar, Requests, History, Downloads; every server library |
| Live | Live TV · Sports | Guide, catch-up, categories and favorite channels, as in Build 166 |
| Listen | Radio · Podcasts | Both landing pages, as in Build 166 |
| Search | — | Movies, series, people, channels, programs, games, podcasts, stations |

- The section names replace the page title, so no page shows its name twice.
- A room reopens on the section it was left on.
- The sidebar lists every destination once, grouped by room. Server libraries sit under Watch.
- Anything that is not a room section (Settings, Downloads, Calendar, Favorites…) opens over the room with
  the system Back button.
- Links, widgets, Siri and Home shelves open the same destinations as before.

## 3. Library decision

There is no Library tab and no cross-media library. Each kind of saved thing already has one owner
(Silo, Live TV, Radio, Podcasts), and people look for it where they use it. A combined page would need a
second copy of that data or four unrelated lists on one screen. Saved items live in their rooms, and
Home gathers the ones worth resuming.

## 4. The rooms

**Home** opens on the title to resume, over its own artwork, with Resume and Details. It prefers the
series' artwork to an episode still, honours spoiler blur and Title Art, and starts below the header when
there is no artwork. It appears only while Continue Watching leads Home. Then: Continue Listening, your
teams, today's games, favorite and recent channels, favorite stations, new episodes, and the server's
rows. Empty shelves draw nothing. A Home the user arranged keeps its order and choices.

**Watch** opens on the user's lists, what to resume, and a shelf of every library the server gives them.
Each library opens its own page with Silo's Recommended, Library and Collections views. Nothing is
flattened, merged or copied.

**Live** shows the Build 166 Live TV and Sports Hub pages unchanged. No file in `LiveTV/` or the video
player changed.

**Listen** shows the Build 166 Radio and Podcasts pages. The eight Most Listened cards, the large Continue
Listening shelf, Discover, favorites, recents and sources are the same views. Only the page's own
title line is hidden, because the header already says it.

**Search** adds sports, podcasts and radio to the Build 166 search. Saved items, followed shows, loaded
games and IPTV music come from the device. Radio Browser and Apple Podcasts are asked once typing pauses
for 0.8 seconds; a new query cancels the last, and both clients cache. Filters are one row. The pinned field,
its themed background and the separate results scroll are unchanged, and so are the searches inside
Live TV, Radio and Podcasts.

## 5. Settings and personalization

- **Settings › Layout** chooses Standard or Rooms and, in Rooms, the features each room shows.
- Turning a feature off removes it from the tabs, sidebar, Home and Search. It deletes nothing, its settings
  stay in Settings, and a link that opens it still works. Show Everything restores all of them.
- In Rooms, Settings is grouped as Kyro X, Watch, Live, Listen, Account & Data, Support. The categories, pages
  and stored keys are the same; Standard keeps its own grouping.
- New storage: one key, `kyro.interface.rooms.v1`. No existing key changed meaning.
- Backup & Restore gains `navigation.hiddenFeatures`. The layout choice is not restored: it replaces the tab
  bar, which would close the Restore page midway.
- Editing Customize Home in Rooms saves to the same arrangement Standard uses, so podcast and radio shelves
  then also show in Standard.

## 6. Design system

`KyroDesign.swift` holds the spacing, card radius, minimum touch size, primary and secondary buttons, list chip and
card surface. The new screens use them. Existing pages keep their own components; moving them over
one page at a time is follow-up work.

## 7. Feature inventory

"Device" means the feature needs a check on an iPhone in Rooms. No row needs a data migration.

| Feature | Build 166 | Rooms | Function | Presentation | Device |
| --- | --- | --- | --- | --- | --- |
| Movies, Series | Tabs | Watch sections | Same | Same | Yes |
| For You | Tab or sidebar | Watch, first section | Same | Lists and libraries added above | Yes |
| Silo categories and collections | Library pages | Same pages, from Watch or sidebar | Same | Same | Yes |
| Provider libraries | Sidebar › Libraries | Watch › Libraries, sidebar › Watch | Same | Shelf added | Yes |
| Favorites, Watchlist, History, Collections | Sidebar, For You | Watch lists, sidebar | Same | Same pages | Yes |
| Calendar, Requests, Downloads | Sidebar | Watch lists, sidebar | Same | Opens with Back | Yes |
| Watch Party | Sidebar | Sidebar › Watch | Same | Same | No |
| Live TV, guide, categories, favorite channels | Tab | Live › Live TV | Same | Same | Yes |
| Catch-up, timeline, Start Over, quality | Live TV player | Same player | Same | Same | Yes, with Build 166 |
| Sports Hub and channel matching | Tab or sidebar | Live › Sports | Same | Same | Yes |
| Radio: Discover, favorites, recents, sources | Tab or sidebar | Listen › Radio | Same | Own title hidden | Yes |
| Podcasts: Most Listened, Continue Listening | Tab or sidebar | Listen › Podcasts | Same | Own title hidden | Yes |
| Global Search | Header icon | Search tab | Same, plus sports, podcasts, radio | Filter row | Yes |
| Customize Home | Page menu | Same | Same | Rooms default order | Yes |
| Phone remote | Header icon | Home, or anywhere while controlling a TV | Same | Fewer icons | Yes |
| Settings, themes | Sidebar | Sidebar | Same | Grouped by room | Yes |
| Backup & Restore | Settings | Settings | Same, plus hidden features | Same | Yes |
| Mini-player, PiP, Lock Screen, Bluetooth | Shell | Same shell | Same | Same | Yes |

## 8. Performance

Read from the code, not measured:

- Watch and Listen keep the sections you have opened; Live mounts one at a time (section 14). The sidebar is still built
  once per opening and never waits on the keychain.
- Watch reads the cached Home and library responses. It starts no request the app does not already share.
- Search uses the Live TV SQLite index for channels and IPTV music. Nothing loads a whole catalog.
- Hidden features also stop their Home loads (sports schedules, Live TV restore, podcast cache).
- Switching Live TV ↔ Sports rebuilds the page being opened and restores its scroll position, as an unpinned
  destination does in Standard.

## 9. Accessibility

In the code: 44 pt targets, selected and header traits on the section names and filters, Dynamic Type
on the hero (stacked buttons, more lines), sideways-scrolling section names at large text, Reduce Motion
respected, decorative artwork hidden from VoiceOver. Not yet tested with VoiceOver or the largest text sizes.

## 10. Validation

Code-level:

| Check | Result |
| --- | --- |
| `scripts/run-rooms-host-checks.sh` | 52 passed |
| Build 166 Live TV, Build 165 Live TV (catch-up, timeline, quality, playback) | 84 + 17, 126 + 32 passed |
| Build 164 → 146 chain (navigation, sidebar deadlock, cinematic loading, Radio, Podcasts) | 614 passed |
| Build 126, 128, 131, 139 (Home, Radio, rails, music) | Passed |
| Build 121, 153 and 165 | Stop at a check that the app still has an older version number. Not caused by this work |
| iOS Release compile, unsigned | Succeeded (`xcodebuild build -scheme Silo -configuration Release -destination generic/platform=iOS -jobs 2 CODE_SIGNING_ALLOWED=NO`) |

XCTest targets need a simulator and did not run. Two of their expectations were updated for the new backup entry.

Prototype: reviewed against the Build 166 captures by me. That is a design opinion, not user testing.

## 11. What needs a device

1. Switch Standard → Rooms → Standard. Tabs, favorites and Home order are unchanged.
2. Home's hero: artwork behind the header, a title with no artwork, a long title, a small iPhone.
3. The section names fit beside the header buttons on the smallest iPhone.
4. Live TV keeps playing, or enters PiP, exactly as in Standard when changing rooms.
5. Radio and podcast playback, the mini-player and Search with the keyboard up.
6. Hide Radio, then check the tabs, sidebar, Home and Search. Show it again.
7. The Build 166 catch-up list, in both layouts.

## 12. Taking Build 166 corrections

Fix Build 166 on its own branch, then merge that branch into `kyro/design-lab`. Live TV, catch-up and player fixes
cannot conflict: this branch changed no file there. Expect conflicts only in `ContentView.swift`
(`standardTabs` holds the old tab bar), `HomeView.swift`, `SearchView.swift` and `Kyro/Shell/`.
Then run `scripts/run-rooms-host-checks.sh` and `scripts/run-build166-livetv-host-checks.sh`.

## 13. Limits and deferred work

- iPhone only. iPad and Mac keep their sidebar layout; tvOS is untouched.
- Sports search covers the games Home has loaded (today, tomorrow and your teams).
- Existing pages keep their own cards and headers until they adopt `KyroDesign`.
- Other clients: none changed. Rooms is a private experiment, so no parity issues were opened.

## 14. Experimental 2: performance and usability

### What was slow

| Finding | Evidence | Correction |
| --- | --- | --- |
| Every section switch redrew every view that asks whether Rooms is on | Host benchmark on the real store: 10 switches, 10 invalidations of each such view | 0 in the same benchmark. A host check keeps it so |
| Every section switch threw the page away: loaded rows, scroll position and library sub-page, then loaded it again | Code; Standard keeps its tabs | Watch and Listen keep opened sections. Only the one in view loads |
| The first Home request was cancelled and started over while nothing was on screen | Device journal: 22 of 32 launches (both layouts), first rows about 1.3 s later (median) | The first rows land, then Home refreshes |
| A refresh that returned the same rows still redrew the page | Host experiment with a non-Equatable type | `ResolvedSection` is Equatable |
| Returning to For You, Movies or Series refetched about 0.5 to 1.3 MB each time | Saved response sizes; request counts in the device journal | Rows under a minute old are reused unless something changed them. Pull to refresh always loads |
| Every library-list refresh fetched a landing page again for each open library page | Code | Only for the page in view, and only when it has no rows |

The sidebar was not slow: the device journal shows no stall in Rooms (worst frame 30 ms). Its Build 163 and 164
deadlock corrections are unchanged.

**Not measured yet:** frame times while switching and scrolling on a device. The next build writes a `switch` line
to the diagnostics journal for each change of section, in both layouts: time to the first frame, longest frame gap,
hitches and main-thread CPU. Compare `layout=rooms` with `layout=standard`.

### What changed on screen

- **Library pages:** Recommended, Library and Collections sit at the top. The floating dock that stacked over the
  mini-player and tab bar is gone in Rooms. Tapping the page in view scrolls it to the top.
- **Sidebar:** profile and server on one line, opaque background, even spacing, and a quiet selected row.
- **Search:** Top Results lists exact and close matches of any kind first. Kinds that hold the typed words come before
  loosely related ones, and empty kinds take no space. No request was added.
- **Sign-in:** the guest podcasts button hides while the keyboard is up.

### Larger visual work for the next build

- One card, header and segmented-control style across Watch, Radio, Podcasts and Sports.
- Watch's list chips scroll sideways and hide the last few on a small iPhone.
- Home's hero draws its artwork through a gradient mask. Its scrolling cost is unmeasured.
- Radio and Podcasts still draw their own section bars under the header's.

### Validation

- `scripts/run-rooms-host-checks.sh`: 70 passed. Build 166 Live TV 84 + 17, Build 165 Live TV 126 + 32.
- Unsigned iOS Release compile: succeeded.
- Builds 121, 130, 143, 144, 153, 155, 156 and 165 stop at checks of old version numbers or wording. With those made
  non-fatal in a scratch copy, the rest run, and their results match the commit this work started from.
- Builds 129, 135, 138, 140, 150 and 151 no longer compile their source lists, before and after this work.

## 15. Build 166 Live TV: permanent inventory

Rooms must keep all of this. Nothing here may be replaced by a generic Rooms component or an older sheet.
Commits: `860f3005`, `96e04fcb`, `36a27c52`, `a9df42f8`, `61dc09f8`, `b6b80d59` (baseline `bae402da`).

Check on a device before accepting any Rooms build:

- [ ] Portrait: the video stays put while the timeline scrolls under it, grouped Today, Yesterday, then earlier days
- [ ] Provider catch-up shows only where the provider offers it
- [ ] One tap plays a past programme; Start Over and Return to Live work
- [ ] Seek and skip inside a past programme
- [ ] Quality opens as the small anchored menu, in portrait and in landscape
- [ ] Replay availability follows each quality, and switching quality keeps a compatible past programme playing
- [ ] The full-screen programme list opens over the video
- [ ] Picture in Picture and rotation keep playback going
- [ ] Changing rooms leaves or continues Live TV exactly as changing tabs does in Standard

`scripts/run-rooms-host-checks.sh` fails if those commits' views leave the Live TV player or if Rooms types appear in
`LiveTV/`. `scripts/run-build166-livetv-host-checks.sh` covers their behaviour.

## 16. Letterboxd

Taken by hand from `kyro/letterboxd-social-ios` at `a4a98712`; the branch was not merged. It reads the public RSS feeds
of up to 24 members the user picks. There is no sign-in, no private activity, and nothing is written to Letterboxd.

| Wanted | Available | Where in Rooms |
| --- | --- | --- |
| Ratings and reviews | Yes, from the chosen members | Movie page, one line that opens |
| Recent activity | Yes | Last shelf of Watch › For You; its own page |
| Popular, top rated | Among the chosen members only | The Letterboxd page |
| Site-wide trending, watchlists, lists | No: the feeds do not carry them as films Kyro can open | — |
| Account | Choosing members; not a login | Settings › Account & Connections › Letterboxd |

- Off until the user turns it on and picks a member. Until then no shelf, chip or request exists.
- No tab, sidebar row, shell or Library. The branch's Social tab and placement settings were left out.
- Feeds load only when a Letterboxd surface or a movie page is open: three at a time, reused for 30 minutes,
  cancelled when the profile changes. A movie page waits a second first, so its own requests go ahead.
- Choices are saved per server, account and profile in the app's own preferences. They are not in Backup & Restore.
  No keychain item, App Group, URL scheme or bundle ID was added or changed.
- The branch saved choices under `kyro.social.letterboxd.<personal|public|development>.v2.<scope>`; Rooms uses
  `kyro.social.letterboxd.v2.<scope>`. When the new key is empty for a profile, its old copy is adopted once
  (personal first) and left in place. This matters only for a branch build installed under the official bundle ID;
  Kyro Labs Build 167 (`com.cubbiestream.kyro.labs`) has its own preferences and cannot carry over.
- Not in `.kyromigration` or `.kyrosettings`: the scope suffix holds the device-local account ID, so copied keys
  would not match on another install without remapping.
- Deliberately left out of the branch's UI: the Watched view, the member profile link under the member picker,
  and clearing loaded activity when the app goes to the background (replaced by the 30-minute reuse window).
- `scripts/run-letterboxd-host-checks.sh` runs its tests on the Mac.

## 17. Final performance pass

No screen was redesigned. Nothing here has run on an iPhone yet; the phone figures below describe the builds before it.

| Found | Evidence | Change |
| --- | --- | --- |
| Podcast covers are stored at 3000 × 3000, up to 15.8 MB, and decoded whole for every thumbnail | Phone's artwork cache; Mac decode 66–411 ms | Square covers get a 1400 px copy once; Mac decode 11–22 ms |
| Home was downloaded again on every return, often twice | 175 responses of about 1.15 MB in 29 launches | Rows under a minute old stay. Changes made on the phone still refresh at once |
| The splash held for half a second after its animation | 2.14 s median of a 2.55 s launch | 1.5 s, same animation |
| Saved pages decoded one after another at launch | 4.3 MB; Mac 90 ms | Decoded in parallel; Mac 34.5 ms |
| Podcast playback rewrote the 1 MB preferences file every 15 s | Phone file size; Mac test of the rewrite | Positions go to a small file; the full save runs on pause, seek, end and every 5 minutes |
| Playback redrew every podcast list every 15 s and republished widgets every minute | Source | Once a minute, and every 5 minutes |
| Restoring podcast feeds redrew lists once per show | 19 shows, 5,143 episodes | Published six shows at a time |
| Home's channel logos and two Radio images skipped the shared cache or decoded at full size | Source | Shared cache, decoded to the size drawn |

Trade-offs: a change made on another device can take up to a minute to appear on Home if its live notice is missed, and
resume cards move once a minute during playback.

The lifecycle journal now records `switch launch` for the second after the splash, and `memory_mb` on every switch.

Validation: `scripts/run-rooms-performance-host-checks.sh` (16 checks), plus new podcast position checks in Build 133's.
Unsigned iOS Release compiles succeeded for the standard app and for Kyro X Rooms (`KYRO_ROOMS_EXPERIMENTAL`, its own
bundle ID, App Group and URL scheme).
