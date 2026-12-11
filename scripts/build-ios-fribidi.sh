#!/bin/bash
# Build FriBidi 1.0.14 (ios-arm64 static library) directly from the pinned
# SwiftLibass source tree using Xcode's iphoneos toolchain and Meson/Ninja,
# then install it into fribidi.xcframework/ios-arm64/libfribidi.a.
#
# Usage:
#   scripts/build-ios-fribidi.sh <path-to-extracted-swift-libass>
set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"

libass_dir="${1:?usage: build-ios-fribidi.sh <path-to-swift-libass>}"
libass_dir="$(cd "$libass_dir" && pwd -P)"
fribidi_src="$libass_dir/.source/ffmpeg-kit/src/fribidi"
xcf_slice="$libass_dir/Libraries/XCFrameworks/fribidi.xcframework/ios-arm64"
output_lib="$xcf_slice/libfribidi.a"

if [[ ! -f "$fribidi_src/meson.build" ]]; then
  printf 'Missing pinned FriBidi source at %s\n' "$fribidi_src" >&2
  exit 1
fi
if [[ ! -d "$xcf_slice" ]]; then
  printf 'Missing fribidi.xcframework ios-arm64 slice at %s\n' "$xcf_slice" >&2
  exit 1
fi

sdk_path="$(xcrun --sdk iphoneos --show-sdk-path)"
sdk_version="$(xcrun --sdk iphoneos --show-sdk-version)"
cc_bin="$(xcrun --sdk iphoneos --find clang)"
ar_bin="$(xcrun --sdk iphoneos --find ar)"
strip_bin="$(xcrun --sdk iphoneos --find strip)"
cc_version="$("$cc_bin" --version | head -n 1)"

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

cross_file="$scratch/ios-arm64.ini"
cat > "$cross_file" <<EOF
[binaries]
c = '$cc_bin'
ar = '$ar_bin'
strip = '$strip_bin'

[built-in options]
c_args = ['-arch', 'arm64', '-isysroot', '$sdk_path', '-miphoneos-version-min=15.0', '-O2']
c_link_args = ['-arch', 'arm64', '-isysroot', '$sdk_path', '-miphoneos-version-min=15.0']

[host_machine]
system = 'darwin'
subsystem = 'ios'
kernel = 'xnu'
cpu_family = 'aarch64'
cpu = 'arm64'
endian = 'little'
EOF

build_dir="$scratch/build"
run_meson() {
  if command -v meson >/dev/null 2>&1 && command -v ninja >/dev/null 2>&1; then
    meson setup "$build_dir" "$fribidi_src" \
      --cross-file "$cross_file" \
      --buildtype=release \
      --default-library=static \
      -Db_ndebug=true \
      -Ddeprecated=true \
      -Ddocs=false \
      -Dbin=false \
      -Dtests=false >/dev/null
    meson compile -C "$build_dir" >/dev/null
  elif command -v uv >/dev/null 2>&1; then
    # Positional arguments are expanded by the inner shell, not the outer shell.
    # shellcheck disable=SC2016
    uv run --no-project --with meson --with ninja sh -c '
      meson setup "$1" "$2" \
        --cross-file "$3" \
        --buildtype=release \
        --default-library=static \
        -Db_ndebug=true \
        -Ddeprecated=true \
        -Ddocs=false \
        -Dbin=false \
        -Dtests=false >/dev/null &&
      meson compile -C "$1" >/dev/null
    ' sh "$build_dir" "$fribidi_src" "$cross_file"
  else
    printf 'Neither meson/ninja nor uv was found on PATH.\n' >&2
    exit 1
  fi
}

run_meson

built_lib="$build_dir/lib/libfribidi.a"
if [[ ! -f "$built_lib" ]]; then
  printf 'FriBidi build did not produce %s\n' "$built_lib" >&2
  exit 1
fi

archs="$(xcrun lipo -archs "$built_lib")"
if [[ "$archs" != "arm64" ]]; then
  printf 'Expected thin arm64 static library, got: %s\n' "$archs" >&2
  exit 1
fi
if ! xcrun otool -l "$built_lib" | grep -Ec 'platform (IOS|2)' >/dev/null; then
  printf 'Expected iOS device Mach-O objects in %s\n' "$built_lib" >&2
  exit 1
fi

cp "$built_lib" "$output_lib"
sha="$(shasum -a 256 "$output_lib" | awk '{print $1}')"

python3 - "$sdk_version" "$cc_version" "$sha" "$output_lib" <<'PY'
import json, sys
print(json.dumps({
    "library": "fribidi",
    "version": "1.0.14",
    "target": "ios-arm64",
    "minos": "15.0",
    "iphoneos_sdk": sys.argv[1],
    "compiler": sys.argv[2],
    "sha256": sys.argv[3],
    "output": sys.argv[4],
}, indent=2))
PY
