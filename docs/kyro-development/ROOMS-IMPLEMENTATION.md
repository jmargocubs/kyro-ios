# Rooms: implementation report

Rooms is a second interface for the iPhone app: four rooms (Home, Watch, Live, Listen) and a Search
tab over the same pages, players, stores and saved data as Build 166. **Standard stays the default.**
Choose Rooms in Settings › Layout, and switch back the same way.

Nothing has run on a device or in a simulator yet. The app compiles and the host checks pass; how it
looks, scrolls and feels is untested.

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

- A room mounts one section at a time, so at most four content pages are alive. The sidebar is still built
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
