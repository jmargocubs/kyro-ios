# Kyro X iOS: decision before the next public IPA

**Build and package locally; clear these checks before public distribution.** The known gap is equivalent access
to the source that produced each public Kyro binary, including the modified
engine and a usable path to rebuild the app against modified LGPL libraries.
The upstream Silo link and the private app repository do not provide that
access to Nullsign recipients. This is a technical release checklist, not legal
advice. Ask qualified counsel about prior releases and any exception relied on.

**Authorization update:** The owner has approved publishing reviewed Kyro X iOS
source, matching release materials and the public roadmap. The [public-source
preflight](PUBLIC-SOURCE-PREFLIGHT.md) found unresolved privacy/security and rights
items. Preserve the private repo and use a separate reviewed snapshot if those
gates clear. There is no need to seek the same approval again for safe materials
within this scope; clean rebuild and prior-release review are still required.

## What the distributed binary needs

| Component | Evidence and release requirement |
|---|---|
| Kyro / Silo Apple app, AGPL v3 or later | For online object-code delivery, [AGPL §1, §5 and §6(d)](https://www.gnu.org/licenses/agpl-3.0.txt) call for exact Corresponding Source, including build/install control scripts, notices and license, with equivalent no-extra-charge access and clear directions next to the IPA. Provide the exact Kyro app snapshot and local build inputs, not a future branch tip. The repository’s `APPSTORE-EXCEPTION.md` preserves source obligations; signing via Nullsign does not discharge them. |
| AetherEngine, LGPL-3.0 | Base `f470d8dc610537929c83ef31877287e9d2ad9d28`, plus `aether-audio-only-pcm.patch` and `aether-musicchoice-video.patch`. The published base is not the shipped tree. Include the resulting preferred-for-modification source, pin/patch recipe, notices, LGPL and GPL texts, and under [LGPL §2 and §4](https://www.gnu.org/licenses/lgpl-3.0.txt) verify an applicable combined-work route (source/application materials suitable for recombination or relinking is the conservative plan). Its Apple/DRM exception is distribution-path permission, not a source waiver; verify applicability separately. |
| SwiftLibass 1.4.0 / SwiftAssRenderer 1.3.1, static FriBidi 1.0.14 | Both wrappers are MIT, but FriBidi is LGPL-2.1-or-later. The [LGPL 2.1 §6(a)](https://www.gnu.org/licenses/old-licenses/lgpl-2.1.dbk) source-based plan needs actual FriBidi source, changes and app source or objects sufficient to relink. Include the native library source set, pinned builder and rebuild instructions for the two package overrides; test a recipient changing FriBidi and relinking. A SwiftPM wrapper URL or prebuilt `.a` alone is not that plan. Record the upstream prebuilt binary provenance gap. |
| FFmpegBuild 3.12.1 (`9c87af02…`) | The saved Build 21 IPA contains the nine `AetherLib*` framework directories described in `THIRD_PARTY_NOTICES.md`. Confirm the actual candidate’s linkage and exact build inputs; do not rely on an old debug inventory. FFmpeg `n8.1.3` (LGPL-2.1-or-later) and libzvbi `0.2.46` (distributed under LGPL-2.1) need matching sources, builder/config and downstream patches/stubs. Also preserve dav1d BSD-2-Clause, zimg WTFPL, and libzvbi `ure.c` MIT notices. Embedded dynamic frameworks alone do not demonstrate the user can install or use a modified library; verify recipient re-signing or full source-based rebuild and counsel’s chosen LGPL route. |
| Remaining shipped dependencies | Reconcile resolved revisions and actual linkage with bundled acknowledgements. LibDovi 2.1.0 (MIT packaging and MIT embedded `libdovi-3.4.0`), Nuke/NukeUI, ThumbHash and adapted Telly code retain their MIT notices; preserve SwiftLibass native library notices and the FreeType credit. The lockfile currently pins Swift IssueReporting 2.1.0 (`71c7c9a…`), not the older 1.13.1 transitive notice description. SMBClient is resolved but is not expected to ship; verify rather than infer from the lockfile. Check artwork/font/service terms and trademarks separately. |

## Options for the owner

1. **Keep distributing on Nullsign with a reviewed release-source archive.**
   Keep the private Git remote private. Start from the exact committed build
   and produce a snapshot intended for public distribution, with licenses,
   manifest, checksums, build inputs and rebuild instructions. The upstream
   `scripts/ci/package-release-source.py` is a starting point: ensure it covers
   the local patched package and exact native inputs instead of only the
   resolved dependency archives. Exercise a clean rebuild and a modified
   FriBidi/engine relink; separately check signing/installation information to
   the extent required. Scan for credentials, provider URLs, personal data,
   signing material and third-party proprietary inputs. If something private
   is required to build, replace it with a public build mechanism and rebuild
   the binary from that exact source; do not redact required inputs after the
   fact. With separate approval, make the archive accessible without a login
   beside the release IPA or link it clearly from there, and update the
   About → Source allowlist and acknowledgement provenance. Verify recipient
   access and retain source as required. Repair normal catalog validation before
   publishing the next verified artifact.
2. **Do not distribute new builds.** Continue compile-only work and evaluate
   owner-operated build/use without conveyance under AGPL §2. A file sent to
   even a small private group is not equivalent to non-conveyance. For existing
   public releases, have counsel review the source offer, remediation and any
   later listing decision; a takedown by itself is not a substitute for
   obligations to previous recipients. No existing listing is changed here.

The owner has authorized the reviewed public snapshot; further per-build
approval is not necessary. A local owner build is independent of the public
release. Do not upload an unreviewed source snapshot or offer it as the source
of an IPA built from different inputs.

## Repeatable local steps

- Package the already-built device `.app` and verify version, minimum OS,
  architecture, signing, structure and checksum with
  `python3 scripts/ci/rooms-ipa.py <new.ipa> --app <Silo.app> --version <version> --build <build>`.
  Use `--normalize-aether-signatures` only for the known stale ad-hoc vendor
  seals; the tool refuses to strip a valid or unfamiliar signature.
- Assemble an exact path list for the isolated source tree; use `overlay:`
  entries for authored replacement inputs instead of copying original radio
  image sets or raw transport fixtures. `stage-kyro-source.py` rejects
  protected paths and symlinks, scans redacted, and records copied content
  hashes. Pass `--reviewed-findings scripts/ci/kyro-reviewed-source-findings.json`
  for the reviewed benign storage keys and runtime declaration. Other or
  changed findings still fail. The initial 1,029-file source-only pass is
  not a full build tree or asset-rights clearance.
- Run with Python 3.12 or later, for example
  `uv run --no-project --python 3.14 python scripts/ci/package-release-source.py artifacts --kyro-native-only`,
  and likewise `--kyro-subtitle-only`. These modes never archive the private
  app. They collect the pinned, patched engine and recorded FFmpeg recipe,
  native sources and notices; the subtitle bundle contains both wrappers,
  the pinned builder and six native library sources, including FriBidi.
- Before public release, add the remaining authorized project inputs and
  asset notices to the source list, run a clean unsigned device-target
  rebuild and verify an observable harmless modification to each relinked
  library. Package the public candidate from those exact approved inputs.

## Local rebuild preparation checklist

- Reconcile the eventual candidate's exact commit and package lock with its
  framework inventory. The Build 21 file list confirms the nine Aether media
  frameworks are present; file names alone do not prove linkage or current
  dependency obligations. A checkout with the uncommitted performance batches
  is not yet an exact release source snapshot.
- Review the source-packager before any authorized candidate run. It archives
  `HEAD`, fetches package snapshots and pins native subtitle inputs. Add or
  explicitly verify the reproducible AetherEngine post-patch tree, and manifest
  exact source revisions, configuration, patch hashes and notices for each
  binary component. Do not assume the public upstream engine is the Kyro tree.
- In separate authorized validation, rebuild from the candidate archive alone,
  then rebuild with a small harmless modification to FriBidi and to the engine
  to exercise relinking. Record Xcode/SDK, unsigned build steps, required inputs,
  dependency hashes and the recipient signing/installation route as applicable.
  Rebuild success is separate from byte-for-byte reproduction or legal approval.
- Keep the source location alongside the verified IPA and update the About
  allowlist only when the exact archive URL is approved; `SiloLegalLinks`
  currently accepts only upstream Silo release assets. Retain prior release
  availability decisions for the owner and counsel. This checklist is static
  preparation, not a built, scanned, approved or published source archive.
