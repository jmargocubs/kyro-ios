# Canonical Kyro X iOS release: Rooms

| Item | Canonical value |
| --- | --- |
| Source workspace | `~/.t3/projects/kyro-ios`, private `jmargocubs/kyro-ios`, `main` |
| App target/scheme | `iosApp/Silo.xcodeproj`, `Silo`, generic iOS, unsigned arm64 Release |
| Identity | Installed **Kyro X**, `com.cubbiestream.kyro.rooms`, iOS 18+ |
| Distribution | `kyro-rooms` in `jmargocubs/feather-apps`; existing Nullsign entry, not a new app |
| Numbering | Check live Rooms catalog, GitHub tag/assets, local artifacts and source ancestry before each release. Build 35 is the latest public release as of 2026-12-25; Build 29 remains a pre-policy private artifact. Allocate the next unused monotonically increasing build above both the public and local artifact baselines. Keep marketing version and build number independent. |

The owner has given standing approval to publish **every newly created iOS
IPA** to the existing Nullsign listing; never ask for per-release approval.
Default the pipeline to a public release rather than producing an unpublished
owner-test IPA. Preserve the dirty catalog checkout: use a clean clone from the
verified remote. Keep the private repository and history private. Freeze exact
release inputs in an isolated snapshot; scan and publish its matching
corresponding-source archive, including native dependencies and notices.
Recipient-build from the extracted source with the exact public source URL,
verify actual modified-library relinking, and validate the unsigned IPA bundle,
all 13 executable architectures/signatures, ZIP and SHA-256. Validate the
catalog update, publish the exact assets, then verify the public download hash
and live Pages record. Never publish an IPA with an empty/mismatched source
link or bypass a real legal, security, provenance or validation gate. If a gate
cannot be resolved before release, deliver the verified IPA privately through
T3 and continue working the specific blocker. Physical acceptance is separate.

## Retired from this iOS workflow

| Historical identity | Catalog disposition |
| --- | --- |
| `kyro` / `com.cubbiestream.kyro`, Legacy Migration Build 167 | No new Kyro iOS releases. Preserve the existing migration download for now; removal would affect recovery/export users. Propose removal only after confirming the legacy-to-Rooms path is no longer needed. |
| `kyro-labs` / `com.cubbiestream.kyro.labs`, Labs Build 167 | No new Kyro iOS releases. Candidate for removal from the active catalog after owner confirmation; keep assets/history. |
| `kyrox` / `com.cubbiestream.kyrox`, separate independent app | Already retired in the catalog registry and absent from the live catalog. Not the official project; don't alter its archived assets. |

The legacy shared cloud builder and publisher in this repository must not build
or ship historical iOS identities. Their existing tvOS route remains unchanged.
Preserve tvOS, unrelated apps, historical releases, source, artifacts and
migration capability. Old build references in historical records are not
current publication instructions.

The catalog audit found existing tvOS bundles `com.cubbiestream.kyro.tvos`,
`com.cubbiestream.kyro.tvos.rooms`, and `com.cubbiestream.kyro.tvos.marquee`;
none are part of this retirement review. The retired tvOS Labs registry entry
is also out of scope. The proposed catalog cleanup is to delist Labs iPhone
after review and retain Legacy Migration until its recovery role is explicitly
closed. Neither proposal changes an existing asset or tag.
