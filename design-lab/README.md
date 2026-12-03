# Kyro X Design Lab

An exploration of Kyro X's product design: assessment, research, three directions,
interactive phone mockups, a design system, usability comparison and a phased plan.
Nothing here changes the app.

## Review status

Concept C (Rooms) is the initial preference. During review, consider pairing its
navigation with Concept A (Marquee)'s cinematic presentation and Concept B
(Tonight)'s personalization and controls for showing or hiding features.
This is not final design approval. Review the visual concepts before authorizing
implementation. Keep this work separate from Build 166 physical-device testing
and development; Build 166 serves only as the comparison baseline here.

## Files and preview

- Branch: `kyro/design-lab`, created from Build 166 (`bae402da`). Worktree:
  `/Users/paolazanetti/.t3/worktrees/kyro-design-lab`.
- Open `index.html` in any browser (Mac: double-click). It needs no server; fonts load
  from Google Fonts when online and fall back to system fonts offline.
- `lab.html` is the source. `index.html` is `lab.html` wrapped in a document skeleton:
  regenerate it after editing `lab.html`.
- `img/` holds four Build 166 device captures, downscaled. The Settings capture is
  cropped below the account row so the server name isn't included.
- `captures/` holds headless-Chrome renders of each comparison and a contact sheet.
- Link straight to a comparison with `index.html#compare-<screen>`, where screen is
  `home`, `nav`, `sidebar`, `watch`, `live`, `sports`, `listen`, `library` or `settings`.

Sample titles, channels, stations and podcasts are invented. Team names are cities only.
