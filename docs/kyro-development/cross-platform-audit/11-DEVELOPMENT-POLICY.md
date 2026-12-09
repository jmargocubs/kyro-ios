# 11 · Proposed cross-platform development policy

A lightweight workflow that keeps the two permanent worktrees independent but
stops a fix from being lost or a rejected idea from returning. It creates **no
new branches, worktrees or agents**.

## 1. One product-level feature inventory

Maintain this audit's matrix (`feature-parity.json` / `.csv`) as the single
product-level inventory. Every feature that a user can notice in either client
gets one row, regardless of platform. Update the row when behaviour changes.

## 2. Separate platform acceptance records

Acceptance stays per device and per platform. Never mark tvOS accepted because
iOS passed, or vice versa. Record: build, commit, SHA-256, device, checklist
result, and open items. This already exists in each repo; keep it.

## 3. Cross-platform impact assessment for every change

For each user-noticeable change, the author answers four questions in the
change description:

1. Does this change a feature in the parity matrix?
2. Is the other platform already equivalent, missing, or different?
3. Does the change touch a protected area (iOS Build 14 playback; tvOS focus
   graph/engine pin)?
4. Is the follow-up: port, share, defer, or intentionally separate?

Keep this to a few lines. It is a record, not a gate.

## 4. Shared bug-fix tracking

When a bug is fixed on one platform, add a short entry to a shared list in this
directory (or a tracked section in each repo's development docs) with:
symptom, platform fixed, other-platform status (`equivalent`, `needs port`,
`not applicable`), and the commit. This is the mechanism that prevents "fixed
on iOS, forgotten on tvOS".

## 5. Explicit porting decisions

Use the direction vocabulary in 03:
`Port iOS to tvOS`, `Port tvOS to iOS`, `Share underlying implementation`,
`Keep separate`, `Improve both independently`, `Already equivalent`, `Defer`,
`Investigate further`.

Every port must state its complexity, regression risk, priority and dependency,
exactly as in 09.

## 6. Protected functionality rules

- **iOS Build 14 playback is protected.** No cross-platform change may alter
  the protected seek/catch-up files or the state machine without a separate,
  owner-approved change and the Build 14 comparative checks.
- **The two AetherEngine pins are protected.** Change engines only via a
  dedicated, separately reviewed experiment.
- **tvOS focus graph is protected.** Follow `docs/tvos-focus.md`; do not mix
  row-level focus with manual mutation.
- **Rejected work stays rejected** (see 07 §5).

## 7. Platform-specific design rules

- **iOS:** compact, native, touch-oriented, no oversized hero, efficient space.
- **tvOS:** remote-oriented, focus-driven, cinematic, viewing-distance aware.
- Shared functionality does **not** require identical interfaces.

## 8. Shared regression scenarios

Where the *model* is shared, run the same scenario on both:
- APIv2 contract fixtures.
- EPG timestamp parsing.
- Subtitle ASS/sidecar/sync.
- Pairing crypto.
- Settings transport and migrations.
- Sports stream matching (input → accepted set), even if ordering differs.

Do not force shared UI snapshots.

## 9. Independent physical-device acceptance

Each platform keeps its own device checklist. Cross-platform work is not
"done" until each platform's own checklist is recorded. The Sports Hub
unexpected-pause check and the tvOS Experimental 11 radio checklist remain open
until the owner runs them.

## 10. Coordinated roadmaps

Publish both roadmaps side by side (see 10) at each milestone. The iOS roadmap
stays owner-led (Build 17/18/19); tvOS milestones are proposed and accepted
separately.

## 11. Shared-file declaration

Maintain a manifest of files that must be byte-identical (start with the
"strongly shared" list in 08). A host script compares the two checkouts and
fails on drift. Add files to the manifest only after they are actually
reconciled.

## 12. What this policy deliberately avoids

- New worktrees, branches-as-worktrees, or per-thread branches.
- A shared framework target before the simple manifest proves value.
- Forcing identical UI.
- Blocking a platform's release on the other platform's acceptance.
- Silently expanding a performance milestone into a cross-platform rewrite.
