# Third-party logos

This catalog holds other companies' marks, kept apart from `Assets.xcassets`,
whose NOTICE covers Silo's own brand assets.

`TMDBLogo.imageset/tmdb-logo.svg` is TMDB's approved "alt short" logo,
downloaded unmodified from <https://www.themoviedb.org/about/logos-attribution>.
It is TMDB's trademark, not Silo's, and is not covered by this repository's
license.

Silo shows it next to TMDB scores (`RatingEntryView`), as TMDB's API terms of
use allow. Keep the file unmodified (colours, proportions) and less prominent
than Silo's own branding. The image set preserves vector data, so it stays
sharp at every size from one file.

## Radio source logos (Kyro Build 159)

Kyro's Radio shows these marks on its Music Sources cards and source pages
(`KyroRadioSourceBrand`). Each is the provider's trademark, not Kyro's or
Silo's, and is not covered by this repository's license. Files are kept
unmodified; replace one by swapping the file inside its image set.

| Image set | File | Source (retrieved 2026-11-29) | SHA-256 |
|---|---|---|---|
| `TMDBLogo` | `tmdb-logo.svg` | TMDB's official attribution assets page (<https://www.themoviedb.org/about/logos-attribution>), approved "alt short" logo. | `8e7b30f73a4020692ccca9c88bafe5dcb6f8a62a4c6bc55cd9ba82bb2cd95f6c` |
| `RadioLogoIHeartRadio` | `iheartradio-logo.svg` | Wikimedia Commons, [File:IHeartRadio Logo.svg](https://commons.wikimedia.org/wiki/File:IHeartRadio_Logo.svg): iHeartMedia's 2025 semi-stacked colour logo. Commons lists it as public domain (simple text/geometry), trademarked. | `f3f7970f3dc216366c3c9a37dbe72c8c443a5e8a67e956f9735f55c4840e0dd1` |
| `RadioLogoSiriusXM` | `siriusxm-logo.svg` | Wikimedia Commons, [File:Sirius XM logo 2023.svg](https://commons.wikimedia.org/wiki/File:Sirius_XM_logo_2023.svg): extracted from siriusxm.com, the logo introduced in November 2023. Public domain (simple text), trademarked. | `d84a4dc6f081075edc9f6b8b94f24ad15552307c3e7a4163f57b9dec2d4a1fba` |
| `RadioLogoMusicChoice` | `musicchoice-logo-white.png` | Music Choice's own website header (`https://www.musicchoice.com/`, image "Music Choice logo", original 484 × 186 PNG on static.wixstatic.com). The Commons file `Music-choice-logo.svg` is the older red wordmark and was not used. | `01a2ce342a951a1721d37fe529d90cbc26cdcd0a2cd248b14fbf63abb746adf7` |
| `RadioLogoRadioBrowser` | `radiobrowser-logo.png` | `https://www.radio-browser.info/favicon.ico` (a 512 × 512 PNG), re-saved as `.png` without other changes. | `1218eb49c49fd7ecde00c8e40ebc51ece874307487292f8a8745765d35395bd7` |

Full implementation provenance is recorded in `docs/kyro-development/BUILD159-IMPLEMENTATION.md`.

## Letterboxd attribution mark

`Assets.xcassets/LetterboxdLinkDots.imageset` (`light.png` SHA-256 `9e017f8a02c47240c4f7e49aa8b30e45c1c427e88c252f2ccd01e7c6daaa6756`, `dark.png` SHA-256 `1ce9cc3b76c929c91d7c441add2ca88da3f902b2451bc6317305f8f0adfa687b`, 500 × 500) is Letterboxd's three-dot mark from its brand page (<https://letterboxd.com/about/brand/>). It is Letterboxd's trademark and is not covered by this repository's license. Kyro shows it only as attribution beside the Letterboxd name on Letterboxd data views, the linking and attribution use the brand page permits. Do not recolour it or use it as Kyro branding.

## Public source releases

Every logo in this catalog, the Letterboxd mark, and the Silo marks covered by `Assets.xcassets/NOTICE` ship unmodified in both the IPA and the matching source archive. They identify the service shown and are excluded from the AGPL grant under AGPL-3.0 §7(e); see `TRADEMARK.md`. Kyro X's own marks (`KyroBrand.xcassets`, `KyroXWordmark`, `KyroXAppIcon`, app icons) belong to the project owner. Downstream forks that rebrand can also generate neutral geometric radio placeholders with `scripts/ci/prepare-kyro-public-overlays.rb`.
