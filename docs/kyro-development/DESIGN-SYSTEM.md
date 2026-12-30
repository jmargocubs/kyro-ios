# Kyro X • iPhone and iPad

Use content to distinguish destinations, not a new set of controls. This is the
current iOS standard. [Acceptance and open risks](UI-ACCEPTANCE.md).

## Choose a role before a value

| Job | Existing implementation and rule |
| --- | --- |
| Canvas | One `siloPageBackground()` behind a page, dense by default. Feature finish is for editorial content. Keep Home’s cached surface. Use SettingsBackdrop for forms. No gradients per row or new blur layers. |
| Color | KyroTheme.accent (#8C263B) for solid actions, accentInk (#F06A7C) for readable emphasis. Use siloOnSurface and siloSecondaryText for text; semantic error, success and LIVE cues retain their meanings. Never tint logos or artwork. |
| Appearance | Resolve KyroAppAppearanceStore at surface leaves. Cinema uses a wine gradient, softer corners and larger headings; Studio uses cool slate, tighter corners and uppercase headings. OLED Black, Kyro Signature (default) and Classic Dark retain their existing identities. Use panel and surfaceRadius for shared chrome. Preserve image-derived audio art, black video letterboxing, subtitle colors and the user’s radio-player theme. |
| App Font | Settings → Visual Settings owns the theme, live preview, 17 font choices and reset. Use KyroAppFont and KyroInterfaceTypography, kyroSectionHeading and kyroCaptionFont. Preserve Dynamic Type, stored IDs and independent subtitle rendering. Use OS designs where available; include licenses and UIAppFonts entries for bundled fonts. Never recreate navigation roots for preference changes. |
| Hierarchy | Canvas → KyroCardSurface / kyroSettingsRowSurface → KyroControlSurface. Prefer spacing to another outline. Keep opaque swipe underlays. Native materials only on floating controls; honor Reduce Transparency. |
| Rhythm | KyroDesign.Space aliases HomeFeedMetrics for gutters, cards, headers and shelves. Use Space.inset (14) inside controls, Radius.card (14) for shared controls, 44 pt minimum interaction and 48 pt normal control height. Do not resize a guide time slot or poster grid to meet a form rule. |
| Type | Use native navigation titles and kyroSectionHeading for editorial groups. Body for prose, subheadline semibold for actions, footnote for metadata, caption for short badges. Use siloCardTitle/Metadata on media. Scale text with Dynamic Type; reserve fixed sizes for geometry-bound symbols and scoreboards. |
| Navigation | Keep the existing router, native back swipe and inline pushed titles. TabTopBarActions for roots. Use chevron.forward, localized labels, meaningful VoiceOver action names and a 44 pt hit area around small icons. Do not add duplicate close/back affordances. |
| Search | kyroSearchSurface for inline fields including KyroAudioSearchField. Keep query, focus, clear, cancel, keyboard and submit semantics in the owning page. Preserve native searchable drawers where already used. Never put a material over the keyboard inset. |
| Actions | KyroPrimaryButtonStyle for one principal action, KyroSecondaryButtonStyle for companions. Keep siloPrimaryButton for existing loading/disabled behavior. kyroChip for filters; expose selected traits. Use a segmented picker for short exclusive choices and a menu when labels cannot fit. |
| Lists and shelves | Native grouped lists for forms, lazy rails/grids for media. Preserve disclosure, swipe, context menus, stable identity, accessibility order and image sizing. Avoid a second card behind artwork. |
| Feedback | LoadingView, EmptyStateView, ErrorView or native ContentUnavailableView. Show useful next actions, distinguish offline/empty/error, and keep recovery callbacks. kyroReadingColumn caps explanatory content at 520 pt, not media. No perpetual decorative animations. |
| Presentations | Native menus for contextual choices, anchored popovers on regular width, existing sheet detents and Done placements. siloSheetBackground preserves platform adaptation. Keep player overlays legible against video. Guide category filtering is an anchored, scrollable dropdown/popover over the current Guide; preserve provider order and do not push a separate category page for this filter. |
| Motion | KyroDesign.transition(reduceMotion:) for short feedback. Avoid changing view identity, playback lifecycle, scroll position or navigation ownership to animate a theme change. No per-frame effects in lists. |

## Layout and review

Live TV pushed pages use liveDirectorySearch and liveDirectoryBand for the
48 pt field and 16 pt gutters. Use liveDirectoryListRow for native lists and
liveDirectoryRow for lazy category rows. Keep Guide labels in the measured
system font so the name-height cache agrees with rendered text. Never change
the landing or embedded player to align them with a pushed directory.

Use container width, not device names. Preserve AdaptiveColumns and measured
catalog widths, the iPad sidebar, and bounded form/detail columns. On narrow
split views wrap copy or move secondary values below labels before truncation.
Keep critical actions reachable in compact height and at accessibility sizes.
Check contrast without relying solely on color, RTL, VoiceOver order, reduced
motion/transparency, empty/offline/loading states and return navigation.

Run `ruby scripts/ci/kyro-ui-inventory.rb` from the reviewed source root. Inspect
flagged files manually: symbols, platform branches and nested views create false
positives. Run the landing guard and focused host checks. Record which source was
tested. Render only with permission; compare phone/tablet, portrait/landscape,
split view, all three appearances and default/large type. Record device timings
separately for channel changes, guide scrolling, sports and player transitions.
No source count or successful compilation constitutes visual acceptance.
