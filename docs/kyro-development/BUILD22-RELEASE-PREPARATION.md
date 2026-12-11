# Build 22: local packaging and public release inputs

The Build 22 owner build and the public release are separate. The former
uses the consolidated local tree with Reliability Batches 01–07 and the
Sports schedule fix. The latter must use the exact reviewed distributable
inputs; changing artwork or other build inputs to clear rights requires a
new corresponding binary, not a source attachment to a different IPA.

## Owner build delivered

- Generic iOS Release compile passed (`-jobs 2`, Xcode 27.1 build 27A9275).
  Starting and ending main commit: `1f80b5c067b0965e1c8f72bd62971ee14b9b46e2`.
  The build used the local app-source delta on that commit; no source commit
  or tag was created. The scoped app-input working diff SHA-256 was
  `9168e26dfbeca9f2029aac46ab932b6145aff297b217fe52288fec78d749003f`.
- `Kyro-X-iOS-v1.0.166-Build22-Unsigned.ipa`: 61,829,732 bytes; bundle
  `com.cubbiestream.kyro.rooms`; iOS 18.0+; unsigned arm64. ZIP integrity,
  13 Mach-O checks and the redacted app-bundle scan passed. SHA-256:
  `402d3fdf53ecdbea2510ab26b9eaae9370f90aa4b7fee9c2c576a41afc1d1d7e`.
- The IPA exceeds the T3 single-file cap. Both exact file parts were uploaded
  and sent successfully; joining them reproduced the IPA hash. Use the
  [owner-run device checklist](IPHONE-PERFORMANCE-ACCEPTANCE.md) after re-signing.
  No device or simulator was used, and no public release was created.

## Catalog fix

The latest remote [validation run](https://github.com/jmargocubs/feather-apps/actions/runs/48805975472)
at `e47f9683f51a83bef0270cc0a8ccc8ccd8de64de` already had the new asset name.
The remaining assertion expected `kyro-rooms-ios-v1.0.166-build1-exp4`
instead of `kyro-x-ios-v1.0.166-build1`. The
[one-line tag fixture patch](../../artifacts/feather-apps-kyro-ios-catalog-tag-fixture.patch)
passed both schema checks and all 24 CI-equivalent tests in an isolated
copy of that commit. The owner's dirty catalog checkout was left alone.
The catalog team then landed the fix at `66af55b99a171509d310c663b4f4e34a85dc57c5`;
[Validate](https://github.com/jmargocubs/feather-apps/actions/runs/48807278885)
and [Deploy Pages](https://github.com/jmargocubs/feather-apps/actions/runs/48807278959)
both passed. The live iOS listing still leads with Build 21.

## Source and dependency materials prepared

- `stage-kyro-source.py` copied 1,029 explicitly selected files into a private
  review tree with a content manifest. Included the synthetic playback URL
  replacements and four neutral radio image sets. The 12 scan hits matched
  exact reviewed file/rule/content digests for local defaults, a backup field
  name, and a CryptoKit type declaration; no generic scanner rule was disabled.
  This was a source-only candidate, not a complete app export: build resources,
  remaining assets and their provenance still need to be completed.
- `package-release-source.py --kyro-native-only` produced the patched
  AetherEngine and exact FFmpegBuild source set. The builder's recorded script
  and patch hashes matched. The archive also has exact source commits for
  FFmpeg, dav1d, zimg and libzvbi, plus the upstream notices and recipe.
- `--kyro-subtitle-only` produced SwiftLibass and SwiftAssRenderer at their
  locked revisions, the pinned native builder and editable sources for the
  six native libraries, including FriBidi. Neither mode copied private app
  source or claimed that a recipient relink had been exercised.

| Local material | SHA-256 |
|---|---|
| `Kyro-native-media-source-9c87af0231fd.tar.gz` | `bda4db1afe66cde4ae42e29bc89e0593213ffe94e518e0d31825289b32dfcb2f` |
| `Kyro-subtitle-source-6513c488e377.tar.gz` | `5cf983afc608b5bb8db16b870945807de3f89da45e508239f76ec8942ef05342` |

## Exact owner IPA: publication hold

- The existing IPA passed the read-only release verifier again. The scoped
  `git diff HEAD -- iosApp/iosApp iosApp/project.yml` hash also still
  matches the build record. That only corroborates the tracked app delta:
  it does not identify all resources, package artifacts, or build inputs.
- The local review inventory has 1,019 unchanged files and 10 overlays
  that differ from the private tree or are absent from it. The four neutral
  radio image sets replace build inputs. The IPA's compiled asset catalog
  contains the radio image sets and Kyro icon/wordmarks, Silo wordmark,
  Letterboxd and TMDB marks. The review tree does not carry the complete
  resource set or `Package.resolved`. It cannot be offered as the source
  that produced this IPA. Keep Build 22 private; do not overwrite its bytes.
- The app executable dynamically links all nine `AetherLib*` frameworks.
  The IPA contains the FriBidi, AetherEngine, FFmpegBuild, Swift wrapper and
  other license texts, but its bundled overview still describes
  IssueReporting 1.13.1 (the lock has Swift Issue Reporting 2.1.0).
  `SiloSourceURL` is unset, and the in-app resolver falls back to upstream
  Silo, not a matching Kyro archive. Fix the bundled notice and the
  iOS source pointer in the reviewed public candidate, and verify both
  in its output.
- The two existing dependency archive hashes match the recorded checksums.
  The subtitle archive contains no app; its older generic rebuild guide
  incorrectly describes one. Future dependency archives use the
  [iOS recipient procedure](../../scripts/ci/REBUILD-KYRO-IOS.md), which
  explains why the stock XcodeGen hook rejects a modified AetherEngine and
  how to prove which local objects were linked. The archive is still not
  exact provenance for the shipped SwiftLibass prebuilts. No clean
  recipient baseline or modified-library relink was run for Build 22.
- Local staging and IPA fixture checks passed, as did the dependency
  packager checks and the new Kyro subtitle-guide test. The inherited
  source-proof suite fails closed at `Incomplete locked package graph`:
  the iOS lock has nine remote pins, but the helper expects ten. Its proof
  also does not describe the local patched AetherEngine. Do not bypass this
  by dropping the graph check or adding a dummy pin; any Kyro proof must
  bind the real lock and local engine inputs to the offered archive.

## What remains for a public build

- Preserve or replace app icon/wordmark assets using documented rights. Omit
  macOS/tvOS and unused Silo branding from the iOS candidate; use the radio
  replacements. Retain required TMDB attribution only with verified official
  artwork, and use Letterboxd text if the image's origin cannot be verified.
  The iOS TMDB and four radio logo files match the blobs in tvOS checkpoint
  `ec3cd3c7`, which records their origins. This is provenance evidence, not
  clearance for all iOS assets or for all uses of the marks.
- Complete the exact staged input list with necessary project files, approved
  assets and notices. Record the remaining SwiftPM inputs and native binary
  hashes and rebuild the subtitle libraries from recorded source rather than
  relying on the prebuilt provenance gap. Build from the reviewed inputs
  alone and verify both the recipient baseline and the modified FriBidi and
  AetherEngine relink. Then package a separately numbered iOS IPA from those
  inputs and keep the source offer, notices and installer guidance alongside it.
- No public source archive or IPA was published during preparation.
