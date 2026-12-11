# Rebuild and relink Kyro X for iOS

When packaged via `--kyro-subtitle-only`, this subtitle archive contains
**dependency inputs only**, not an app, matching-source offer, or completed
relink proof; use it with the approved matching iOS app snapshot, its SwiftPM
lock and the separate native-media source archive, and verify all three archive
checksums. When packaged as a unified release archive
(`Kyro-X-iOS-v<version>-Build<build>-Source.tar.gz`), `app/`, `packages/`
(including the patched `AetherEngine`, `swift-libass` with its pinned native
builder and six library sources, `swift-ass-renderer`, and all resolved SwiftPM
pins), `upstream/` (FFmpeg, dav1d, zimg, libzvbi), `kyro-patches/`, and
`revisions.json` are already assembled under one root. The upstream SwiftLibass
prebuilts have no exact build manifest; matching the documented source tags
does not establish how the prebuilts were produced, so Kyro X iOS releases
rebuild `fribidi.xcframework/ios-arm64/libfribidi.a` directly from the included
pinned FriBidi 1.0.14 source before linking the app.

1. Unpack the release source archive (or the allowlisted app and dependency
   archives) into a fresh writable directory without access to the private
   checkout, signing files or old package caches. Record the Xcode, SDK and
   XcodeGen versions and all resolved dependency revisions and artifact hashes.
   Any additional dependencies or tooling must come from recorded public inputs;
   do not let a build fetch unpinned sources.
2. In the extracted `app/iosApp/project.yml`, route `AetherEngine` to the
   already patched `../../packages/AetherEngine` tree. Remove the iOS recipient
   spec's `preGenCommand` that runs `prepare-aether-audio-engine.sh`: it expects
   a Git checkout with exactly the pinned tree and rejects intentional edits. Do
   not apply the app's Kyro patches again. Route `SwiftLibass` and
   `SwiftAssRenderer` to `../../packages/swift-libass` and
   `../../packages/swift-ass-renderer` with local `path:` entries in place of
   their remote pins. In `packages/swift-ass-renderer`, point its Swift package
   manifests (`Package.swift`, `Package@swift-5.10.swift`,
   `Package@swift-6.0.swift`) at `.package(path: "../swift-libass")` so it
   resolves the same local SwiftLibass as the app. Verify the generated project
   and resolution.
3. Rebuild the iOS arm64 FriBidi static library from the supplied pinned source
   (`packages/swift-libass/.source/ffmpeg-kit/src/fribidi`) into
   `packages/swift-libass/Libraries/XCFrameworks/fribidi.xcframework/ios-arm64/libfribidi.a`
   with `bash app/scripts/build-ios-fribidi.sh packages/swift-libass` (uses
   Xcode's `iphoneos` SDK `clang` plus `meson`/`ninja` on `PATH` or via `uv`).
   To rebuild all six subtitle XCFrameworks across every Apple platform instead,
   run `sh build-local.sh` inside `packages/swift-libass` with the pinned
   builder's documented tools (which skips the upstream checkout and preserves
   editable library sources). For a public candidate, link the verified
   source-built `libfribidi.a` artifact rather than claiming provenance for the
   old prebuilt library from its version number.
4. Generate the iOS project with `xcodegen generate`. Build scheme `Silo`
   in Release for `generic/platform=iOS`, with `-jobs 2`,
   `CODE_SIGNING_ALLOWED=NO`, `LD_GENERATE_MAP_FILE=YES`, and
   `STRIP_INSTALLED_PRODUCT=NO` for the evidence build; no simulator or
   device is needed for this compile/link check. Capture the actual link map
   and the arm64 output hashes. This is the unmodified baseline. Only for a
   public candidate, pass `SILO_SOURCE_URL` at build time with the exact HTTPS
   URL of its matching source archive and verify that `SiloSourceURL` in the
   built `Info.plist` matches. Private builds leave this setting empty.
5. In that same extracted source layout, add distinct harmless markers to a
   FriBidi function and a patched engine function that the iOS app links.
   Give the markers external symbol names and reference them from live code
   so they survive dead stripping. Rebuild the subtitle XCFrameworks as above,
   then rebuild the app. Verify the unstripped executable and linker map from
   each build together:

   ```sh
   python3 scripts/ci/verify-kyro-relink.py baseline/Silo baseline/Silo.map \
     modified/Silo modified/Silo.map \
     --fribidi _kyro_recipient_fribidi_probe \
     --aether _kyro_recipient_aether_probe
   ```

   Retain the JSON evidence with the actual dependency archive digests and
   rebuild log. The tool checks both marker addresses and the library objects
   that own the symbols; a changed binary hash alone does not prove relinking.
   Keep the raw maps local because they can contain workstation paths.

For modified app installation, use your own iOS signing identity and
compatible sideload tooling; the original signing identity and profiles are
not included or required for the unsigned build. Unsigned compilation does
not establish that an app was installed or run. The original or modified app
must not be distributed from these dependency archives alone.
