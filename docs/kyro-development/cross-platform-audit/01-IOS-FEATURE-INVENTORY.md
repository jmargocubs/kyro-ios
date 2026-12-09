# 01 · iOS feature inventory

Baseline: `kyro/ios` at `a550bf85` (tag `kyro-ios-v1.0.166-build17-dev`,
version 1.0.166 (17)). Read-only source inspection.

Status vocabulary: **Fully** (wired and reachable), **Partial**,
**Experimental**, **Disabled**, **Missing**, **Platform-inappropriate**,
**Requires device**.

## 1. Shell and navigation

| Feature | Status | Evidence |
|---|---|---|
| Rooms shell (compact, phone-first) | Fully | `Kyro/Shell/KyroSidebarModel.swift`, `KyroSidebarView.swift`, `KyroGlobalNavigation.swift` |
| Five global destinations with a chosen fourth tab | Fully | `ContentView.swift` (`KyroGlobalDestination`, `KyroFourthTab`) |
| Destinations: Home, Movies, Series, Sports/Favorites/Radio/Podcasts (fourth), Live TV | Fully | `KyroGlobalDestination.tabDestinations` |
| Search destination | Fully | `KyroSidebarModel` `.search`, `Screens/Search/` |
| Downloads destination | Fully | `KyroSidebarModel` `.downloads`, `Downloads/` (36 files) |
| Letterboxd destination | Fully | `KyroSidebarModel` `.letterboxd`, `Kyro/Social/` |
| More menu | Fully | `Kyro/Shell/KyroMoreMenu.swift` |
| Global search (movies, TV, people, channels, programmes) | Fully | `Screens/Search/UnifiedSearchCoordinator.swift`, `UnifiedProgramSearchPresentation.swift` |
| Server-ranked Meilisearch movie/TV search | Fully | documented in `docs/kyro-development/BUILD9-MEILISEARCH-ORDER.md` |

## 2. Live TV (`LiveTV/`, 61 files)

| Feature | Status | Evidence |
|---|---|---|
| Landing / On Now | Fully | `LiveTV/Home/`, `LiveTVViews.swift` |
| Channel browser / All Channels | Fully | `LiveTVBrowseModel.swift`, `LiveTVViews.swift` |
| Provider categories | Fully | `LiveTV/Guide/LiveTVCategoryBrowser.swift` |
| Category pin / hide / reorder | Fully | `FEAT-CAT-84`; `KyroLiveTVNavigationPreferences.swift` |
| Channel favorites | Fully | `LiveTVRecentlyWatched.swift`, guide models |
| Recently watched | Fully | `LiveTVRecentlyWatched.swift` |
| Continue watching | Fully | live + Silo progress integration |
| Channel search and ranking | Fully | `LiveTVChannelSearchIndex.swift`; `LiveTVChannelSearchRankingStoreChecks.swift` |
| EPG guide | Fully | `LiveTV/EPG/` (16 files) |
| Programme details | Fully | `LiveTVProgrammePanel.swift` |
| Guide overlays | Fully | `LiveTV/Guide/`, `LiveTVInlinePlayerChrome.swift` |
| Catch-up discovery | Fully | Builds 14–17; `LiveTV/Archive/` |
| Archive playback | Fully | `LiveTVArchivePlayback.swift` (protected Build 14 path) |
| Start Over | Fully | Build 16/17 action; shares `playFromArchive` |
| Return to Live | Fully | Build 14 coordinator path |
| Rewind / fast-forward archive | Fully | `LiveTVFullScreenChrome.swift`, `LiveTVWatchView.swift` |
| Timeline / scrubbing | Fully | `LiveTVProgrammeTimeline.swift` |
| Channel switching | Fully | `LiveTVService`, channel step |
| Provider setup (M3U, Xtream) | Fully | `Kyro/LiveTVNavigation`, `LiveTVChannelCatalogImporter.swift` |
| Multiple providers | Fully | `ServerRegistry`, provider store |
| Channel matching | Fully | `LiveTVChannelRelevance.swift`, `LiveTVChannelHealth.swift` |
| Stream health ranking | Fully | `LiveTVChannelHealth.swift` |
| Transport selection | Partial | Direct load; no loopback relay (tvOS has one) |
| Error recovery | Fully | `LiveTVPlaybackController` (Build 14) |
| Playback diagnostics + export | Fully | Build 14 redacted export; `PlaybackStatsPanel` |
| Player customization | Fully | Playback settings, buffering quality, picture modes |
| Quality variants / selector | Fully | `Archive/LiveTVQualityVariants.swift`, `LiveTVQualitySelector.swift` |
| Channel catalogue store + importer | Fully | `LiveTVChannelCatalogStore.swift`, `LiveTVChannelCatalogImporter.swift` |
| Xtream JSON stream scanner | Fully | `XtreamJSONStreamScanner.swift` |
| Compact navigation-first redesign | Partial (planned) | `ROADMAP.md` Build 19 direction; not implemented |
| Sports Hub separation from Live TV | Fully | separate destination |

## 3. Media — movies, series, audiobooks

| Feature | Status | Evidence |
|---|---|---|
| Home discovery (Rooms) | Fully | `Screens/Home/` |
| Recommendations / For You | Fully | `Screens/Recommendations/` |
| Recently added | Fully | Home + libraries |
| Continue watching | Fully | Home + Silo progress |
| Watch history | Fully | `Screens/Personal/` |
| Watchlists | Fully | library/social models |
| Collections | Fully | `Screens/Collections/` |
| Box sets | Fully | `Screens/BoxSets/` (2 files) |
| Genres / filters / sorting | Fully | `Screens/Browse/`, `Screens/Sections/` |
| Search (server Meilisearch) | Fully | `Screens/Search/` |
| Media detail pages | Fully | `Screens/Detail/` |
| Cast, crew, trailers, related | Fully | detail subviews |
| Episode and season navigation | Fully | detail + series |
| Resume and next episode | Fully | player + detail |
| Quality/version selection | Fully | `PlayerSettingsSheet`, track selection |
| Downloads / offline | Fully | `Downloads/` (36 files) |
| Audiobooks | Fully | `Screens/Audio/` (13 files), `Audiobook*` tests |
| Shuffle | Fully | `Screens/Shuffle/` |
| Calendar | Fully | `Screens/Calendar/` |
| Requests | Fully | `Screens/Requests/` (25 files) |

## 4. Sports (`Kyro/Sports/`, 51 files)

| Feature | Status | Evidence |
|---|---|---|
| Live / upcoming events | Fully | `KyroSportsHubView.swift` |
| League navigation | Fully | `KyroSportsHubStore.swift` |
| Team navigation + directory | Fully | `KyroSportsDirectory.swift` |
| Schedules and scores | Fully | `KyroSportsHubStore`, scoreboard views |
| Event artwork / team colours | Fully | `KyroSportsEventPreview.swift`, theme |
| Provider / network channel matching | Fully | `KyroSportsStreamMatcher.swift` |
| Alternative feeds | Fully | feed browsers, `KyroSportsOtherFeedsLimit` |
| Broadcast quality ranking | Fully | `Matching/KyroSportsBroadcastRanking.swift` |
| Automatic candidate fallback | Partial | `autoPlayCandidates` present; bounded mid-event switch still a P1 in `ROADMAP.md` |
| Event deduplication | Fully | `deduplicatedByLeagueAndProviderID` |
| Timezone handling | Fully | `KyroSports*` + `CalendarTimeZoneTests` |
| Sports search | Fully | directory + matcher |
| Playback transitions | Fully | `/ Playback/KyroSportsPlayerScoreboard.swift` |
| Refresh / caching | Fully | `KyroSportsHubStore` cache + poll policy |
| Error handling | Fully | stale/refresh notices |
| Settings | Fully | `KyroSportsSettingsView.swift` (iOS only) |
| Unexpected-pause verification | Requires device | `ROADMAP.md` P0 open item |

## 5. Radio (`Kyro/Radio/`, 39 files)

| Feature | Status | Evidence |
|---|---|---|
| Internet Radio (Radio Browser) | Fully | `KyroRadioBrowserClient.swift` |
| Custom M3U/source | Fully | `KyroRadioCustomSources.swift` |
| IPTV music collections | Fully | `KyroIPTVMusic.swift`, `KyroIPTVMusicClassifier.swift` |
| SiriusXM metadata (XMPlaylist) | Fully | `KyroXMPlaylist.swift` |
| Song/artist/album metadata | Fully | `KyroRadioTrackMetadata.swift` |
| Music Choice OCR | Experimental | `KyroMusicChoiceOCR.swift` (needs second decode) |
| Shazam recognition | Experimental | `KyroRadioSongRecognizer.swift`; sideload unverified |
| Favorites / history | Fully | `KyroRadioLibrary.swift` |
| Statistics | Fully | `KyroRadioStatisticsView.swift` |
| Equalizer / effects | Fully | `KyroRadioEqualizer.swift`, `KyroRadioEffectsViews.swift` |
| Turntable / visualizer | Fully | `KyroRadioTurntable.swift` |
| Personalization / discover shelves | Fully | `KyroRadioPersonalization.swift`, `KyroRadioDiscoverShelves.swift` |
| Genre / country / language views | Fully | `KyroRadioGenres.swift`, `KyroRadioGenreViews.swift` |
| Search | Fully (older ranking) | search in `KyroRadioViews.swift`, `KyroIPTVMusic.swift` |
| "Show All N" / possible-music tier | Missing | tvOS Exp 11 only |
| Album-art licensing gate | Partial | no `KyroRadioAlbumArtPolicy`; iOS uses iTunes artwork path |
| Playback ownership vs video | Partial | `KyroPlaybackExclusivity` exists; `PlayerView` does not claim like tvOS Exp 11 |
| Radio Browser outage messaging | Partial | 429/5xx handled; no 60 s hold / "temporarily unavailable" copy |
| Background audio | Fully | iOS audio session |
| Source backup | Fully | `KyroRadioBackupSettings.swift` |

## 6. Social and other

| Feature | Status | Evidence |
|---|---|---|
| Letterboxd RSS / friends / reviews / spoilers | Fully | `Kyro/Social/` |
| Multiple Letterboxd usernames per profile | Fully | `LetterboxdSocialStore.swift` |
| Letterboxd watchlist/likes (public feeds don't carry) | Missing | not supported by feeds |
| Podcasts (full: discovery, queue, downloads, speed, DSP, stats) | Fully | `Kyro/Podcasts/` (36 files), `docs/kyro-podcasts-build133.md` |
| Widgets | Fully | `Kyro/Widgets/` (3 files) |
| Siri / Shortcuts | Fully | `Siri/` (7 files), `docs/kyro-shortcuts.md` |
| Notifications | Fully | `Notifications/` (9 files) |
| Phone → Apple TV pairing sender | Fully | `Pairing/` (24 files), `FEAT-PAIR-IOS` |
| Watch Party | Fully | `WatchParty/`, `Screens/WatchParty/` |
| Settings backup/restore | Fully | `SettingsBackup*`, `FEAT-BAK-88` |
| Profiles | Fully | `Screens/Profiles/` |
| Playback diagnostics export | Fully | Build 14 |
| PiP / AirPlay | Fully | `Screens/Player/iOS/` |

## 7. Infrastructure

| Area | Status | Evidence |
|---|---|---|
| AetherEngine | Pinned `f470d8dc` + 2 patches | `iosApp/project.yml` packages, `scripts/prepare-aether-audio-engine.sh` |
| Networking core | Fully | `Networking/` (124 files) |
| API v2 | Fully | `Networking/APIv2/` |
| Keychain / token store | Fully | `TokenStore.swift` |
| Privacy manifest | Present | `PrivacyInfo.xcprivacy` |
| xcconfig / signing | Present | `Signing/*.xcconfig` |
| Host test suites | 471 test files | `iosApp/Tests/` |
