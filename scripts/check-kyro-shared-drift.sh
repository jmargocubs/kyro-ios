#!/bin/bash
# Compare committed blobs; never read or modify the other worktree.
set -euo pipefail
cd "$(dirname "$0")/.."
ios=$(git rev-parse --verify "${1:-kyro/ios}^{commit}")
tvos=$(git rev-parse --verify "${2:-kyro/tvos}^{commit}")
manifest=docs/kyro-development/cross-platform-audit/shared-files.txt
failed=0
count=0
while IFS= read -r path; do
    case "$path" in '' | \#*) continue ;; esac
    ((count+=1))
    a=$(git rev-parse --verify "$ios:$path" 2>/dev/null) || a=''
    b=$(git rev-parse --verify "$tvos:$path" 2>/dev/null) || b=''
    if [[ -z "$a" || -z "$b" || "$a" != "$b" ]]; then
        printf 'DRIFT (or absent): %s\n' "$path"
        failed=1
    fi
done < "$manifest"
test "$count" -gt 0
printf 'Checked %s declared paths (iOS %s / tvOS %s).\n' "$count" "$ios" "$tvos"
exit "$failed"
