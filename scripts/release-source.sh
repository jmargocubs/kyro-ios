#!/bin/bash
# Build, scan, and optionally upload the complete Corresponding Source archive
# for a Kyro X iOS release.
#
#   scripts/release-source.sh <release-tag> --version <version> --build <build> \
#       [--repo jmargocubs/feather-apps] [--output-dir artifacts] [--cache-dir artifacts] [--no-upload]
set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"

root="$(cd "$(dirname "$0")/.." && pwd -P)"
tag="${1:?usage: release-source.sh <release-tag> --version <version> --build <build> [--repo owner/name] [--output-dir dir] [--cache-dir dir] [--no-upload]}"
shift

repo="jmargocubs/feather-apps"
version=""
build=""
out_dir=""
cache_dir=""
upload=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) repo="$2"; shift 2 ;;
    --version) version="$2"; shift 2 ;;
    --build) build="$2"; shift 2 ;;
    --output-dir) out_dir="$2"; shift 2 ;;
    --cache-dir) cache_dir="$2"; shift 2 ;;
    --no-upload) upload=0; shift ;;
    *) printf 'unknown option: %s\n' "$1" >&2; exit 64 ;;
  esac
done

if [[ -z "$version" || -z "$build" ]]; then
  printf 'release-source.sh requires --version and --build\n' >&2
  exit 64
fi
expected_tag="kyro-x-ios-v${version}-build${build}"
if [[ "$tag" != "$expected_tag" ]]; then
  printf 'Tag %s does not match expected %s\n' "$tag" "$expected_tag" >&2
  exit 64
fi

git -C "$root" diff --quiet HEAD -- || {
  printf 'Commit tracked changes first: the archive must match the exact committed IPA source.\n' >&2
  exit 1
}

cleanup_out=0
if [[ -z "$out_dir" ]]; then
  out_dir="$(mktemp -d)"
  cleanup_out=1
else
  mkdir -p "$out_dir"
  out_dir="$(cd "$out_dir" && pwd -P)"
fi

scan="$(mktemp -d)"
cleanup() {
  rm -rf "$scan"
  if [[ "$cleanup_out" -eq 1 ]]; then
    rm -rf "$out_dir"
  fi
}
trap cleanup EXIT

packager_args=("$out_dir" --kyro-ios-release --version "$version" --build "$build")
if [[ -n "$cache_dir" && -d "$cache_dir" ]]; then
  packager_args+=(--cache-dir "$cache_dir")
fi

archive="$(uv run --no-project --python ">=3.12" python "$root/scripts/ci/package-release-source.py" "${packager_args[@]}" | tail -n 1)"
[[ -f "$archive" ]] || { printf 'packager produced no archive\n' >&2; exit 1; }

tar -xzf "$archive" -C "$scan" \
  "Kyro-X-iOS-v${version}-Build${build}-Source/app" \
  "Kyro-X-iOS-v${version}-Build${build}-Source/revisions.json" \
  "Kyro-X-iOS-v${version}-Build${build}-Source/REBUILD.md"

app="$scan/Kyro-X-iOS-v${version}-Build${build}-Source/app"
[[ -d "$app" ]] || { printf 'missing app/ directory in %s\n' "$archive" >&2; exit 1; }

(
  cd "$app"
  gitleaks dir --no-banner --redact --exit-code 1 \
    --gitleaks-ignore-path "$root/.gitleaksignore" .
)

if rg --pcre2 -l --hidden -g '!.gitleaksignore' \
    '/Users/(?!alice/|person/)[^/[:space:]<>]+/|@[^[:space:]]*MacBook[^[:space:]]*\.local|paolazanetti|jmargocubs@gmail' \
    "$app"; then
  printf 'Refusing paths or identifiers containing local workstation information.\n' >&2
  exit 1
fi

for pattern in Local.xcconfig .env '*.p8' '*.p12' '*.mobileprovision' '*.cer' '*.ipa'; do
  if find "$app" -name "$pattern" -print -quit | grep -q .; then
    printf 'Refusing: prohibited file matching %s is present in the archive\n' "$pattern" >&2
    exit 1
  fi
done

(
  cd "$(dirname "$archive")"
  shasum -a 256 "$(basename "$archive")" > "$(basename "$archive").sha256"
)
printf 'archive: %s\n' "$archive"
cat "$archive.sha256"

if [[ "$upload" -eq 1 ]]; then
  gh release upload "$tag" "$archive" "$archive.sha256" -R "$repo" --clobber
  printf 'uploaded to https://github.com/%s/releases/tag/%s\n' "$repo" "$tag"
fi
