# Kyro X iOS: source-candidate remediation

The original repository remains private and unchanged remotely. This pass
triaged redacted scan hits, prepared a small export-only overlay, and continued
independent Sports performance work. The overlay is not a public repository,
complete build tree, matching-source archive, or compliance attestation.

## Credential review

Reviewed the source location and context of the 38 filtered historical flags
and mapped the 29 working-tree flags back to files and lines without printing
their values. Most were local storage or cache keys, runtime types, and test
identifiers rather than embedded authentication material. In particular,
the pairing `privateKey` declaration is a CryptoKit type and the constructor
generates it at runtime; it is not a hard-coded private key. CI cache keys
refer to workflow expressions, not embedded tokens. No live credential was
confirmed and no authorization value was tried against a service. All original
history remains private; excluded inputs and non-key privacy concerns are not
cleared by this finding.

Eight historical flags and three current flags appeared on playback fixture
URL lines (multiplicity includes repeated captures or matches on one line).
The inspected URLs were relative routes, with no URL userinfo, and carried
authorization-shaped query parameters. Relative routes do not establish that
the values are harmless. Treat them as captured transport material regardless
of whether the server originally generated them synthetically. The two current
flagged fixtures have export-only copies with explicit synthetic substitutes;
historical variants remain excluded with their private history. Do not infer
compromise or rotate a key based only on a scanner match; escalate only if
verified provenance points to an active credential.

## Prepared replacements and rights decisions

[The overlay helper](../../scripts/ci/prepare-kyro-public-overlays.rb) writes
fresh local scratch outputs without modifying private source or assets. It
replaced one authorization value in each of the two named playback fixtures,
retaining route, query names and shape for test decoding, and generated four
generic radio image sets with original geometric art. The radio export must
use each replacement directory instead of copying in the original proprietary
image. A scan of the **overlay only** found no Gitleaks matches; both JSON files
parsed and all four image sets referenced well-formed SVGs. This is not a
clearance of other fixture fields or the full export.

| Asset or source | Public-candidate treatment |
|---|---|
| SiriusXM, iHeart, Music Choice and Radio Browser logo bundles | Use the prepared neutral radio glyphs rather than relying on rights not verified for the existing assets. Keep factual station names separate from logo rights. [SiriusXM terms](https://www.siriusxm.com/sxm-web-terms-of-use) do not grant reproduction rights merely by accessing the service. |
| Silo icon sets, wordmark and referring UI | The [Silo trademark policy](https://github.com/Silo-Server/silo-apple/blob/main/TRADEMARK.md) permits limited unmodified referential use but excludes its brand art from the source-code license. Exclude Silo identity assets from the fork's branding and unrelated docs/assets. For any required referential use, verify provenance and placement before retaining it. |
| Letterboxd link marks | [Letterboxd's brand page](https://letterboxd.com/about/brand/) permits specified linking and editorial use, not blanket rebranding or commercial endorsement. Retain only the official, verified asset in the permitted link context or use text only. |
| TMDB logo and metadata | [TMDB's FAQ](https://developer.themoviedb.org/docs/faq) requires approved logo and notice when using its API, and distinguishes commercial licensing. Do not silently replace the required credit. Verify the specific terms and asset or omit the affected integration from that candidate. |
| Kyro identity, remaining screenshots and captures, fonts and third-party feeds | Do not export captures and unrelated platform artwork. Preserve documented font licenses. Verify the provenance and redistribution rights of shipped Kyro branding and any provider-derived fixtures that must remain. If the current branding cannot be cleared, use a newly owned mark in the separate candidate; do not assume the code license covers images or captured data. |

## Remaining gate

The overlay precedes an isolated, explicitly reviewed clean-history snapshot.
Do not use `git archive HEAD` as a sanitization step or ship the current private
tree. Resolve required assets and fixtures, scan the **entire** candidate and
complete a fresh recipient rebuild and modified-library relink for FriBidi and
the patched AetherEngine. The [pinned dependency and license inventory](NULLSIGN-SOURCE-DECISION.md)
lists the AGPL/LGPL source, build, notices and relinking prerequisites. Verify
the exact archive and binary pair, candidate catalog validation, and separate
prior-release remediation before opening the gate. No source, repo visibility,
GitHub issue, IPA, or catalog record changed in this pass.
