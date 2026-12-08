# Rooms Build 15 private packaging

The application archive was built from `4b4538a4433bb7e75d5130e39b024ad7561b28cd`.
The packaging-only revision that adds this record does not change the
application, dependency inputs, entitlements, or archive.

## Cause and correction

All nine embedded dynamic Aether media frameworks (avcodec, avfilter,
avformat, avutil, dav1d, swresample, swscale, zimg, zvbi) had a vendor
ad-hoc Mach-O signature and an accompanying `_CodeSignature/CodeResources`
seal. Apple's strict verification rejected every seal: the embedded
frameworks no longer carried developer headers and module maps listed in it.
The executables were byte-identical to those in the owner-tested Build 14 IPA,
which also carried the obsolete seals and, separately, AppleDouble metadata.
The Build 15 packager correctly rejected the signature directories instead of
passing them through as unsigned.

For the clean unsigned Build 15 archive, run:

```sh
python3 scripts/ci/rooms-ipa.py Kyro-X-iOS-v1.0.166-Build15-Unsigned.ipa \
  --app path/to/KyroX.xcarchive/Products/Applications/Silo.app \
  --normalize-aether-signatures
python3 scripts/ci/rooms-ipa.py Kyro-X-iOS-v1.0.166-Build15-Unsigned.ipa
python3 scripts/ci/rooms-ipa.test.py
```

The opt-in path checks framework identity, ad-hoc signature state, and
resource-seal failure in a disposable app copy. Apple's `codesign` removes
the Mach-O signature and its CodeResources file; the tool removes only the
empty signature directory. The original archive is unchanged. Valid seals,
unexpected layouts, and signatures elsewhere are not exempt from the
unchanged ZIP validator. The archived iOS frameworks use a flat layout with
no symlinks. The IPA remains unsigned and requires the owner's sideload
signing process.

Use the [physical acceptance checklist and provider diagnostics](BUILD15-CATCHUP-DVR.md)
for private testing. Local DVR stays disabled.
