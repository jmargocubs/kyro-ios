# iPad Podcasts Library follow-on (read-only)

The published Build 26 and private Build 27 behavior are unchanged by this
audit. No Home or Live TV work is included.

- The iPad sidebar and detail split already exist. The Podcasts Library mounts
  `KyroPodcastLibraryPersonalSections` from `KyroPodcastDiscoverHome.swift`.
  `KyroPodcastMostListenedGrid` in `KyroPodcastLibraryShelves.swift` uses two
  fixed columns and 52-point-high cards, with two lines for show titles and a
  separate new-episode mark. A narrow pane and accessibility text are the
  clearest risks; no clipping has been reproduced on hardware in this audit.
- A safe future slice is to adapt only this grid to the **detail pane** width:
  collapse to one column and allow card height to grow with accessibility
  text, and use extra columns only when show titles and the episode mark fit.
  Keep the iPhone default, section order, subscriptions/recent ranking,
  new-episode counts, show routing, and Continue Listening behavior.
- Host fixtures can cover width and Dynamic Type decisions plus unchanged
  ordering/counts. Owner visual checks should cover narrow Split View,
  landscape/sidebar, long titles, new-episode markers and VoiceOver navigation.
  No app code changed so Build 27 remains the same test candidate.
