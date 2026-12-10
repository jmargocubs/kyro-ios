# Build 21 — channel visibility and Sports labels

The owner liked Build 20’s Live TV and Sports layout on iPhone. This
checkpoint keeps that layout: compact Live TV navigation, vertical
categories, Live Now first, and expandable league schedules. Build 20
layout feedback is not a completed archive/Radio/playback acceptance.

## Changes

- Removed the redundant Sports dashboard sport selector on iOS. The hub
  reads all enabled leagues, still honors league order, preferences and the
  date strip, and keeps live scores and schedule details independent of
  broadcast matching. Live Now cards label the league in readable text
  beside a sport icon; scores and live status are still shown.
- Category hiding now applies at discovery, not only inside the category
  menu. Indexed pages, counts, search ranking, programme associations,
  favorites, recents, Home previews, Catch Up and Sports channel sources
  use the provider’s current hidden set. A hidden feed cannot be picked
  by a stale Sports result or an automatic alternate attempt. A stream
  already playing is not stopped just because its category is hidden.
- Hiding increments the catalog revision and drops stale ranked results,
  Home previews and prior Live Now evidence without downloading the
  playlist or deleting channel, favorite, archive, guide or history records.
  Unhide reveals the existing records. The management screen retains
  hidden categories so they can still be restored. Reordering and pins are
  unchanged.
- Imports retain duplicate category memberships for the same stream
  instead of dropping every occurrence after the first. The first
  membership keeps its prior channel ID; alternate memberships have
  distinct provider-scoped IDs. Existing catalog generations cannot
  recover duplicates dropped by older importers until a normal playlist
  refresh. Hiding one membership does not hide an entry still present in
  a visible category. Favorites and history remain attached to the
  original saved IDs, not copied onto other memberships.

## Empty Catch Up: evidence and limits

An empty Catch Up screen does not prove that a provider has no archives.
The directory only includes channels in the active local generation with an
advertised Xtream archive and a usable stream ID. M3U advertisements are not
supported for playback. A legacy offline snapshot may not contain archive
capability data. The shipped browser now distinguishes no advertisement in
the local generation, unusable stream IDs, results excluded by visibility,
an unsupported provider type, and no matches for a search. It does not probe
other channels, invent availability, or change the archive request path.

There was no local device catalog available to inspect on the Mac. The owner
recording establishes the empty result, not which condition caused it.
Use the on-screen explanation and the existing archive-capability counts in
Live TV diagnostics on the next owner test; compare before and after a
normal provider refresh if the app reports missing capability.

## Deferred category management polish

Search, a visible hidden-category count and bulk hide/unhide could be built
on the existing preferences without changing playback. Search and a hidden
count are the lowest-risk additions. Bulk actions should save and invalidate
once per selection and offer an undo or confirmation. The current restore
section and pin indicator remain; none of these proposals were added.

## Provenance and scope

- Starting source: local `main` at `e38ff2e0469998f028445ee635f13c44fc78a0b3`,
  `kyro-ios-v1.0.166-build20-dev`. Existing release artifacts were kept.
- Development checkpoint: `kyro-ios-v1.0.166-build21-dev`; no Build 21 IPA.
- Latest published package: [Kyro X iOS Build 20](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build20);
  IPA SHA-256 `9ffafc757c3e511b25dbeef05af399e304fa7b96ff6ab941dd379a085ed02ca2`.
- Build 14 remains the last recorded physically accepted playback
  baseline. No simulator, device action, tvOS edit, source push or public
  publication for Build 21.
- No engine, guide service contract, seek coordinator or Radio transport
  changes. Scope is private Kyro iOS client policy and UI; no Android, Roku
  or Web port is needed. The tvOS client was not changed.

## Host evidence

- 127 Live TV catalog/timeline checks passed, including visible paging/counts,
  ranked search candidates, programme associations, direct/recent resolution,
  favorites/unhide, archive queries, cross-provider isolation and an M3U
  duplicate membership.
- 766 protected Build 14 playback checks and 23 Build 166 playback checks
  passed. The archive coordinator, presentation, player controls, Radio
  sources, engine pin and engine patches compare unchanged against Build 20.
- 117 Sports host checks passed; the broadcast ranking digest is unchanged
  (`8900b992155cc1b0`). XMPlaylist passed 83 checks.
- A separate host probe verified persisted hidden categories and unhide,
  provider isolation and retained category pins, recents and custom order.
  No device was involved.

### Unsigned Release

XcodeGen and the `Silo` Release build succeeded for `generic/platform=iOS`
with `-jobs 2 ARCHS=arm64 CODE_SIGNING_ALLOWED=NO`. Verified **Kyro X**,
bundle `com.cubbiestream.kyro.rooms`, 1.0.166 (21), arm64, iOS 18.0 minimum.
All three extensions also match the version/build, minimum OS and
architecture. The products are unsigned with no embedded provisioning
profiles. Main executable SHA-256:
`fc4bee8342276a8bec9c4d16e5a22dc09743f81d591fb066ee9e73a338ba4a04`.
This does not validate the UI or the provider catalog on a phone.

## Physical acceptance checklist

1. On Build 21, confirm Build 20’s layouts remain intact: no heroes or
   horizontal Live TV shelves; the date strip and independent league rows
   still work. Confirm there is no sport dropdown and check live cards for
   sport icon, league name, scores and game status at large text sizes.
2. On provider A, favorite and watch a channel, then hide its category.
   Search by channel name and programme; check All Channels, Guide, Favorites,
   Home/recents, Catch Up, channel picker, Sports matches and Other Feeds.
   The hidden membership must not appear or be tried automatically. A
   matching Live Now game without a broadcast should still have its score
   and details in the Sports schedule.
3. Confirm a duplicate membership in a visible category stays listed.
   Switch to provider B with the same category name and verify it is
   independent. Unhide on A, and verify favorites and history return.
4. Open Catch Up on the provider from the empty-screen recording. Capture
   the reason shown, provider type and archive counts, without provider
   credentials or playlist URLs. When an eligible programme exists, test
   rapid portrait/fullscreen skips, PiP, Return to Live and no transient
   buffering overlay.
5. Run the outstanding [Build 19/20 acceptance checks](BUILD20-DEVELOPMENT.md#combined-owner-acceptance-checklist)
   for Radios, playback ownership, Sports, Home, data retention and search.
