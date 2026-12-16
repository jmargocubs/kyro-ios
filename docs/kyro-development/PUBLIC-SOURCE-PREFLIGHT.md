# Kyro X iOS public-source preflight — historical hold

**Status update (2026-12-16):** The owner has since confirmed that the review
and release-clearance items relevant to Build 32 were complete and explicitly
authorized publication. Build 32 has been published with its matching source
archive; its exact release state and validation evidence are recorded in
`STATUS.md`. The findings below document the state of the earlier preflight,
not a current hold on the already-published Build 32. This owner clearance is
release-specific and does not waive checks for future snapshots.

**The owner authorized publication of reviewed Kyro X iOS source and release
materials. The existing private repository must not be made public.** The
audit found unresolved history and current-input flags. No repository was
created, pushed, rewritten, or made public. No IPA, matching-source archive,
release asset, or GitHub issue was created. Authorization does not waive the
privacy, rights, reproducibility, or distribution gates.

## Verified inventory

- Canonical local `main` started at `1f80b5c067b0965e1c8f72bd62971ee14b9b46e2`;
  GitHub confirmed private `main` at `55b2f6784f98d25cfcffe15152864e136b35eb49`.
  Before this audit there were 18 modified tracked paths and 13 nonignored
  untracked status entries. Preserve them. A local candidate worktree with
  uncommitted changes is not the committed source of an existing binary.
- Non-shallow Git inventory: 1,711 commits across local refs, 1,621 reachable
  from local `HEAD`, 2,798 unique historical path names. The inventory also
  includes local T3 checkpoint refs; they must never be exported. Four
  IPA-named historical paths exist across all local refs; none were found
  on the main line. One playlist-named path is present in local and remote-main
  history. Names alone do not prove credentials or a production playlist.
  Restricted files were inventoried by path only, not opened or copied.
- A Gitleaks 8.30.1 filtered, fully redacted Git scan reported 38 findings
  across all local refs (1,559 commits scanned). Remote-main history separately
  reported 37 `generic-api-key` findings across 22 paths. These scans omit
  restricted signing/credential paths, archives, playlists, databases and video
  contents. They do not cover every byte of the history or prove the findings
  are live secrets. Commit metadata separately included 14 distinct author
  address values outside GitHub's noreply domain, and two message lines matched
  local-path/private-route heuristics. No values were exported.
- Current-input inventory included 2,166 nonignored tracked/working text inputs
  in a redacted scan. It reported 29 `generic-api-key` findings; separate
  heuristic counts cover 64 provider/URL-pattern files, 23 private-route or local
  workstation path files and 50 address-shaped files. Fixture strings and
  attributions can match. The results require human or isolated review and
  are not proof of leaked or live credentials. The worktree includes local
  IPA artifacts separately; its 125 tracked artwork/font/PDF paths need
  provenance and redistribution review. No classifier output contained any
  raw match, author address, private route, or provider URL.
- The installed local AetherEngine passed the repository's pinned-tree check:
  `f470d8dc610537929c83ef31877287e9d2ad9d28` plus the two Kyro patches in order.
  This verifies the local engine source inputs, not candidate linkage or a
  recipient's combined-work rebuild. The patches were left unchanged.

## Separate public snapshot, not a private-repo flip

1. Preserve private history, remote, branches and checkpoints. Do not publish
   from a fork of the private repository, by force-pushing rewritten history,
   or by flipping its visibility. [GitHub's visibility documentation](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/managing-repository-settings/setting-repository-visibility)
   explains that a flip exposes more than the tip, including Actions history.
2. Choose a reviewed, exact source checkpoint. Assemble from an explicit
   allowlist into an isolated staging directory (not a worktree or a clone of
   the private repo). Include required source, assets with documented rights,
   license/notice texts, build/install scripts and package locks. Exclude Git
   history, T3/Bridge state, old releases/work folders, raw diagnostics,
   signed endpoints/playlists, personal data and signing material. Preserve
   source/license attributions; do not conflate author notices with private
   Git history. Classify all unresolved flags; if any value is confirmed as
   a live credential, have its owner rotate/revoke it rather than relying on
   deleting it from a snapshot. This audit does not establish compromise.
3. Replace private **required** build input with a public equivalent before
   rebuilding; do not sanitize away inputs from an already-produced binary
   and label the result its Corresponding Source. Audit assets and fixtures
   individually for artwork, fonts, marks, and third-party data terms; use
   redistributable replacements or omit optional fixtures if rights cannot
   be established. Preserve licenses and attribution. Review CI commands and
   repository metadata separately before letting a public snapshot trigger jobs.
4. Scan and review the staged tree and the exact archive to be offered. Create
   a separate clean-history public repository only after these checks pass;
   publish the reviewed [roadmap draft](PUBLIC-ROADMAP-DRAFT.md) and reviewed
   issues then. Record the source tree ID and archive checksum; never send
   private refs, artifacts or automation credentials to the public remote.

## Rebuild and release gates

- The existing `package-release-source.py` archives committed `HEAD` and the
  resolved SwiftPM inputs. It is **not** a privacy exporter or a proof that
  the local patched AetherEngine and native media inputs are present. The
  clean public-source snapshot work and recipient dry run are not done. See the
  [license and relinking decision](NULLSIGN-SOURCE-DECISION.md): AGPL v3+
  exact Corresponding Source, patched AetherEngine LGPL-3.0, FriBidi 1.0.14
  LGPL-2.1-or-later, FFmpeg n8.1.3 and libzvbi 0.2.46 under their applicable
  LGPL paths, all shipped notices, source/configuration and install/relink
  materials as applicable. A repository URL by itself does not satisfy this.
- Baseline a clean unsigned recipient rebuild using the approved snapshot
  alone, then modify a harmless part of FriBidi and the engine and prove the
  application rebuild/relink uses those changes. Record package revisions,
  patch hashes, compiler/SDK, linkage and signing/installation guidance;
  check that a source URL in Settings leads to the exact approved release.
  This run did not create an export or attempt a recipient rebuild/relink.
- After provenance, security/rights, rebuild and catalog validation pass,
  publish the approved archive where recipients can fetch it and verify its
  hash and access. Package the exact corresponding authorized candidate once;
  only then use the established Nullsign publication flow and verify both
  public downloads. No bypass for the separately unresolved catalog Validate
  fixture failure.

## Already-public binaries

The [live Nullsign catalog](https://jmargocubs.github.io/feather-apps/source.json)
currently has 13 entries for the iOS app, served from two GitHub repositories.
[Build 19](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build19),
[Build 20](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build20),
and [Build 21](https://github.com/jmargocubs/feather-apps/releases/tag/kyro-x-ios-v1.0.166-build21)
were verified to have just the named IPA and checksum as release assets.
That does not establish whether a separate equivalent source offer exists;
none was verified for these builds. These links predate this audit.

Inventory every listed binary by asset/hash and match it to its provenance,
exact source and linked dependencies. Counsel and the owner should review a
retroactive matching-source offer and notice repair for those whose exact
inputs can be recovered, and handling of unresolved builds and prior
recipients. Do not attach a current source tree to an older binary or assume
unlisting cures prior obligations. No prior listings or assets were changed.

## Performance boundary

The previous host batch measured the remaining launch and navigation proxies
and stopped speculative tuning. Keep Build 22, Build 14 seek, Build 18 search
and the five local performance batches. The next meaningful evidence is
owner-run iPhone first-frame, scrolling/thermal/retention and seek landing
data after the release gate, not another unmeasured production rewrite. This
audit changes no app, engine, matching, or playback behavior.
