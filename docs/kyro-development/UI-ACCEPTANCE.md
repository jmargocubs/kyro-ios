# Kyro X iOS · source acceptance matrix

**Guide category follow-up, local only:** the 12/25 recording shows the Guide
filter control around 0:04 and a pushed Categories page around 0:16. The local
change replaces that push/sheet with an anchored, searchable, scrollable
dropdown over the existing Guide; category choices retain provider order and
selection stays on the same timeline. Rendered and owner verification remain
pending. No Simulator walkthrough was authorized.

**Prior Live TV follow-up, local only:** compare against the earlier owner
recording at 0:05 (Guide), 0:12 (Categories), 0:20 (populated Guide), 0:25
(Browse). Check field height and insets, active search, long channel names,
category selection, favorite swipes, Catch Up day groups and back gestures.
Verify actual guide offsets and switching latency on device.

**Build 35 visual work, published:** Settings → Visual Settings → App Appearance / App Font.
Host checks cover 5 × 17 combinations, relaunch, independent font restore and Radio isolation.
Check font previews, reset, OS font availability and large text on both device classes.
Pending: compare Cinema/Studio heading hierarchy, panels and search controls on
Home, Channels, Radio and Settings; check Mono wrapping, subtitle isolation,
scroll position and playback continuity during a live switch on phone and tablet.
These options style the existing layouts; the mockup’s navigation is not shipped.

Published Build 35: exact public Build 34 archive plus Visual Settings and Live
TV changes. The unsigned arm64 Release compiled, passed package checks and is
verified in the live catalog. The inline Guide category dropdown is a separate
local follow-up and is not in Build 35.
Private main alone does **not** contain the published provider-order or Discover work.
No Simulator or device walkthrough. Every row is pending rendered, navigation,
orientation, Dynamic Type and owner acceptance. “Host” means limited logic/source
contracts, not end-to-end testing. “Pending” is not a pass.

| Screen / destination | Design and shared components | Navigation | Type and spacing | Responsive review | Function evidence | Performance / remaining issues |
|---|---|---|---|---|---|---|
| Home / feed / rails | Cached hero, shared heading | Root → rail → detail | Two-line heading, feed gutters | Existing measured shelves | Host: root contracts | Profile backdrop and long titles |
| Sidebar / rooms / profile menu | Shared selection surface | Existing destinations | Body icons, wrapping rows | Regular sidebar retained | Host: navigation | Verify scroll and selection contrast |
| Live landing | Build 27 unchanged | Default, collapse order locked | Intentionally retained | Existing layout | 13 guard contracts | Check actual provider feed |
| Browse Channels / channel results | Shared inline search | Pinned field, Cancel retained | 48 minimum | Verify compact height | Host: Live TV subset | Time switching and keyboard dismissal |
| Categories / provider configuration | Shared search, native forms | Existing ordering controls | 44 clear control | Grid unchanged | Build 33 importer unchanged | Check provider order after refresh |
| Guide / programme sheet | Themed detail canvas; anchored category dropdown | Category choices stay on current Guide; programme sheet unchanged | Dropdown scrolls, search filters provider-order categories | Compact popover adaptation; large text pending | Host: category policy and timeline subset | Rendered review, panning and tune latency pending |
| Catch Up / archive timeline | Shared search | Directory → channel → programme | Directional disclosure | Compact keyboard pending | Host: archive playback | Verify DVR, seek and live edge |
| Sports / live / schedule | Section role, LIVE cue | Same game selection | Dynamic heading | Date collision pending | 265 ranking checks | Host benchmark only; verify feed |
| Event details / stats / news / streams | Page and action shelf | Pinned Watch, tabs retained | 48 action | 640 content limit | Matching logic unchanged | Check long team names and lineup |
| Movies / TV / library grids | MediaCard, CatalogGrid | Library → detail | Shared captions | AdaptiveColumns retained | Source only | Measure scrolling and image decode |
| Movie / series / season / episode | Shared detail heading | Existing links | Semantic type | Hero and rails retained | Source only | Check captions and resume |
| Favorites / watchlist / history | Page canvas, card family | Filters and selection retained | Card roles | Grid reused | Source only | Check empty and offline states |
| Collections / people / box sets / calendar | Existing media families | Nested links retained | See file inventory | Pending | Source only | Check deep links and titles |
| Discover / requests / request detail | RequestsSectionHeader | Build 33 sidebar route | Two lines | Rail widths retained | Source only | Server population pending |
| Radio / directory / favorites / history | Audio header and field | Browse and play retained | Shared heading | Accessible menu fallback | Host: favorites | Test live playback and artwork |
| Music / IPTV music / now playing | Shared headings, chips | Transport retained | 44 chips | Portrait and landscape pending | Source only | Check scrubbing and queue |
| Podcasts / discovery / shows / episodes | Search, header, problem state | History and show links retained | Reading hierarchy | Menu for accessibility sizes | Source only | Test long feeds and mini-player |
| Search / filters / grouped results | Shared field and chips | Focus, clear and Done retained | 44 clear | Pinned header | 31 Search/radio checks | Retest Build 33 crash path |
| Settings / appearance / account / privacy | Grouped row surface | Native disclosures | Shared inset | 760 overview retained | 26 appearance/backup checks | Check three themes, contrast |
| Settings / playback / subtitles / diagnostics | Grouped row surface | Form drill-down retained | Native form styles | Pending | Source only | Check value wrapping |
| Settings / backup / restore / migration | Grouped row surface | Confirmation flow retained | Native rows | Pending | Host: appearance restore | Do not restore production data for UI checks |
| Servers / accounts / service setup | Shared rows and Marquee | Back and sign-in retained | Dynamic headline and lead | Bounded forms | Source only | Check keyboard and errors |
| First run / profiles / PIN | Brand artwork retained | Swipe, Skip and Continue | Semantic intro type | Existing type cap | Source only | Check compact landscape overlap |
| Player / quality / tracks / subtitles | Themed settings list | Done and controls retained | Native List | Orientation contracts | Host: orientation, fake playback | No real transport, PiP or latency measurement |
| Downloads / offline / manager | Opaque swipe row retained | Pause and confirmation retained | Dynamic status text | Pending | Source only | Check truncated progress text |
| Social / Watch Party / remote | Social heading, existing control layouts | No route changes | Some fixed sizes remain | Pending | Source only | Check long participant names |
| Loading / empty / recovery | Shared state symbols and column | Existing retry callbacks | Body copy | 520 reading cap | Source only | Check large type and narrow height |

## Nested view inventory

302 Swift files, 943 view declarations. Generated by
`scripts/ci/kyro-ui-inventory.rb`. This is lexical triage, not proof that each
declaration is reachable or reviewed visually. Rows include supporting views,
and may include platform branches. A dash means no direct match, not a defect.
Counts = explicit system size / numeric padding / fixed height. Adaptive means
a local layout or scaling signal; parent layout may handle it instead.
For every entry below functionality and performance are unverified except for
the specific host checks above. Review nonzero counts for clipping on device.

| Source | Views | Shared roles | Navigation | Counts | Adaptive signal |
|---|---|---|---|---|---|
| Components/AppBrand.swift | AppWordmarkView | — | — | 0/0/0 | — |
| Components/BoxSetCardBadges.swift | BoxSetCardBadges, BoxSetCardSleeves, BoxSetCurrentFilmMarker | — | — | 3/7/0 | — |
| Components/DownloadedBadge.swift | DownloadedBadge, DownloadedBadgeOverlay | — | — | 1/1/0 | — |
| Components/EmptyStateView.swift | EmptyStateView | header, state, palette | — | 0/0/0 | — |
| Components/EpisodeThumbCard.swift | EpisodeThumbCard | palette | — | 1/0/0 | yes |
| Components/ErrorView.swift | ErrorView | header, action, state, palette | — | 0/1/0 | — |
| Components/Images/AsyncImageView.swift | AsyncImageView, ArtworkPlaceholderGlyph | palette | — | 0/0/0 | yes |
| Components/Images/DefaultArtwork.swift | DefaultArtwork | — | — | 0/0/0 | yes |
| Components/LoadingView.swift | LoadingView | canvas, state, palette | — | 0/0/0 | — |
| Components/MediaCard.swift | MediaCard, FocusableMediaCard, TVStandaloneCardFocus, TVMediaCardCaption | palette | — | 0/0/0 | — |
| Components/MediaRow.swift | MediaRow | palette | stack | 2/0/0 | — |
| Components/MediaStateMenuItems.swift | MediaStateMenuItems | — | — | 0/0/0 | — |
| Components/NotInterestedMenuButton.swift | NotInterestedMenuButton | — | — | 0/0/0 | — |
| Components/PercentField.swift | PercentField | palette | bar | 0/0/0 | — |
| Components/PosterSkeletons.swift | PosterSkeletonCard, PosterRowsSkeleton | — | — | 0/0/0 | — |
| Components/ProfileAvatarView.swift | ProfileAvatarView | palette | — | 3/0/0 | — |
| Components/ProgressBar.swift | ProgressBar | palette | — | 0/1/0 | yes |
| Components/QRCodeView.swift | QRCodeView | — | — | 0/0/0 | — |
| Components/Ratings/RatingEntryView.swift | RatingEntryView, RatingsRow, PhoneRatingsRow | — | — | 2/0/0 | yes |
| Components/Ratings/RatingStarsView.swift | RatingStarsView, RatingStarView | — | — | 0/0/0 | — |
| Components/SectionExploreAllCard.swift | SectionExploreAllCard | palette | — | 1/1/0 | — |
| Components/ServerUnreachablePill.swift | ServerUnreachablePill | palette | — | 1/2/0 | — |
| Components/SidebarToggleButton.swift | SidebarToggleButton | palette | bar | 1/0/0 | — |
| Components/SiloWordmarkView.swift | SiloWordmarkView | palette | — | 0/0/0 | — |
| Components/StartupSplashView.swift | StartupSplashView, StartupSplashCanvas | — | — | 0/0/0 | yes |
| Components/TabTopBarActions.swift | TabTopBarActions, TopBarIconButton, ProfileAvatarMenu, ProfileMenuPanel | palette | sheet, bar | 1/5/0 | yes |
| Components/ThumbhashImage.swift | ThumbhashImage | — | — | 0/0/0 | — |
| Components/UndoToast.swift | UndoToast | — | — | 1/6/0 | — |
| ContentView.swift | ContentView, MainTabView, ItemDetailSheet, ItemDetailSheetRoot | canvas, state, palette | stack, push, sheet, bar | 0/3/0 | yes |
| Control/iOS/NowPlayingShelf.swift | NowPlayingShelf | — | — | 0/0/0 | — |
| Control/iOS/SiloControlArtwork.swift | SiloControlArtworkBackground | — | — | 0/0/0 | — |
| Control/iOS/SiloControlMiniBar.swift | SiloControlMiniBar | state, palette | — | 3/3/0 | — |
| Control/iOS/SiloControlModeButton.swift | SiloControlModeButton, SiloControlEngagedMenuItems | palette | — | 1/0/0 | — |
| Control/iOS/SiloControlRemoteView.swift | SiloControlRemoteView, RemoteNowPlayingContent, RemoteOptionMenus, RemoteMoreOptionsMenu, RemoteChipLabel | state, palette | stack, sheet, bar | 13/28/0 | yes |
| Control/iOS/SiloControlTargetPickerView.swift | SiloControlTargetPickerView | state, palette | stack, bar | 0/1/0 | — |
| DesignSystem/Aurora/AuroraBackdrop.swift | AuroraBackdrop, AuroraSignalField | — | — | 0/0/1 | yes |
| DesignSystem/Aurora/AuroraStyle.swift | AuroraPrimaryBody, AuroraGhostBody | state, palette | — | 2/1/0 | — |
| DesignSystem/Aurora/AuroraTextField.swift | AuroraErrorLabel, AuroraScreen | — | — | 0/2/0 | yes |
| DesignSystem/Marquee/MarqueeBackdrop.swift | MarqueeBackdrop, BrandLightLayer, MarqueeGrain, MarqueeScrim | — | — | 0/0/0 | yes |
| DesignSystem/Marquee/MarqueeControls.swift | MarqueeButtonBody, MarqueeIconButton, MarqueeIconButtonBody, MarqueeHeadline, MarqueeErrorText, MarqueeServerMark, MarqueeServerCard, MarqueeBadge, MarqueeServerChipLabel, MarqueeProviderLabel, MarqueeNetworkSignInLabel, ProviderMark, MarqueeLabeledDivider | state, palette | — | 17/5/1 | — |
| DesignSystem/Marquee/MarqueeFields.swift | MarqueeTextField, MarqueeFieldGroup, MarqueeTVField | palette | — | 3/2/1 | — |
| DesignSystem/Marquee/MarqueeLayout.swift | MarqueeStage, MarqueeTopBar, MarqueeTVScreen, MarqueeTVCard, MarqueeTVStatusChip | canvas, state, palette | bar | 1/9/2 | yes |
| DesignSystem/PageChromeGlass.swift | PageChromeGlass, PageChromeBackingGlass, SiloSoftEdgeSurface, PageChromeStaticGlass | — | — | 0/0/0 | — |
| DesignSystem/SiloGlass.swift | KyroPopupBackground, KyroPopupConfirmation, KyroPopupOptions, KyroPopupOptionLabel | palette | — | 0/3/1 | yes |
| Downloads/DownloadActionButton.swift | DownloadActionButton | state, palette | sheet | 3/2/0 | — |
| Downloads/DownloadOptionsSheet.swift | DownloadOptionsSheet | palette | stack, bar | 3/2/0 | — |
| Downloads/DownloadUnavailableButton.swift | DownloadUnavailableButton | palette | — | 1/0/0 | — |
| Downloads/DownloadsSettingsView.swift | DownloadsSettingsView | surface, palette | bar | 0/0/0 | — |
| Downloads/DownloadsView.swift | DownloadsView | canvas, state, palette | sheet, bar | 3/17/2 | — |
| Downloads/SeriesDownloadControls.swift | SeriesDownloadButton | palette | sheet | 1/0/0 | — |
| Downloads/Views/AutoDownloadBanner.swift | AutoDownloadBanner | palette | sheet | 2/2/0 | — |
| Downloads/Views/AutoDownloadsView.swift | AutoDownloadsView, AutoDownloadRow, AutoDownloadsEntryRow | state, palette | sheet, bar | 3/9/0 | — |
| Downloads/Views/DownloadManagerRows.swift | DownloadActiveRow, DownloadSwipeRevealContainer, DownloadAttentionRow, DownloadMovieRow, DownloadSeriesRow, DownloadEpisodeRow | state, palette | — | 14/14/0 | — |
| Downloads/Views/DownloadReclaimSheet.swift | DownloadReclaimSheet | state, palette | stack, bar | 0/9/1 | — |
| Downloads/Views/DownloadsManagerComponents.swift | DownloadSectionHeader, DownloadsStorageHeader, DownloadReclaimBanner, DownloadSortControl, DownloadSelectionCircle, DownloadArtworkImage, DownloadPosterThumb | palette | — | 1/11/2 | yes |
| Downloads/Views/OfflineBrowse.swift | OfflineSeriesBrowseView, OfflineDownloadDetailView, OfflineBrowseHero | canvas, header, state, palette | bar | 11/12/3 | — |
| Downloads/Views/SeriesDownloadSheet.swift | SeriesDownloadSheet | state, palette | stack, bar | 4/24/1 | — |
| Extensions/ViewExtensions.swift | SiloPageBackdrop, SiloInputBackground, PrimaryButtonBody, SecondaryButtonBody, SiloTextFieldBody | canvas, field, action, state, palette | bar | 0/7/0 | yes |
| Kyro/Home/KyroHomeCustomizationView.swift | KyroHomeCustomizationView, KyroSportsFavoriteActions, KyroHomeFavoritePicker, KyroSportsDirectoryFilters | canvas, surface, field, state, palette | stack, push, bar | 0/0/0 | — |
| Kyro/Home/KyroHomeShelves.swift | KyroHomeShelfRow, KyroHomeChannelLogo, KyroHomeCustomizeButton, KyroHomeQuickAddCard, KyroHomeSportsCard, KyroHomeRail, KyroHomeEventPreview | palette | push, sheet | 1/4/0 | — |
| Kyro/KyroBrand.swift | KyroBackdrop, KyroWordmark, KyroHaloBloom | — | — | 0/0/0 | yes |
| Kyro/KyroCinematicSplashView.swift | KyroCinematicSplashView | — | — | 0/0/0 | yes |
| Kyro/KyroDebugLiveTVFixtureRoute.swift | KyroDebugSearchFixtureStack, KyroDebugLiveTVFixtureStack, KyroDebugUnifiedShell, KyroDebugUnifiedMediaPage | canvas, palette | stack, push, sheet, bar | 0/0/0 | — |
| Kyro/KyroDebugMediaShellRoute.swift | KyroDebugMediaShell, KyroDebugMediaHome | palette | sheet, bar | 0/4/1 | — |
| Kyro/KyroGlassSymbols.swift | KyroGlassSymbol, KyroGlassPanel, KyroGlassPlay, KyroGlassClapperboard, KyroGlassTelevision, KyroGlassLayeredCards | — | — | 2/7/0 | — |
| Kyro/KyroIntroductionView.swift | KyroIntroductionView, KyroIntroductionPageContent, KyroPageDots, KyroPrimaryButtonBackground | — | — | 0/8/4 | yes |
| Kyro/LiveTVNavigation/KyroLiveTVNavigationOverlay.swift | KyroLiveTVClassicNavigation, KyroLiveTVNavigationOverlay | canvas, palette | — | 3/2/2 | yes |
| Kyro/LiveTVNavigation/KyroLiveTVNavigationSettingsView.swift | KyroLiveTVNavigationSettingsView, KyroLiveTVDestinationsSettingsView | palette | push, bar | 0/2/0 | — |
| Kyro/Migration/KyroMigrationViews.swift | KyroMigrationView | surface | bar | 0/0/0 | — |
| Kyro/Notifications/KyroNotificationSettingsView.swift | KyroNotificationSettings, KyroNotificationAreaPage, KyroAlertToggle, KyroDeliveryTag, KyroNotificationAreaSections, KyroPodcastAlertSections, KyroPodcastShowPicker, KyroTeamPicker, KyroReminderList, KyroReminderRow, KyroQuietHoursPage, KyroNotificationManagePage, KyroNotificationDiagnosticsPage, KyroProgramReminderMenu, KyroSportsAlertMenu, KyroSportsNotifyMeButton, KyroSeriesNotifyButton, KyroStationReminderButton, KyroStationPicker, KyroStationReminderEditor, KyroStationAlertCard | canvas, surface, field, state, palette | stack, push, sheet, bar | 0/2/0 | — |
| Kyro/Podcasts/KyroHomePodcastRail.swift | KyroAudioShelfLimitsSection, KyroHomePodcastRail, KyroHomeListeningCard, KyroHomePodcastCard | state, palette | stack, sheet | 1/4/0 | — |
| Kyro/Podcasts/KyroModernPlayers.swift | KyroModernArtwork, KyroModernPrimaryButton, KyroModernIconButton, KyroModernThemePicker, KyroPodcastModernPlayer, KyroPodcastModernTimeline, KyroModernScrubber, KyroPodcastModernChapters, KyroRadioModernPlayer, KyroRadioModernInfo | state, palette | stack, push, sheet, bar | 8/11/3 | yes |
| Kyro/Podcasts/KyroPodcastAudioEffects.swift | KyroPodcastAudioEffectsButton, KyroPodcastAudioEffectsSheet, KyroPodcastAudioStatusSection, KyroPodcastSkipNoticeView | surface | stack, push, sheet, bar | 1/3/0 | — |
| Kyro/Podcasts/KyroPodcastAutomationViews.swift | KyroPodcastAutoplaySettingsView, KyroPodcastShowAutoplayOverrides, KyroPodcastRefreshStatusLine, KyroPodcastShowSettingsView, KyroPodcastCustomizeDiscover, KyroPodcastAutoplayComingUp, KyroPodcastSuggestionRow | canvas, surface, state, palette | push, bar | 0/5/0 | — |
| Kyro/Podcasts/KyroPodcastBrowser.swift | KyroAudioHeader, KyroAudioSearchField, KyroAudioProblem, KyroAudioSectionPicker, KyroPodcastBrowser, KyroPodcastSectionBar, KyroPodcastArtwork, KyroPodcastOpeningPage, KyroPodcastShowLabel, KyroPodcastShowView, KyroPodcastShowEpisodeRow, KyroPodcastDownloadRows, KyroPodcastEpisodeRow, KyroPodcastQueueView | canvas, surface, header, field, state, palette | stack, push, sheet, bar | 1/10/2 | yes |
| Kyro/Podcasts/KyroPodcastCassette.swift | KyroPodcastShowNavigationLink, KyroPodcastMiniPlayer, KyroPodcastMiniTransport, KyroPodcastCassettePlayer, KyroPodcastEpisodePanel, KyroCassetteDeck, KyroCassetteShell, KyroTapeWindow, KyroCassetteTimeline, KyroCassetteControls, KyroCassetteChapters | state, palette | stack, push, sheet, bar | 5/13/3 | yes |
| Kyro/Podcasts/KyroPodcastDiscoverHome.swift | KyroAudioShelfHeader, KyroAudioArtworkTile, KyroPodcastShowTile, KyroEpisodeMeta, KyroPodcastEpisodeCard, KyroPodcastEpisodeMenuItems, KyroPodcastDiscoverHome, KyroPodcastCategoryTile, KyroPodcastGenreDirectory, KyroPodcastFeatureCard, KyroPodcastContinueCard, KyroPodcastFullChart, KyroPodcastLibraryHome, KyroPodcastNewReleasesCount, KyroPodcastLibraryPage, KyroPodcastGridArtwork, KyroPodcastFeedEntrySheet | canvas, header, field, state, palette | push, bar | 2/64/3 | yes |
| Kyro/Podcasts/KyroPodcastDiscoverySurfaces.swift | KyroPodcastSubscribeButton, KyroPodcastRankedRow, KyroPodcastRankedColumns, KyroPodcastSubscribableTile, KyroPodcastTrendingPage, KyroPodcastNetworkBadge, KyroPodcastNetworkDirectory, KyroPodcastNetworkPage, KyroPodcastNetworkShowRow, KyroPodcastCollectionCard, KyroPodcastCollectionPage, KyroPodcastRegionPicker | canvas, state | push, bar | 2/14/0 | yes |
| Kyro/Podcasts/KyroPodcastEpisodeDetail.swift | KyroPodcastEpisodeLink, KyroPodcastPlayButton, KyroPodcastDownloadButton, KyroPodcastEpisodeDetailPage, KyroPodcastEpisodeMoreItems | canvas | push, bar | 2/6/0 | — |
| Kyro/Podcasts/KyroPodcastEpisodeStatus.swift | KyroPodcastStatusBadge, KyroPodcastStatusProgress | state | — | 0/1/0 | yes |
| Kyro/Podcasts/KyroPodcastHistory.swift | KyroPodcastHistoryContent, KyroPodcastHistoryRow | field, state | — | 0/2/0 | yes |
| Kyro/Podcasts/KyroPodcastLibraryShelves.swift | KyroPodcastLibraryPersonalSections, KyroPodcastMostListenedGrid, KyroPodcastRecentShowCell, KyroPodcastContinueListeningShelf, KyroPodcastResumeTile, KyroPodcastLibraryLayoutSettingsSection, KyroPodcastShowTabBar, KyroPodcastEpisodeThumbnail | surface | push | 0/7/2 | — |
| Kyro/Podcasts/KyroPodcastListening.swift | KyroPodcastQueueMenuItems, KyroPodcastUpNextHome, KyroPodcastNowPlayingCard, KyroPodcastNowPlayingProgress, KyroPodcastUpNextRow, KyroPodcastPlaylistsHome, KyroPodcastPlaylistRow, KyroPodcastPlaylistOrder, KyroPodcastPlaylistPage, KyroPodcastPlaylistActions, KyroPodcastManualPlaylist, KyroPodcastSmartPlaylist, KyroPodcastPlaylistShows, KyroPodcastFilterPage | canvas, state | stack, push, sheet, bar | 1/21/0 | yes |
| Kyro/Podcasts/KyroPodcastListeningStatus.swift | KyroPodcastListeningStatusMenu, KyroPodcastMarkBeforeDateSheet, KyroPodcastSelectionBar, KyroPodcastSelectableEpisodeRow, KyroPodcastCatchUpAllRow | — | stack, sheet, bar | 0/2/0 | — |
| Kyro/Podcasts/KyroPodcastSettingsHub.swift | KyroPodcastSettings, KyroPodcastSettingsPage, KyroPodcastPlaybackSettingsSections, KyroPodcastAudioEffectsSections, KyroPodcastSkippingSettingsSections, KyroPodcastSubscriptionSettingsSections, KyroPodcastDownloadSettingsSections, KyroPodcastAppearanceSettingsSections, KyroPodcastNotificationSettingsSections, KyroPodcastShowPreferencesList, KyroPodcastImportExportSections | canvas, surface, field, palette | push, bar | 0/0/0 | — |
| Kyro/Podcasts/KyroPodcastStatisticsView.swift | KyroPodcastStatisticsContent, KyroPodcastStatisticsReport, KyroPodcastActivityChart, KyroPodcastActivityHeatmap, KyroPodcastStatisticsRanks, KyroPodcastStatisticsSettingsSection | surface, state | bar | 0/4/2 | yes |
| Kyro/Radio/KyroIPTVMusic.swift | KyroRadioSourceArtwork, KyroRadioSourcesShelf, KyroIPTVMusicCollectionPage, KyroIPTVChannelActions, KyroIPTVSearchResults, KyroIPTVHistoryRow, KyroRadioProgrammeSection, KyroIPTVNowPlayingExtras, KyroIPTVMusicSourcesSettings, KyroIPTVAssignmentPicker, KyroIPTVCategoryAssignment, KyroIPTVChannelCorrections | canvas, surface, header, field, state, palette | push, bar | 2/6/0 | — |
| Kyro/Radio/KyroMusicSourceArtwork.swift | KyroMusicSourceCover | palette | — | 1/0/0 | — |
| Kyro/Radio/KyroRadioCollectionsViews.swift | KyroRadioAddToCollectionMenu, KyroRadioCollectionArtwork, KyroRadioCollectionsShelf, KyroRadioCollectionsPage, KyroRadioCollectionPage, KyroRadioCollectionMemberRow, KyroRadioCollectionAddStationsSheet, KyroRadioNowPlayingCollections, KyroRadioOrganizationSettingsSection | canvas, field, state, palette | stack, push, sheet, bar | 0/2/0 | — |
| Kyro/Radio/KyroRadioCustomSourceViews.swift | KyroRadioCustomSourceSettings, KyroRadioCustomSourceEditor, KyroRadioCustomSearchResults, KyroRadioCustomGenreResults, KyroRadioCustomSourcePage | canvas, surface, field, state, palette | stack, sheet, bar | 0/2/0 | — |
| Kyro/Radio/KyroRadioDetailLayout.swift | KyroRadioArtworkGrid | — | — | 0/1/0 | yes |
| Kyro/Radio/KyroRadioDiscoverShelves.swift | KyroRadioDiscoverShelves, KyroRadioStationShelf, KyroRadioStationTile, KyroRadioDirectoryPage, KyroRadioDirectoryRows | canvas, state | bar | 0/8/0 | — |
| Kyro/Radio/KyroRadioEffectsViews.swift | KyroRadioEffectsSheet, KyroRadioEffectsStatusRow, KyroRadioEQEditor, KyroRadioEQBandRow, KyroRadioEQCurve, KyroRadioAudioEffectsSettingsPage, KyroRadioLibraryLayoutSettingsSection | canvas, surface, palette | stack, bar | 0/0/1 | — |
| Kyro/Radio/KyroRadioGenreViews.swift | KyroRadioGenreChips, KyroRadioGenrePage | canvas, surface, state, palette | bar | 0/3/0 | — |
| Kyro/Radio/KyroRadioLibraryHome.swift | KyroRadioLibraryPersonalSections, KyroRadioRecentStationsGrid, KyroRadioRecentCell, KyroRadioFavoriteStationsShelf, KyroRadioRecentSongsPreview, KyroRadioSongRow, KyroRadioRecentSongsPage, KyroRadioFavoriteStationsPage, KyroRadioLibraryDestinations | canvas, field, state, palette | bar | 0/9/0 | — |
| Kyro/Radio/KyroRadioPersonalizedViews.swift | KyroRadioPersonalizedDiscover, KyroRadioFavoriteGenreShelf, KyroRadioLibraryPersonalization, KyroRadioDiscoverSettingsSection, KyroRadioDiscoverLayoutPage | canvas, surface | push, bar | 0/3/2 | — |
| Kyro/Radio/KyroRadioPlayerActions.swift | KyroRadioStepButton, KyroRadioPlayerActionBar, KyroRadioSleepMenuItems, KyroRadioSwitcherSheet, KyroRadioStationInfoSheet | palette | stack, sheet, bar | 1/0/0 | — |
| Kyro/Radio/KyroRadioSourceBrand.swift | KyroRadioSourceCover, KyroRadioSourceBadge | palette | — | 2/3/0 | — |
| Kyro/Radio/KyroRadioStatisticsView.swift | KyroRadioStatisticsView, KyroRadioStatisticsReportView, KyroRadioActivityChart, KyroRadioActivityCalendar, KyroRadioRankCard, KyroRadioStatisticsCard, KyroRadioStatisticsSettingsSection | canvas, surface, state, palette | push, bar | 0/2/1 | — |
| Kyro/Radio/KyroRadioTurntable.swift | KyroTonearm, KyroTurntableDeck, KyroRadioNowPlayingView, KyroRadioTrackContext, KyroRadioStationPanel, KyroAudioThemeMenu, KyroAudioThemePreview, KyroAudioThemeSection, KyroRadioPlayerAppearanceSection | state | — | 4/17/2 | yes |
| Kyro/Radio/KyroRadioViews.swift | KyroRadioView, KyroRadioPageNowPlayingBar, KyroRadioDiscoverContent, KyroRadioFiltersView, KyroRadioRegionPickers, KyroRadioLibraryContent, KyroRadioFavoritesList, KyroRadioHistoryContent, KyroRadioStationRow, KyroRadioArtwork, KyroRadioMiniPlayerView, KyroRadioTransportButton, KyroRadioSettingsRow, KyroRadioSettingsView, KyroRadioSettingsForm, KyroHomeRadioPlayBadge, KyroHomeRadioRail | canvas, surface, header, field, state, palette | stack, push, sheet, bar | 0/7/0 | yes |
| Kyro/Rooms/KyroDesign.swift | KyroListChip, KyroCardSurface | surface, action, palette | — | 0/2/0 | — |
| Kyro/Rooms/KyroRoomsSearch.swift | KyroRoomsSearchFilters, KyroRoomsSearchSection, KyroRoomsSearchPodcastRow, KyroRoomsSearchRow | action, state, palette | stack, sheet, bar | 0/0/0 | — |
| Kyro/Rooms/KyroRoomsSettings.swift | KyroRoomsSettingsRow, KyroRoomsSettingsView | palette | push, bar | 0/0/0 | — |
| Kyro/Rooms/KyroRoomsShell.swift | KyroRoomTabBar, KyroRoomPages, KyroRoomPageScrollClaim, KyroRoomSectionSwitcher | palette | — | 1/1/0 | yes |
| Kyro/Rooms/KyroWatchLanding.swift | KyroWatchLanding, KyroLibraryCard | surface, header, action, palette | — | 0/1/0 | — |
| Kyro/Settings/KyroLiveTVSettings.swift | KyroLiveTVSettingsRow, KyroLiveTVSettingsSection | — | push | 0/0/0 | — |
| Kyro/Settings/KyroNavigationSettings.swift | KyroNavigationSettingsRow, KyroNavigationSettingsSection, KyroNavigationSettingsView | — | push, bar | 0/0/0 | — |
| Kyro/Settings/KyroPlaybackStartOrientationSection.swift | KyroPlaybackStartOrientationSection | surface, palette | — | 0/0/0 | — |
| Kyro/Shell/KyroAppHeader.swift | KyroAppHeader | — | bar | 0/4/0 | — |
| Kyro/Shell/KyroMoreMenu.swift | KyroMoreMenuButton | palette | — | 1/0/0 | — |
| Kyro/Shell/KyroPageMenu.swift | KyroPageMenuButton, KyroOpenSidebarMenuItem | palette | — | 1/0/0 | — |
| Kyro/Shell/KyroSidebarNavigator.swift | KyroSidebarMenuButton | palette | — | 1/0/0 | — |
| Kyro/Shell/KyroSidebarView.swift | KyroSidebarOverlay, KyroSidebarPanel, KyroSidebarEditor | surface, palette | stack, sheet, bar | 1/13/1 | yes |
| Kyro/Shell/KyroUnifiedNavigation.swift | KyroUnifiedNavigationTestSection | palette | sheet | 0/0/0 | — |
| Kyro/Social/LetterboxdSocialView.swift | LetterboxdSocialView, LetterboxdShelf, LetterboxdIntegrationSettings, LetterboxdActivityCard, LetterboxdEntryByline, LetterboxdEntryView, LetterboxdPoster, LetterboxdCardSurface, LetterboxdMemberAvatar, LetterboxdBrandLink, LetterboxdReviewBody, LetterboxdMovieReviews | canvas, surface, header, action, state, palette | stack, sheet, bar | 0/6/0 | yes |
| Kyro/Sports/Diagnostics/KyroSportsMatchReportSection.swift | KyroSportsMatchReportSlot, KyroSportsMatchReportSection | state, palette | — | 0/0/0 | — |
| Kyro/Sports/KyroSportsEventPreview.swift | KyroSportsEventPreview, KyroSportsUpcomingStreamsSheet | canvas, surface, state, palette | stack, sheet, bar | 0/10/0 | — |
| Kyro/Sports/KyroSportsExtendedScheduleSection.swift | KyroSportsExtendedScheduleSection | state | — | 0/1/0 | — |
| Kyro/Sports/KyroSportsHubView.swift | KyroRootPageView, KyroTabRootContainer, KyroSportsHubView, KyroSportsTennisMatchRow, KyroSportsTennisSetRows, KyroSportsPlayerFlag, KyroSportsStreamMatchSheet, KyroSportsScheduleHeader, KyroSportsSportMenu, KyroSportsWatchFooter, KyroSportsEventStatus, KyroSportsLiveBadge, KyroSportsDateStrip, KyroSportsSportHeader, KyroSportsSectionHeader, KyroSportsGameRow, KyroSportsScoreboardRows, KyroSportsTeamLogo, KyroSportsStatusPill, KyroLiveDot, KyroSportsLoadingState, KyroSportsMessageState, KyroSportsDashboardEmptyStateView, KyroSportsRefreshBanner, KyroSportsCardFill | canvas, header, state, palette | stack, sheet, bar | 2/38/1 | yes |
| Kyro/Sports/KyroSportsPregameViews.swift | KyroSportsPregameCardTitle, KyroSportsOutcomeBadge, KyroSportsPregameGameSections, KyroSportsPregameStatsSections, KyroTennisPregameSummary | palette | — | 0/0/0 | — |
| Kyro/Sports/KyroSportsSettingsView.swift | KyroSportsSettingsView | canvas, palette | stack, push, bar | 0/0/0 | — |
| Kyro/Sports/KyroSportsWatchingContent.swift | KyroSportsWatchingTabBar, KyroSportsWatchingContent, KyroSportsBoxScoreTable, KyroSportsLineScoreTable, KyroSportsStatComparisonHeader, KyroSportsStatComparisonRow, KyroSportsStatShareBar, KyroSportsNewsRow | state, palette | — | 1/15/2 | yes |
| Kyro/Sports/KyroTennisMatchContext.swift | KyroSportsSupplementalStatisticsView, KyroTennisPlayerInfoCard, KyroSportsSourceNote | palette | — | 0/4/0 | — |
| Kyro/Sports/LiveNow/KyroSportsLiveNowSection.swift | KyroSportsLiveNowSection, KyroSportsLiveNowCard, KyroSportsLiveNowEmptyState | state, palette | — | 1/3/0 | yes |
| Kyro/Sports/Playback/KyroSportsInlinePlayer.swift | KyroSportsInlinePlayer | state, palette | sheet | 0/4/0 | yes |
| Kyro/Sports/Playback/KyroSportsOtherStreamsSheet.swift | KyroSportsOtherStreamsSheet, KyroSportsAdvisoryFeedSection, KyroSportsStreamEventHeader | palette | stack, bar | 0/2/0 | — |
| Kyro/Sports/Playback/KyroSportsPlayerScoreboard.swift | KyroSportsPlayerScoreboard, KyroSportsPlayerGamePanel | — | — | 1/3/0 | — |
| Kyro/Sports/Playback/KyroSportsStreamRow.swift | KyroSportsStreamRow, KyroSportsStreamStatusLabel, KyroSportsStreamSectionsView, KyroSportsChannelLogo | state, palette | — | 4/4/0 | — |
| Kyro/Widgets/KyroWidgetSettingsView.swift | KyroWidgetSettings | canvas, surface, palette | bar | 0/0/0 | — |
| KyroTheme/KyroTheme.swift | KyroSignatureBackdrop, KyroControlSurface, KyroAppAppearancePicker, KyroSettingsRowSurface | surface, header, field, action, state, palette | — | 0/0/0 | — |
| LiveTV/Archive/LiveTVCatchUpBrowser.swift | LiveTVCatchUpBrowser, LiveTVCatchUpProgrammes | canvas, field, state, palette | bar | 0/2/0 | — |
| LiveTV/Guide/LiveTVCategoryBrowser.swift | LiveTVNavigationDiagnosticsView, LiveTVCategoryBrowserPage, LiveTVCategoryTileArtwork, LiveTVManageCategoriesView, LiveTVCategoryRowLabel | canvas, header, state, palette | stack, sheet, bar | 0/10/0 | yes |
| LiveTV/Guide/LiveTVGuideCategoryDropdown.swift | LiveTVGuideCategoryDropdown | state, palette | — | 0/5/0 | — |
| LiveTV/Guide/LiveTVGuideView.swift | LiveTVGuideView, LiveTVGuideCatchUpBadge, LiveTVGuideTimeHeader, LiveTVEmbeddedGuideListRow, LiveTVGuideRow, LiveTVGuideProgramCell, LiveTVGuideProgressMeter, LiveTVProgramDetailView | canvas, state, palette | stack, sheet, bar | 3/34/3 | yes |
| LiveTV/Home/LiveTVBrandColor.swift | LiveTVLogoTraitsReader, LiveTVBrandSurface, LiveTVLogoMark | — | — | 0/2/0 | — |
| LiveTV/Home/LiveTVCompactHome.swift | LiveTVCompactHome | state, palette | stack, sheet | 0/8/0 | — |
| LiveTV/Home/LiveTVHomeContent.swift | LiveTVHomeContent, LiveTVBrandWordmark, LiveTVHomeSectionHeader, LiveTVHomeRail, LiveTVHeroCarousel, LiveTVChannelInfoSheet, LiveTVHeroCard, LiveTVHeroStage, LiveTVHomeQuickAccess, LiveTVHeroWelcomeCard, LiveTVCardBackdrop, LiveTVContinueCard, LiveTVLineupTile, LiveTVLineupEmptyCard, LiveTVUpNextRail, LiveTVUpNextCard, LiveTVCategoryTile, LiveTVLiveBadge, LiveTVProgramProgress, LiveTVHomeStatusCard, LiveTVHomeBackground | canvas, header, state, palette | stack, sheet, bar | 5/35/3 | yes |
| LiveTV/KyroPerformanceDiagnostics.swift | KyroPerformanceOverlay | — | — | 2/4/0 | — |
| LiveTV/LiveTVBrowseModel.swift | LiveTVRouteDestination, LiveTVHomeCategoriesScreen, LiveTVChannelBrowserScreen, LiveTVSettingsSheet | canvas, field, state, palette | stack, push, sheet, bar | 2/0/1 | yes |
| LiveTV/LiveTVFullScreenChrome.swift | LiveTVPlayerCircle, LiveTVPlayerLiveBadge, LiveTVPlayerActionPill, LiveTVPlayerTextAction, LiveTVPlayerLiveControl, LiveTVFullScreenChrome, LiveTVPlayerProgrammeBlock, LiveTVProgrammeProgressBar | — | — | 3/11/3 | yes |
| LiveTV/LiveTVInlinePlayerChrome.swift | LiveTVArchiveSkipButton, LiveTVInlineIconButton, LiveTVInlineControlsOverlay, LiveTVInlineStatusOverlay, LiveTVInlinePillButton | state, palette | — | 0/7/0 | — |
| LiveTV/LiveTVPlayerView.swift | LiveTVPlayerView, LiveTVSubtitleLayer, LiveTVChannelPickerView, LiveTVAudioArtwork, LiveTVBasicControlsButton, LiveTVBasicControlsSheet, LiveTVTrackRow | field, state | stack, sheet, bar | 0/9/1 | — |
| LiveTV/LiveTVProgrammePanel.swift | LiveTVProgrammeStrip | state | — | 0/5/0 | — |
| LiveTV/LiveTVQualitySelector.swift | LiveTVQualityMenuButton, LiveTVQualityPopover | — | sheet | 0/9/1 | — |
| LiveTV/LiveTVViews.swift | LiveTVGuideChrome, LiveTVChannelSearchField, LiveTVView, LiveTVChannelLogo, LiveTVSettingsView | canvas, field, state, palette | push, sheet, bar | 0/2/0 | — |
| LiveTV/LiveTVWatchStatsView.swift | LiveTVWatchStatsView, LiveTVStreamStatsSheet, LiveTVQualityBadgeRow | palette | stack, bar | 0/10/0 | — |
| LiveTV/LiveTVWatchView.swift | LiveTVWatchView, LiveTVWatchGuideTab, LiveTVWatchNowPlayingRow, LiveTVWatchProgrammesPane, LiveTVWatchTimelineRow, LiveTVWatchLiveProgress, LiveTVWatchArchiveChrome, LiveTVWatchArchiveRowProgress, LiveTVTimelineBar | canvas, state, palette | stack, sheet | 0/29/4 | yes |
| Navigation/SiloTabBar.swift | SiloTabBar | — | — | 0/0/0 | — |
| Navigation/StatusColumnBar.swift | StatusColumnBar | palette | bar | 1/2/0 | — |
| Overlays/CardOverlays.swift | CardOverlays, BadgeStack, BottomRows, BandMarks, OverlayBadgeView | — | — | 1/10/0 | yes |
| Overlays/CardWatchStatus.swift | CardWatchStatus | — | — | 1/1/0 | yes |
| Overlays/OverlayIcon.swift | OverlayIcon | — | — | 2/0/0 | — |
| Pairing/Approver/SignInTVView.swift | SignInTVView, DeviceLinkApprovalView | state, palette | stack, bar | 2/6/0 | — |
| Pairing/Approver/TVApprovalCard.swift | TVApprovalCard | state, palette | — | 1/5/0 | — |
| Pairing/Companion/CompanionPairingCard.swift | CompanionPairingCard | state, palette | — | 6/40/0 | yes |
| Pairing/LiveTV/iOS/KyroSendToAppleTVView.swift | KyroSendToAppleTVRow, KyroSendToAppleTVView | state | stack, bar | 0/0/0 | — |
| Screens/Accounts/ChangeAccountView.swift | ChangeAccountView, ChangeAccountServerHeader, ChangeAccountRowLabel, ChangeAccountActionLabel | surface, state, palette | bar | 0/0/0 | yes |
| Screens/Audio/AudioChaptersSheet.swift | AudioChaptersSheet | palette | stack, bar | 0/0/0 | — |
| Screens/Audio/AudioCoverArtView.swift | AudioCoverArtView | — | — | 0/0/0 | — |
| Screens/Audio/AudioFullPlayerView.swift | AudioFullPlayerView, PortraitPlayerLayout, AudioOptionChip, TVPlayerLayout, AudioScrubberSection, AudioTransportControls | surface, state, palette | sheet | 1/12/1 | yes |
| Screens/Audio/AudioMiniPlayerView.swift | AudioMiniPlayerView, AudioMiniProgressLine | — | — | 0/5/1 | — |
| Screens/Audio/AudioPlayerBackground.swift | AudioPlayerBackground | — | — | 0/0/0 | — |
| Screens/Auth/DiscoveredServerList.swift | DiscoveredServerList, ConnectingSpinner, ServerPickerList, ServerPickerRow | state, palette | — | 6/5/1 | — |
| Screens/Auth/ForgotPasswordView.swift | ForgotPasswordView | canvas, palette | bar | 1/7/0 | — |
| Screens/Auth/LoginView.swift | LoginView, SkeletonCapsule | canvas, palette | push, bar | 3/14/0 | yes |
| Screens/Auth/PasswordChangeView.swift | PasswordChangeView | canvas, palette | — | 1/11/0 | — |
| Screens/Auth/ProviderIconView.swift | ProviderIconView | — | — | 0/0/0 | — |
| Screens/Auth/RestoredServerRecoveryView.swift | RestoredServerRecoveryView | canvas, palette | bar | 1/7/0 | — |
| Screens/Auth/ServerNeedsSetupView.swift | ServerNeedsSetupView | canvas | bar | 0/5/0 | — |
| Screens/Auth/ServerSetupView.swift | ServerSetupView | canvas, palette | bar | 5/16/1 | — |
| Screens/BoxSets/BoxSetDetailView.swift | BoxSetDetailView | canvas, header, state | bar | 0/2/0 | — |
| Screens/Browse/BrowseLetterIndex.swift | BrowseLetterIndex | palette | — | 2/1/0 | yes |
| Screens/Browse/BrowseView.swift | BrowseView, LibraryPageTabSelector, LibraryRecommendedView, BrowseControlBarLayout | canvas, action, state, palette | sheet, bar | 3/10/0 | yes |
| Screens/Browse/CatalogGrid.swift | CatalogGrid, CatalogGridCard | state, palette | — | 0/0/0 | yes |
| Screens/Browse/FilterView.swift | FilterView, FacetValuePicker | field, palette | stack, push, bar | 0/3/0 | — |
| Screens/Browse/LibrariesTabView.swift | LibraryVideoScopePicker, LibrariesTabView, LibrariesTopBar, LibrarySelectorButton, LibraryPickerSheet, LibraryPickerRow | canvas, state, palette | stack, sheet, bar | 3/3/0 | yes |
| Screens/Calendar/CalendarDayShelf.swift | CalendarDayShelf | palette | — | 0/0/0 | — |
| Screens/Calendar/CalendarEventCard.swift | CalendarEventCard, CalendarBadgePill, CalendarCardCaption, FocusableCalendarCard | palette | — | 3/0/0 | — |
| Screens/Calendar/CalendarFilterBar.swift | CalendarFilterBar | palette | — | 0/0/0 | — |
| Screens/Calendar/CalendarView.swift | CalendarView | canvas, action, state, palette | — | 3/3/1 | — |
| Screens/Calendar/CalendarWeekStrip.swift | CalendarWeekStrip, CalendarRichDayCell, CalendarDayButton | palette | — | 4/1/2 | — |
| Screens/Collections/CollectionDetailView.swift | CollectionDetailView | canvas, state | bar | 0/0/0 | — |
| Screens/Collections/CollectionsView.swift | CollectionsView, GroupActionSheet, LibraryCollectionsView, LibraryCollectionCard, LibraryCollectionDetailView | canvas, action, state, palette | stack, push, sheet, bar | 1/5/0 | yes |
| Screens/Detail/AudiobookDetailContent.swift | AudiobookDetailContent, AudiobookPrimaryButton | header, palette | — | 9/3/2 | — |
| Screens/Detail/DescriptionTranslationView.swift | DescriptionTranslationView | — | — | 0/0/0 | — |
| Screens/Detail/ItemDetailView.swift | ItemDetailView, PhoneDetailTopChrome, PhoneDetailTopGlass, PhoneDetailStaticSoftEdge, PhoneDetailScrollTitle, PhoneDetailStaticControlGlass, ItemDetailPhoneContent | canvas, state | sheet, bar | 4/4/0 | yes |
| Screens/Detail/MachineTranslatedLabel.swift | MachineTranslatedLabel, DescriptionTranslationStatusLabel | palette | — | 0/0/0 | — |
| Screens/Detail/MovieDetailContent.swift | MovieDetailContent | header | — | 0/0/0 | — |
| Screens/Detail/Phone/PhoneBoxSetRow.swift | PhoneBoxSetRow | header | — | 0/1/0 | — |
| Screens/Detail/Phone/PhoneCastRail.swift | PhoneCastRail, PhoneCastCard | palette | — | 1/1/0 | yes |
| Screens/Detail/Phone/PhoneDetailActionRow.swift | PhoneLabeledAction, PhoneLabeledMenu, PhoneLabeledActionRow | palette | — | 2/0/1 | — |
| Screens/Detail/Phone/PhoneDetailActions.swift | PhoneVideoPlayButton, PhonePrimaryPillButton | palette | — | 0/3/0 | yes |
| Screens/Detail/Phone/PhoneDetailFactsSection.swift | PhoneDetailFactsSection, PhoneDetailFactList | palette | — | 0/1/1 | yes |
| Screens/Detail/Phone/PhoneDetailHero.swift | PhoneDetailPageSurface, PhoneDetailPageBackdrop, PhoneDetailGrainOverlay, PhoneDetailParallaxArtwork, PhoneDetailHero, PhoneDetailOverview, PhoneDetailCoverArtwork, PhoneHeroTitle | palette | — | 0/13/0 | yes |
| Screens/Detail/Phone/PhoneDetailPageLayout.swift | PhoneDetailPageLayout, PhoneDetailPage, PhoneDetailSplitPage, SplitPageArtwork, PhoneDetailBelowFold | — | — | 0/4/1 | yes |
| Screens/Detail/Phone/PhoneEpisodeCarousel.swift | PhoneEpisodeCarousel | — | — | 0/1/0 | — |
| Screens/Detail/Phone/PhoneEpisodeRail.swift | PhoneEpisodeRail, PhoneEpisodeCard | palette | — | 2/5/0 | yes |
| Screens/Detail/Phone/PhoneEpisodeRailSkeleton.swift | PhoneEpisodeRailSkeleton | — | — | 0/1/0 | — |
| Screens/Detail/Phone/PhoneMediaInfoSection.swift | PhoneMediaInfoSection | header, palette | — | 0/1/0 | — |
| Screens/Detail/Phone/PhonePlaybackSelectorRow.swift | PhonePlaybackSelectorSkeleton, PhonePlaybackSelectorRow, PhonePlaybackSelectorOptions, Row | palette | sheet | 0/5/2 | yes |
| Screens/Detail/Phone/PhoneRatingLine.swift | PhoneRatingLine, PhoneRatingChip, PhoneRatingRow, PhoneRatingTrack | palette | — | 1/4/0 | yes |
| Screens/Detail/Phone/PhoneSeasonChips.swift | PhoneSeasonChips | palette | — | 0/5/0 | — |
| Screens/Detail/Phone/PhoneSectionHeader.swift | PhoneSectionHeader | header, palette | — | 0/0/0 | yes |
| Screens/Detail/Phone/PhoneSimilarRail.swift | PhoneSimilarRail, PhonePosterRail, PhonePosterRailCards, PhonePosterCard | header, palette | — | 0/2/0 | — |
| Screens/Detail/Phone/PhoneTrailerStatusPill.swift | PhoneTrailerStatusPill | state, palette | — | 0/2/0 | yes |
| Screens/Detail/Phone/PhoneTrailersRail.swift | PhoneTrailersRail, PhoneTrailersSection, PhoneTrailerCard | header, palette | — | 1/1/0 | yes |
| Screens/Detail/SeriesDetailContent.swift | SeriesDetailContent | header | — | 0/1/0 | — |
| Screens/Detail/SeriesDetailResolutionView.swift | SeriesDetailResolutionView | state | — | 0/0/0 | — |
| Screens/Home/Feed/HomeCollectionsRow.swift | HomeCollectionsRow | header | push | 0/0/0 | — |
| Screens/Home/Feed/HomeFeedKit.swift | HomeCardTap, HomeWatchedCheck, HomePosterCard, HomeStillCard, HomeSectionHeader | header, palette | — | 1/1/0 | yes |
| Screens/Home/Feed/HomeFeedRow.swift | HomeFeedRow | header | — | 0/0/0 | — |
| Screens/Home/HomeView.swift | HomeView | canvas, state | stack, sheet, bar | 0/4/1 | yes |
| Screens/Home/SectionRow.swift | SectionRow | — | — | 0/0/0 | — |
| Screens/Onboarding/OnboardingTourView.swift | OnboardingTourView | state | — | 1/10/0 | — |
| Screens/People/PersonDetailView.swift | PersonDetailView, TVPersonDetailContent, PhonePersonDetailContent, PersonBiography, PersonPortrait, PersonMetadataRefreshIndicator, PersonFilterBar, PersonFilterButton | canvas, state, palette | — | 3/9/0 | — |
| Screens/Personal/FavoritesView.swift | IOSPersonalMediaSectionPicker, IOSPersonalMediaPosterLayout, FavoritesView, FavoriteSectionPillBody | canvas, state, palette | — | 5/3/0 | yes |
| Screens/Personal/HistoryView.swift | HistoryView | canvas, state, palette | bar | 0/0/0 | — |
| Screens/Personal/WatchlistView.swift | WatchlistView | canvas, state, palette | — | 1/0/0 | yes |
| Screens/Player/AetherSubtitleOverlay.swift | AetherSubtitleOverlay | — | — | 0/1/0 | yes |
| Screens/Player/IntroSkipPillProgress.swift | PlayerPillProgress, PlayerPillCountdownTrack | — | — | 0/0/0 | yes |
| Screens/Player/PlaybackStatsPanel.swift | PlaybackStatsPanel | — | — | 1/0/1 | — |
| Screens/Player/PlayerLoadingSpinner.swift | PlayerLoadingSpinner | state | — | 0/0/0 | — |
| Screens/Player/PlayerMarkerBands.swift | PlayerMarkerBands | — | — | 0/0/0 | — |
| Screens/Player/PlayerNoticeOverlay.swift | PlayerNoticeOverlay, PlayerNoticeCardHeader, PlayerBufferingPillCard | palette | — | 0/0/0 | yes |
| Screens/Player/PlayerSurfaceLayout.swift | PlayerSurfaceLayout, PlayerNextUpMobileLayout | — | — | 0/2/0 | yes |
| Screens/Player/PlayerView.swift | PlayerView, PlayerSubtitleLayer, PlayerNextUpScreen, AutoPlayToggleButtonBody, CountdownRing | action, state | sheet | 24/9/0 | yes |
| Screens/Player/Sheets/PlayerSettingsSheet.swift | RangeSpinner, PlayerSettingsSheet | canvas, state | stack, push, bar | 0/0/0 | — |
| Screens/Player/Sheets/SubtitleSearchMenu.swift | SubtitleSearchMenu | state | stack, bar | 19/16/0 | — |
| Screens/Player/Sheets/SubtitleTranslateMenu.swift | SubtitleTranslateMenu, TVLanguageRow, MenuRow | state | stack, bar | 7/9/0 | — |
| Screens/Player/Sheets/TrackSelectionSheet.swift | TrackSelectionSheet, TrackSelectionRow | — | stack, sheet, bar | 1/3/0 | — |
| Screens/Player/Subtitles/ASSSubtitleLayer.swift | ASSSubtitleLayer | — | — | 0/1/0 | — |
| Screens/Player/Subtitles/SubtitleAppearancePreview.swift | SubtitleAppearancePreview | — | — | 0/6/0 | — |
| Screens/Player/Subtitles/SubtitleSyncIndicator.swift | SubtitleSyncIndicator, SubtitleSyncProgressBar | state, palette | — | 0/0/0 | — |
| Screens/Player/iOS/MobileBufferingQualityPill.swift | MobileBufferingQualityPill | — | — | 1/1/0 | — |
| Screens/Player/iOS/MobilePlaybackStatsOverlay.swift | MobilePlaybackStatsOverlay | — | — | 1/3/0 | — |
| Screens/Player/iOS/MobilePlayerControls.swift | MobilePlayerControls, MobilePlayerTimeline, MobileChapterMenuItems | state | sheet | 24/14/2 | yes |
| Screens/Player/iOS/MobilePlayerGestureLayer.swift | MobilePlayerGestureLayer | — | — | 8/6/0 | yes |
| Screens/Player/iOS/PlayerCinematicLoadingView.swift | PlayerCinematicLoadingView | state, palette | — | 1/4/0 | yes |
| Screens/Profiles/AddProfileFromMenu.swift | AddProfileFromMenuView | — | sheet | 0/0/0 | — |
| Screens/Profiles/CreateProfileView.swift | CreateProfileView, StyleChip, PresetCell, ProfileSwitchRow | canvas, action, state, palette | stack, bar | 14/16/0 | — |
| Screens/Profiles/DiceBearAvatarImage.swift | DiceBearAvatarImage | — | — | 1/0/0 | — |
| Screens/Profiles/PINEntryView.swift | PINEntryView, NumberPadButton, NumberPadButtonBody | state, palette | — | 7/13/0 | yes |
| Screens/Profiles/ProfileSelectionView.swift | ProfileSelectionView | state, palette | sheet, bar | 2/8/0 | yes |
| Screens/Profiles/ProfileTile.swift | ProfileTile, AddProfileTile | palette | — | 8/4/0 | — |
| Screens/Recommendations/RecommendationsView.swift | RecommendationsView, SavedShortcutsRow, SavedShortcutButtonBody | canvas, state, palette | bar | 2/1/1 | — |
| Screens/Requests/Components/RequestCardRail.swift | RequestCardRail, RequestsSectionHeader | header, palette | — | 4/0/0 | — |
| Screens/Requests/Components/RequestMediaCard.swift | RequestMediaCard | palette | — | 0/1/0 | — |
| Screens/Requests/Components/RequestPosterGrid.swift | RequestPosterGrid | — | — | 0/0/0 | yes |
| Screens/Requests/Components/RequestStatusViews.swift | RequestStageTrack, RequestStatusLabel, RequestPosterBadge | palette | — | 1/0/0 | — |
| Screens/Requests/Components/RequestsLoadingSkeleton.swift | RequestRailSkeleton, MyRequestsSkeleton, RequestDetailSkeleton | header, state | — | 0/9/0 | — |
| Screens/Requests/Detail/RequestDetailView.swift | RequestDetailView, RequestStatusCard, RequestStepTrackWithLabels | canvas, header, state, palette | bar | 6/6/0 | — |
| Screens/Requests/Discover/KyroDiscoverView.swift | KyroDiscoverView | canvas, header, state | bar | 0/2/0 | — |
| Screens/Requests/Discover/RequestDiscoverRowView.swift | RequestDiscoverRowView, PhoneRequestDiscoverRowView | canvas, state | bar | 0/3/0 | — |
| Screens/Requests/Hub/RequestsHubView.swift | RequestsHubView, PhoneRequestsHubView | canvas, header, field, state, palette | bar | 0/5/0 | — |
| Screens/Requests/MyRequests/MyRequestsView.swift | MyRequestsView, PhoneMyRequestsView, MyRequestRow, RequestRowPoster, RequestRowCapsuleButton | canvas, surface, state, palette | bar | 1/12/0 | — |
| Screens/Requests/Search/RequestSearchSectionView.swift | RequestSearchSectionView | palette | — | 0/0/0 | — |
| Screens/Search/SearchMediaTypeMenu.swift | SearchMediaTypeMenu | palette | — | 0/1/0 | — |
| Screens/Search/SearchView.swift | SearchView | canvas, header, field, state, palette | stack, sheet, bar | 2/7/0 | yes |
| Screens/Sections/SectionCatalogView.swift | SectionCatalogView | canvas, state, palette | bar | 0/0/0 | — |
| Screens/Servers/ServerListView.swift | ServerListView, TVServerSummaryLabel, LocalRouteStatusLine | canvas, surface, palette | bar | 12/3/0 | — |
| Screens/Settings/AccountSignInView.swift | AccountSignInView, ConnectProviderSheet | state, palette | stack, sheet, bar | 0/0/0 | — |
| Screens/Settings/AccountsSettingsView.swift | AccountsSettingsView, ServerSectionHeader, AccountRow, AccountDetailView | surface, palette | push, bar | 1/0/0 | — |
| Screens/Settings/AcknowledgementsView.swift | ThirdPartyCreditRow, AcknowledgementsView | surface, palette | push, bar | 0/2/0 | — |
| Screens/Settings/DiagnosticsPendingReportRow.swift | DiagnosticsPendingReportRow | palette | — | 0/0/0 | — |
| Screens/Settings/DiagnosticsPromptReportSummaryView.swift | DiagnosticsPromptReportSummaryView | state | — | 0/0/0 | — |
| Screens/Settings/DiagnosticsPromptReviewView.swift | DiagnosticsPromptReviewView | — | bar | 0/0/0 | — |
| Screens/Settings/DiagnosticsPromptSheet.swift | DiagnosticsPromptSheet, DiagnosticsAlwaysSendButton | state | stack, push, bar | 0/0/0 | — |
| Screens/Settings/DiagnosticsReportDetailView.swift | DiagnosticsReportDetailView | state | bar | 0/0/0 | — |
| Screens/Settings/DiagnosticsReportSummarySections.swift | DiagnosticsReportSummarySections | — | — | 0/0/0 | — |
| Screens/Settings/DiagnosticsSettingsView.swift | DiagnosticsSettingsView | surface, state | push, bar | 0/0/0 | — |
| Screens/Settings/EpisodeSpoilerSettingsSection.swift | EpisodeSpoilerSettingsSection | surface, palette | — | 0/0/0 | — |
| Screens/Settings/GeneralSettingsView.swift | GeneralSettingsView | surface, palette | bar | 0/0/0 | — |
| Screens/Settings/HeldSettingChangesSection.swift | HeldSettingChangesSection | surface, palette | — | 0/0/0 | — |
| Screens/Settings/IOSSettingsOverview.swift | IOSSettingsOverview, IOSPlaybackSettingsGroupView, IOSAppearanceNavigationSettingsView, IOSAccountConnectionsSettingsView, IOSPrivacySettingsView, IOSAdvancedDiagnosticsSettingsView, IOSAboutKyroSettingsView | canvas, surface, field, state | push, sheet, bar | 0/1/0 | — |
| Screens/Settings/InterfaceCustomizationView.swift | InterfaceCustomizationView, TitleArtSettingsSection, ThemeMusicSettingsSection, TitlePagesToggleRow | palette | bar | 0/0/0 | — |
| Screens/Settings/LiveTVDiagnosticsSettingsView.swift | LiveTVDiagnosticsSettingsView, LiveTVCatchupDiagnosticsRows | surface, palette | bar | 0/0/0 | — |
| Screens/Settings/OpenSourceAcknowledgementsView.swift | OpenSourceAcknowledgementsView, TVOpenSourceAcknowledgementsOverlay | canvas, palette | bar | 5/4/0 | — |
| Screens/Settings/PlaybackHealthView.swift | PlaybackHealthView | — | bar | 0/1/0 | — |
| Screens/Settings/PlaybackSettingsView.swift | PlaybackSettingsView, PlaybackAdvancedSettingsView, SeekrSettingsSection, PlaybackAdvancedSettingsSections, SettingsChoiceRow, SettingsChoiceList | surface, state, palette | push, bar | 0/0/0 | — |
| Screens/Settings/SeekIntervalSettingsSections.swift | SeekIntervalSettingsSections | surface, palette | — | 0/0/0 | — |
| Screens/Settings/SettingsAccountCard.swift | SettingsAccountCard | palette | — | 0/3/0 | — |
| Screens/Settings/SettingsBackdrop.swift | SettingsBackdrop | canvas | — | 0/0/0 | — |
| Screens/Settings/SettingsBackupPasteView.swift | SettingsBackupPasteView | surface, palette | stack, bar | 0/0/0 | — |
| Screens/Settings/SettingsBackupView.swift | SettingsBackupView, SettingsBackupReviewScreen | surface, palette | push, sheet, bar | 0/0/0 | — |
| Screens/Settings/SettingsListChrome.swift | MacSettingsSwitch | canvas | — | 0/1/0 | — |
| Screens/Settings/SettingsOverviewRow.swift | SettingsOverviewRow, SettingsIconTile | palette | push | 1/1/0 | yes |
| Screens/Settings/SettingsOverviewToggleRow.swift | SettingsOverviewToggleRow | palette | — | 0/0/0 | — |
| Screens/Settings/SettingsSearchField.swift | SettingsSearchField | field, palette | — | 0/0/0 | — |
| Screens/Settings/SettingsView.swift | SettingsView, SettingsRowLabel, SettingsRowChevron | palette | push, bar | 1/1/0 | — |
| Screens/Settings/SubtitleSettingsView.swift | SubtitleSettingsView, ColorChoicePicker | surface, palette | bar | 0/0/0 | — |
| Screens/Shuffle/ShuffleLauncher.swift | ShuffleButton | — | — | 1/0/0 | — |
| Screens/WatchParty/WatchPartyComponents.swift | WatchPartyEyebrow, WatchPartyBackdrop, WatchPartyCodePill, WatchPartySeat, WatchPartyInviteSeatLabel, WatchPartySeatsRow, WatchPartyButtonBody, WatchPartyBanner, WatchPartyPoster | palette | — | 14/7/0 | yes |
| Screens/WatchParty/WatchPartyEntry.swift | WatchPartyMenuButton | — | — | 0/0/0 | — |
| Screens/WatchParty/WatchPartyHubView.swift | WatchPartyHubView, WatchPartyRoomPanel, WatchPartyEndConfirmation, WatchPartyEntryView, WatchPartyLobbyView, WatchPartyLobbySuggestions, WatchPartySuggestionRow, WatchPartySuggestionCard, WatchPartyBallot, WatchPartyVoteBadge, WatchPartyCandidateRow, WatchPartyCandidateCard, WatchPartySuggestCardLabel, WatchPartyHostControlsOverlay | state, palette | stack, sheet, bar | 43/26/1 | — |
| Screens/WatchParty/WatchPartyInviteView.swift | WatchPartyInviteView | palette | — | 4/6/0 | — |
| Screens/WatchParty/WatchPartyMediaPicker.swift | WatchPartyMediaPicker, WatchPartySearchPage, WatchPartyEpisodePicker, WatchPartyMediaChoiceView | canvas, header, field, state, palette | push, bar | 11/20/1 | — |
| Siri/KyroShortcutsSettings.swift | KyroShortcutsSettings | canvas | bar | 0/0/0 | — |
| Theme/SiloButtonStyles.swift | GhostChipBody | — | — | 0/2/0 | — |
| iOS/BrowseCollectionGrid.swift | BrowseCollectionGrid, BrowseGridHeader | state, palette | — | 0/0/0 | yes |
| iOS/ForYouDock.swift | ForYouDockTypeButton, ForYouDockedView | state, palette | bar | 0/0/0 | — |
| iOS/LibraryDock.swift | LibraryDockLibraryButton, LibraryDockLibraryMenu | — | — | 0/0/0 | — |
| iOS/PageDock.swift | PageDockGlyph, PageDock, PageDockAccessory | palette | — | 2/0/0 | yes |
