# Packaging, publishing, and workflow reference (nonbinding)

Nonbinding reference documentation, preserved from earlier AGENTS.md
prescriptive mandates during the 2026-12-11 simplification. This file
is knowledge, not standing instructions: it does not mandate
destinations, methods, cadence, or workflow, and it does not authorize
any new publishing destination or public release. Standing
authorization boundaries remain in AGENTS.md (routine unsigned local
builds/packaging/delivery to the owner are authorized; public
publishing requires explicit owner authorization for the specific
release; never bypass push guards, never force-push, keep private
history and credentials private).

## Packaging and publishing mechanics (as previously practiced)

Artifact naming convention (historical): future artifacts use
`Kyro-X-iOS-v[version]-Build[number]-Unsigned.ipa` (tvOS:
`Kyro-X-tvOS-v[version]-Build[number]-Unsigned.ipa`). Historical
Rooms/Marquee/Experimental terms may remain in immutable reports,
tags, and internal identifiers, but not new routine labels or app
display names.

Verify an IPA's bundle, version/build, minimum OS, arm64, unsigned
state, ZIP integrity, SHA-256 and privacy before delivery. Public
publishing previously additionally required a reviewed exact source
offer, dependency notices/source and a verified relink path, asset
rights, and passing catalog validation; publish only reviewed source
from an isolated snapshot, preserving the private repository. Nullsign
was the default public channel (not the only delivery route). For an
owner test, the verified unsigned Release build was packaged locally
and the exact IPA given to the owner through an available authorized
channel, reusing a verified artifact rather than rebuilding to deliver
it; owner acceptance still requires a separate physical test.

## Upstream Silo cross-client parity workflow (nonbinding)

Silo has four clients: Apple (this repository), Android
(`silo-android`), Roku (`silo-roku`), and Web (`silo-server`, under
`web/`). The former practice was: a user-noticeable change in one
client was not done until each other client was handled or ruled out
with the reason noted; otherwise open a parity issue in that client's
repository at minimum (search first, title
`Parity: <behavior> (from Silo-Server/silo-apple#NNN)`, link the PR
and implementing code; Issues, not Discussions → Ideas), opening
parity issues when the PR opens and listing outcomes on the PR's
`Other clients:` line. Also open a PR there when the client can be
built/verified and its contribution rules allow it; ask the developer
before opening a PR in another repository.

## Pull-request evidence workflow (upstream Silo practice, nonbinding)

Former practice: every PR must include evidence. A user-visible
change showed before-and-after captures of the same screen with the
same data (per `CONTRIBUTING.md#show-visible-changes`), a short
recording when motion/timing/focus matters, and captures for each
reachable device (iPhone, iPhone Duo folded/open, iPad, Mac, Apple
TV) or why a device is unaffected; a change nobody sees showed steps
run, build/commit, and trimmed test results. Evidence was attached
under the PR body's `Evidence:` heading or published with
`npx @silo-server/evidence publish <folder> --pr <number>` (only Silo
maintainers and the PR author can open a published page; GitHub has
no API for attaching PR images). Check media for private information
before GitHub; when publishing exits 4, ask the developer to run
`npx @silo-server/evidence login`; never approve that login or read
the saved key. Contribution-gate details previously included:
Conventional Commit titles, `accepted`-label issue linking for
authors without triage/write access, draft/evidence-deadline closing
workflows, and feature ideas in Discussions → Ideas. PR babysitting
previously meant polling checks/reviews after the last push,
verifying bot findings against source, fixing real issues,
dismissing false positives with a reason, staying quiet when nothing
new appeared, and stopping when the latest commit was green.

## Historical provenance (record, not instructions)

- iOS migration ancestor: Build 18 at
  `5c3f0e8851d23adfba0ef353b8a4861a7c2081cc`
  (tag `kyro-ios-v1.0.166-build18-dev`). Build 14
  (`kyro-ios-v1.0.166-build14-dev` at
  `9512456956af84adad9c0fb1571d80d93e59eed9`) was the last
  owner-confirmed playback baseline. Rooms Build 15 audit starting
  commit `18ed317e1099301906d3ea745f5c7bf30483b10c`; Build 15 approved
  only for private physical-device testing.
- tvOS migrated development checkpoint: Build 12 at
  `d5247de41862c5c029361ac2b2dc6a833fb3e642`. Packaging and physical
  acceptance of that checkpoint were not established by the migration;
  prior release records are preserved separately (see RELEASES.md /
  ROADMAP.md release-state ledger).
