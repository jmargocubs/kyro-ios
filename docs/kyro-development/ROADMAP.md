# Kyro X iOS development roadmap

Rooms is the official interface. Keep the pinned AetherEngine and supported
translations. This backlog follows the [Build 14 audit](audit/KYRO-X-IOS-AUDIT-REPORT.md).

| Priority | Milestone | Exit criteria |
|---|---|---|
| P0 | Build 15: foundation and Live TV | Reproducible Rooms identity, contamination-safe IPA tooling, host regressions, simple Start Over and provider rewind. Gate experimental local DVR on strict storage and cleanup bounds. |
| P0 | Private acceptance and licensing | Review Build 15 before packaging. Test on a personal device with owner approval, including the outstanding Build 14 Sports Hub pause check. Do not distribute publicly pending licensing review; leave existing releases untouched. |
| P0 | Build 16 corrective playback | Restore the actual Build 14 programme seek path and protect it with comparative fixtures. Correct player entry controls without changing that path. This supersedes Build 16 performance work. |
| P1 | Sports reliability | One bounded automatic switch after genuine mid-event failure to a strongly verified same-event alternative, preserving ranking. Do not switch on intentional pause, seeking, or a recoverable stall. |
| P1 | Unified DVR follow-up | Configurable retention defaulting to Off, hard storage bound and low-space eviction, safe crash and stop cleanup, local-first seeks and provider coverage for earlier content. No permanent recordings. |
| P2 | Performance | Measure startup, playback responsiveness, resource usage and package size on device. Investigate resource duplication without dropping supported languages. |
| P2 | Standard and Legacy retirement study | Inventory shared routes, preferences, backups, and migration behavior before proposing removal. Keep both in Build 15. |
| P2 | Rooms on iPad | Plan native Rooms navigation and test iPad layouts in a separate milestone. |
| Research | Playback engine alternatives | Evaluate KSPlayer, AVPlayer, VLCKit, libmpv and newer AetherEngine revisions separately. No integration or dependency change in Build 15. |

## Local verification

Run `bash scripts/run-kyro-host-regressions.sh` from the repository. It runs
the fixture-based host suites without Simulator or production credentials and
lists failures by script. Historical scripts run in behavior-only mode
where available, so old “no changes since Build X” checks do not fail on
intentional later changes. Historical Live TV scripts chained by Build 14
are run through that chain. Build 138's obsolete release-stamp assertion
and Builds 158–159's external feed captures are excluded. The optional
Shazam probe requires separate audio inputs and is not part of this command.

The default `Silo` iOS scheme builds Rooms 1.0.166 (16). No ad hoc identity
flags are needed. Signing and entitlements are still handled by the existing
target configs. Compile-only command, after `cd iosApp && xcodegen generate`:

```sh
xcodebuild -project Silo.xcodeproj -scheme Silo -configuration Release \
  -destination 'generic/platform=iOS' -jobs 2 ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build
```

For an approved private build, use
`python3 scripts/ci/rooms-ipa.py <new.ipa> --app <unsigned.app>`.
This writes a new ZIP directly, ignores AppleDouble/Finder metadata, validates
the resulting archive, and refuses to replace an earlier file. Pass only the
IPA path to validate an existing archive. Also verify version, build, minimum
OS, arm64, unsigned state, extension identities and SHA-256 before handoff.
