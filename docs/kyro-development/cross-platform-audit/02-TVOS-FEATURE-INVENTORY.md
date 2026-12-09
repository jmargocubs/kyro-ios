# 02 · tvOS feature inventory

Baseline: `kyro/tvos` at `0a4baf6f` (three commits past tag
`kyro-tvos-marquee-exp10-rollback`, including Marquee Experimental 11).
Release config version 1.0.0 build 11. Read-only source inspection.

Status vocabulary: **Fully**, **Partial**, **Experimental**, **Disabled**,
**Missing**, **Platform-inappropriate**, **Requires device**.

## 1. Shell and navigation (Marquee, 10-foot)

| Feature | Status | Evidence |
|---|---|---|
| Marquee shell (focus-driven, cinematic) | Fully | `tvOS/Navigation/TVMainTabView.swift`, `TVTopMenuBar.swift` |
| Top menu + focus ownership | Fully | `TVMainTabView`, `TVTopMenuPanelFocus`, `docs/tvos-focus.md` |
| Global destinations | Fully | `Kyro/Shell/KyroGlobalNavigation.swift` (`home`, `movies`, `series`, `sports`, `forYou`, `favorites`, `liveTV`) |
| Search | Fully | `Screens/Search/`, `AppTab.search` |
| My Stuff | Fully | `tvOS/Navigation/TVMyStuffView.swift` |
| Radio destination (Marquee) | Fully | `tvOS/Radio/`, roadmap "tab after Sports" |
| Letterboxd surfaces | Fully | `tvOS/Social/TVLetterboxdViews.swift` |
| Downloads / offline | Fully | `Downloads/` (34 files) |
| Top Shelf | Fully | `TopShelf/` |
| Profile / server switchers | Fully | `AppTab.switchProfile`, `.switchServer` |
| Cascade selector / focus watchdog | Fully | `TVCascadeSelector.swift`, `TVFocusWatchdog.swift` |

## 2. Live TV (`LiveTV/` + `tvOS/LiveTV/`)

| Feature | Status | Evidence |
|---|---|---|
| Guide-first landing | Fully | `tvOS/LiveTV/TVLiveGuideHomeView.swift`, `TVLiveTVLandingView.swift` |
| On Now (favorites, recently watched, live sports) | Fully | `TVLiveGuideHomeView` |
| All Channels / Categories | Fully | `TVLiveTVView.swift` |
| Category pin / hide / reorder + search | Fully | acceptance Exp 10/11; `KyroLiveTVNavigationPreferences.swift` |
| Favorites / hidden channels | Fully | `TVLiveTVVisibility.swift`, `TVLiveTVHiddenManagementView.swift` |
| Channel search | Fully | `LiveTVChannelSearchIndex.swift` |
| EPG guide overlay | Fully | `TVChannelGuideOverlay.swift`, `LiveTV/EPG/` (16 files) |
| Programme details | Fully | guide overlay |
| Channel surfing | Fully | `TVChannelSurf.swift` |
| Catch-up / archive browser | Fully | `TVArchiveBrowser.swift`, `LiveTV/Archive/` |
| Start Over / Return to Live | Fully | acceptance checklist |
| Rewind / forward in replay | Fully | `TVLivePlayerChrome.swift` |
| Transport relay (cleartext/loopback) | Fully | `LiveTV/Transport/LiveTVStreamRelay.swift`, `LiveTVTransport.swift` (tvOS only) |
| Bounded download | Fully | `LiveTVBoundedDownload.swift` (tvOS only) |
| Provider setup / management / refresh | Fully | `TVProviderSetupView.swift`, `TVProviderManagementView.swift`, `TVProviderRefreshCoordinator.swift` |
| Phone pairing receiver | Fully | `TVLiveTVPairingView.swift` |
| Playback options / settings | Fully | `TVLivePlaybackOptions.swift`, `TVLivePlayerSettings.swift` |
| Stream scoring (measured) | Fully | Exp 8/9; `TVSmartStreamSelection.swift` |
| Live TV Back focus ownership | Fully (Exp 10/11) | `back_handoff` journal; acceptance |
| Compact phone layout | Platform-inappropriate | 10-foot UI |
| Browse-focus / guide-focus | Fully | `TVLiveTVBrowseFocus.swift`, `TVLiveTVGuideFocus.swift` |

## 3. Media — movies, series, audiobooks

| Feature | Status | Evidence |
|---|---|---|
| Home discovery (Marquee) | Fully | `Screens/Home/`, `tvOS/Screens/Detail/TVHeroSynopsis.swift` |
| Recommendations / For You | Fully | `Screens/Recommendations/` |
| Recently added / continue watching | Fully | Home + Silo |
| Watch history / watchlists | Fully | `TVMyStuffView` |
| Collections | Fully | `Screens/Collections/` (4 files), `TVLibraryCollectionsView.swift` |
| Genres / filters / sorting | Fully | `TVBrowseFilterUI.swift`, libraries |
| Search (server Meilisearch) | Fully | `Screens/Search/` |
| Media detail (movie/series/audiobook) | Fully | `tvOS/Screens/Detail/` |
| Cast / trailers / related | Fully | `TVDetailCastRail`, `TVTrailersRail`, `TVSimilarRail` |
| Episode / season navigation | Fully | `TVEpisodeRail`, series layouts |
| Series detail layout options (Adaptive/Cinematic/Split) | Fully | acceptance checklist |
| Resume / next episode | Fully | detail + player |
| Quality / version selection | Fully | `TVPlaybackSelectorRow.swift` |
| Downloads / offline | Fully | `Downloads/` (34 files) |
| Audiobooks | Fully | `Screens/Audio/` (13 files) |
| Box sets | Missing | no `Screens/BoxSets` on tvOS |
| Shuffle | Fully | `Screens/Shuffle/` (1 file) |
| Calendar | Fully | `Screens/Calendar/` (8 files) |
| Requests | Fully | `Screens/Requests/` (22 files) |

## 4. Sports (`Kyro/Sports/` + `tvOS/Sports/`)

| Feature | Status | Evidence |
|---|---|---|
| Live / upcoming / finished games | Fully | `TVSportsHubView.swift` |
| League navigation + filters | Fully | `KyroSportsHubStore.swift`, `TVSportsScoreboard.swift` |
| Team following / favourite teams | Fully | acceptance checklist |
| Schedules / scores / statistics | Fully | `TVSportsScoreboard`, `TVSportsPresentation` |
| Event artwork / team colours | Fully | `TVTeamColor.swift` |
| Provider / network channel matching | Fully | `KyroSportsStreamMatcher.swift` |
| Alternative feeds | Fully | `TVPlayerFeedBrowsers.swift` |
| Smart stream selection / fallback | Fully | `TVSmartStreamSelection.swift`, `KyroSportsFallbackHostFixtures.swift` |
| Broadcast quality ranking (shared file) | Missing | `KyroSportsBroadcastRanking.swift` absent on tvOS |
| Event deduplication | Fully | `KyroSportsHubStore` |
| Timezone handling | Fully | `KyroSports*`, tests |
| Sports news | Fully | `TVSportsNews.swift` (tvOS only) |
| Pregame views | Fully | `TVSportsPregameViews.swift` |
| Playback transitions | Fully | `KyroSportsPlaybackCoordinator` |
| Directory (team/league browse) | Partial / Missing | no `KyroSportsDirectory.swift` equivalent |

## 5. Radio (`Kyro/Radio/` + `tvOS/Radio/`)

| Feature | Status | Evidence |
|---|---|---|
| Internet Radio (Radio Browser) | Fully | `KyroRadioBrowserClient.swift` |
| Custom M3U sources | Fully | `TVRadioManageView.swift` |
| IPTV music collections | Fully | `KyroIPTVMusicLibrary.swift` |
| SiriusXM metadata (XMPlaylist) | Fully (Exp 11 fixed) | `KyroXMPlaylist.swift` |
| Song/artist metadata | Fully | `KyroRadioTrackMetadata.swift` |
| Search ranking (folded words, aliases, Show All N) | Fully (Exp 11) | `KyroRadioSearch.swift` (tvOS only) |
| Possible Music Channels tier | Fully (Exp 11) | `Kyro/Radio/KyroRadioSearch.swift` |
| Album-art licensing policy (covers off) | Fully (Exp 11) | `KyroRadioAlbumArtPolicy` (tvOS only) |
| Radio Browser outage messaging + 60 s hold | Fully (Exp 11) | `KyroRadioSearch.swift` / browser client |
| Playback ownership (video ↔ radio) | Fully (Exp 11) | `TVVideoPlaybackOwnership` on every `PlayerView` |
| Favorites / history | Fully | `KyroRadioStorage.swift` (tvOS only) |
| Statistics ("this Apple TV only") | Fully | `TVRadioStatisticsView.swift` |
| Now Playing / Lounge / sleep timer | Fully | `TVRadioNowPlayingView.swift`, `TVRadioLounge.swift` |
| Radio playing badge | Fully | `TVRadioTVSupport.swift` |
| Equalizer / effects | Missing | iOS only |
| Turntable / visualizer | Missing (intentional) | acceptance says "no visualizer" |
| Music Choice OCR | Missing | iOS-only experimental |
| Shazam recognition | Disabled (research) | Exp 11 §11 owner decision |
| Personalization / discover shelves | Partial | Marquee Radio pages, not iOS's shelf set |
| Background audio | Platform-inappropriate | tvOS pauses; no background audio |
| Radio source backup | Missing | roadmap deferred |
| Podcasts in Radio | Missing | roadmap deferred |

## 6. Social and other

| Feature | Status | Evidence |
|---|---|---|
| Letterboxd RSS / friends / activity / spoilers | Fully | `TVLetterboxdViews.swift`, `Letterboxd*.swift` |
| Multiple usernames per profile | Fully | `LetterboxdSocialStore.swift` |
| Letterboxd watchlist/likes | Missing | public feeds don't carry |
| Podcasts | Missing (deferred) | roadmap "Podcasts and audiobooks in Radio" deferred; no `Kyro/Podcasts` |
| Widgets | Platform-inappropriate | Top Shelf instead |
| Siri / Shortcuts | Partial | `Siri/` (2 files) |
| Notifications | Fully | `Notifications/` (9 files) |
| Phone pairing receiver | Fully | `FEAT-PAIR-TV` |
| Watch Party | Fully | `WatchParty/`, `Screens/WatchParty/` |
| Settings backup/restore | Missing | tvOS roadmap defers Radio/Letterboxd backup and phone transfer |
| Profiles | Fully | `Screens/Profiles/`, `tvOS/Profiles/AppleTVUserContext.swift` |
| Diagnostics | Fully | `TVDiagnostics*` screens, player "Last error" |

## 7. Infrastructure

| Area | Status | Evidence |
|---|---|---|
| AetherEngine | Pinned `c74ec2f2`, no Kyro patches | `iosApp/project.yml` packages |
| Networking core | Fully | `Networking/` (104 files) |
| API v2 | Fully | `Networking/APIv2/` |
| Keychain / token store | Fully | `TokenStore.swift` |
| Privacy manifest | Identical to iOS | `PrivacyInfo.xcprivacy` |
| Focus rules | Documented | `docs/tvos-focus.md` |
| Host test suites | 363 test files | `iosApp/Tests/` |
