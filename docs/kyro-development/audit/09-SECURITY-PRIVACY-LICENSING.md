# 09 · Security, privacy, data integrity, licensing and distribution

No credentials, tokens, private endpoints or personal data were read or copied for this review.
Secret stores were inspected by type and attribute only.

## Part A · Security, privacy and data integrity

**Outcome.** No critical security defect found. Credentials are in the Keychain, stored stream
URLs (which must carry Xtream credentials) are file-protected and kept out of backups, logs are
redacted by design, and caches for provider responses are disabled. The main items are a global
network-security exception and a few data-integrity improvements.

| ID | Severity | Finding | Evidence | Recommendation |
|---|---|---|---|---|
| S-01 | Medium | App Transport Security is disabled globally (`NSAllowsArbitraryLoads = true`). Needed for `http://` IPTV providers, but it also allows cleartext for every other connection. Silo sign-in has its own guard (`InsecureRedirectGuard`). | `iosApp/iosApp/Info.plist:66`; Build 14 `Info.plist` | Keep for media, but evaluate `NSAllowsArbitraryLoadsForMedia` plus app-level HTTPS enforcement for Silo, sports, podcast and Letterboxd APIs; Xtream API calls over `http` remain an inherent provider risk. Test on device before changing: Build 104 needed an http-redirect relay. |
| S-02 | Low (accepted design) | Xtream stream and archive URLs embed the username and password. They live in the channel catalog SQLite with `completeUntilFirstUserAuthentication` protection and backup exclusion; `URLCache` is disabled for Live TV, EPG, podcasts and Letterboxd sessions. | `LiveTV/LiveTVChannelCatalogStore.swift:44-47, 63, 102-105`; `LiveTVService.swift:244`; `EPGService.swift:59` | Keep. Never log or export these URLs (current rule). |
| S-03 | Low | Shared Keychain items use `kSecAttrAccessibleAfterFirstUnlock` (not `ThisDeviceOnly`), so they travel in encrypted device backups; the EPG source identity uses `ThisDeviceOnly`. | `Shared/SharedStorage.swift:751-759`; `LiveTV/EPG/EPGSourceIdentity.swift:258` | Acceptable for a personal app (helps restore). Note it for the owner. |
| S-04 | Info | Diagnostics: the lifecycle journal takes fixed labels and short state words only, cut at 160 characters; the playback diagnostics export redacts URLs, credential pairs, IP addresses and long tokens again on export; nothing is uploaded. | `Shared/KyroLifecycleJournal.swift`; `BUILD14-PLAYBACK-RELIABILITY.md` §7 | Protect (W-09). |
| S-05 | Info | Silo's inherited diagnostics (`DiagnosticsCoordinator`, `PendingReportStore`) are consent-gated and target the user's own Silo server. | `iOSApp.swift` comments, source | No change. |
| S-06 | Low | Personal-use public endpoints (ESPN site API, Sleeper, theScore, WTA, TennisMyLife, iHeart, xmplaylist, Radio Browser) are used without keys, per the owner's standing policy; adapters are isolated and cached. | `Kyro/Sports/DATA_SOURCES.md` | Keep low request rates; disable an adapter if its owner objects. |
| D-01 | Info (good) | Backup coverage: `.kyrosettings` and encrypted `.kyromigration` now cover podcasts library and progress, radio and podcast statistics SQLite, and Letterboxd choices. Older notes saying Letterboxd was missing are out of date. | `Kyro/Migration/KyroMigrationBackup.swift:139-154`; `Kyro/Settings/Backup/SettingsBackupLiveRegistry.swift:119-122` | Protect. |
| D-02 | Low | Listening statistics SQLite files are excluded from device backup; they survive only through the user's own `.kyromigration` export. | `Kyro/Podcasts/KyroPodcastActivity.swift:434-437` | Remind in Settings to export before reinstalling (sideloaded apps often lose data on re-sign). |
| D-03 | Medium (risk) | Podcast subscriptions, history and queue are one UserDefaults value rewritten on each change. A failed encode silently skips the write (`try?`). | `KyroPodcastLibrary.swift:798-808` | Move to a file store with atomic writes and a backup copy (M-02). |
| D-04 | Info | Rooms uses separate app group, keychain service and URL scheme from the legacy app, so the two cannot share data except through migration files. Intentional. | archive log overrides; `KeychainLiveTVSecretStore` | Keep; document in the release recipe (TD-01). |

App extensions: the Notification Service extension compiles only push display, redirect guard,
keychain audience and shared storage files; the widget gets a snapshot file only. No secrets are
written into widget snapshots by design (not runtime-verified).

## Part B · Licensing and distribution

### Established facts (from files and public repository metadata)

1. **Kyro is AGPL-3.0.** `LICENSE` is the AGPL-3.0 text; `APPSTORE-EXCEPTION.md` adds a section 7
   permission for app-store distribution that explicitly "does not waive any obligation ...
   regarding source code". Copyright: Silo Media L.L.C. and contributors; Kyro's changes are the
   owner's (and AI-assisted) contributions on top.
2. **Binaries are distributed publicly.** The public AltStore-style source
   `https://jmargocubs.github.io/feather-apps/source.json` lists Kyro X (Rooms) 1.0.166 Builds 3,
   4 and 6 to 13 (Build 13 dated 2026-12-08), the Legacy Migration Build 167, Kyro Labs and several
   tvOS apps, downloadable from public GitHub releases of `jmargocubs/feather-apps` and
   `jmargocubs/Kyro` (both public, checked 2026-12-08). Build 14 is not in the catalog; it reached
   the owner privately. None of the Kyro iOS releases checked carries a source archive.
3. **The exact source of current builds is not published.** Build 14's provenance says
   `"sourceVisibility": "private; source not included"`. The newest Kyro iOS branch on the public
   remote (`kyro/ios-recovered`, `4cfdfe5a`, 2026-11-29) is an ancestor of Build 14 but 147
   commits behind it, so none of the public Rooms builds has its exact source published. The
   publisher's release notes name `jmargocubs/Kyro@<commit>` as the source; for Build 14 GitHub
   answers "No commit found" (HTTP 422), because `kyro/ios` is local only.
4. **The engine is modified.** Kyro applies `aether-audio-only-pcm.patch` and
   `aether-musicchoice-video.patch` to AetherEngine (LGPL-3.0). `THIRD_PARTY_NOTICES.md` says the
   shipped engine's exact source is Silo's fork at `f470d8dc`, which does not include Kyro's
   patches; the notices file was written for Silo and is inaccurate for Kyro.
5. **Static LGPL code.** FriBidi (LGPL-2.1) is statically linked via SwiftLibass. Silo satisfies
   relinking by publishing a source archive (`scripts/ci/package-release-source.py`); Kyro has
   that tooling but does not run it.
6. **In-app source link.** Settings › About › Source Code links `github.com/Silo-Server/silo-apple`
   because `SILO_SOURCE_URL` is empty in Kyro builds (`Screens/Settings/SiloLegalLinks.swift:5`).
   That is Silo's source, not Kyro's.
7. **Trademark.** Silo's policy says a distributed fork must not use the Silo name or logo as its
   identity. Kyro's display name and icon are its own; the bundle's internal product name is still
   `Silo.app`, and the README still shows Silo's TestFlight link and screenshots.

### What the licence text says (quoted from `LICENSE`)

- Section 0: "To 'convey' a work means any kind of propagation that enables other parties to make
  or receive copies."
- Section 2: "You may make, run and propagate covered works that you do not convey, without
  conditions so long as your license otherwise remains in force."
- Section 6(d): object code may be conveyed "by offering access from a designated place ... and
  offer equivalent access to the Corresponding Source in the same way through the same place at no
  further charge ... provided you maintain clear directions next to the object code saying where
  to find the Corresponding Source."
- Section 13 concerns users interacting with a modified program over a network; a phone app used
  locally is mainly governed by section 6.

### Interpretation (needs qualified legal advice to rely on)

| Situation | Reading |
|---|---|
| Owner builds and installs privately on their own devices, not shared | Running and modifying without conveying: no source obligation (section 2). |
| Private sharing with specific people | Still conveying to them; they must be able to get the Corresponding Source (a private repository invitation or an archive sent with the IPA is the usual way). |
| Public Nullsign / GitHub release listing | Conveying to the public; Corresponding Source must be offered next to the IPA (section 6(d)), for as long as the binary is offered. |
| Kyro's AetherEngine patches | LGPL-3.0 modified library: the modified engine source must be published with the binary. |
| Adding GPL-3.0 KSPlayer | Compatible with AGPL-3.0; does not add a new kind of duty, but Corresponding Source would then include it. |
| Paid KSPlayer LGPL licence | Commercial terms with revenue-based minimums; requires crediting KSPlayer. Not legal advice; contract terms govern. |
| Providers' content and third-party APIs | Outside the software licence; governed by each service's terms and the owner's personal-use policy. |

**Finding L-01 (High, confidence high on facts, interpretation needs counsel):** public binaries
of an AGPL program are offered without their Corresponding Source.
**Finding L-02 (High):** modified LGPL engine distributed without the modified source; notices
name the wrong revision.
**Finding L-03 (Medium):** in-app Source Code link and notices describe Silo, not Kyro.
**Finding L-04 (Medium):** static FriBidi relinking depends on a source archive Kyro does not
publish.
**Finding L-05 (Low, research):** remaining Silo branding (internal product name, README,
screenshots, any Silo icon assets in the shared asset catalog) should be checked against the
trademark policy before further public distribution.

### Practical compliant options (owner decision)

1. **Private distribution only (simplest).** Remove Kyro X from the public catalog and public
   releases; install from a private location for the owner's own devices. No source publication
   needed while nothing is conveyed. Previously conveyed builds still carry the obligation to
   their recipients.
2. **Public binaries with matching source.** For each published IPA, publish the exact source
   archive (Kyro app, Kyro patches applied to AetherEngine, pinned packages, rebuild
   instructions) next to it, using Silo's existing `package-release-source.py`, and set
   `SILO_SOURCE_URL` so the About screen links it. Secrets are excluded by that tool already;
   review provider endpoints and personal data in docs before publishing.
3. **Private catalog.** Keep the catalog but restrict who can read it (for example a private
   repository or a non-indexed host shared only with chosen people) and send each recipient a
   source offer. Still conveying; still needs source for those recipients.
4. **Engine patches.** Under any option that conveys binaries, publish the two Kyro patch files
   (or a fork with them applied) and correct `THIRD_PARTY_NOTICES.md`.

No source was published, no licence changed, no release removed and no maintainer contacted.
Recommendation: decide between options 1 and 2 before the next build is published, and get
qualified advice if public distribution continues.
