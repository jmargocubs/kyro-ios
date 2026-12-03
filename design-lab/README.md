# Kyro X Design Lab

The approved redesign is **Rooms**: Home, Watch, Live and Listen, plus Search. This
folder holds its interactive prototype, the research behind it, and the two directions
it borrows from (Marquee's artwork, Tonight's personal Home and feature switches).

The app implementation lives in `iosApp/iosApp/Kyro/Rooms/` on this branch. It is an
opt-in interface: Settings › Layout. `docs/kyro-development/ROOMS-IMPLEMENTATION.md` covers what was built,
what moved, and what still needs a device.

## Files and preview

- Branch: `kyro/design-lab`, created from Build 166 (`bae402da`). It is separate from the
  stable app, public releases, tvOS and Build 166 device testing.
- Open `index.html` in any browser. It needs no server.
- `lab.html` is the source. `index.html` is `lab.html` wrapped in a document skeleton:
  regenerate it after editing `lab.html`.
- `img/` holds four Build 166 device captures, downscaled. The Settings capture is cropped
  below the account row so the server name isn't included.
- `captures/rooms-final.jpg` shows all twelve Rooms screens. `captures/compare-*.png` puts
  Build 166, the two earlier directions and Rooms side by side.
- Link to a comparison with `index.html#compare-<screen>`: `home`, `nav`, `sidebar`,
  `watch`, `live`, `sports`, `listen`, `podcasts`, `library`, `search`, `settings` or
  `features`.

Sample titles, channels, stations and podcasts are invented. Team names are cities only.
