#!/bin/bash
# Compare committed blobs; never read or modify the other worktree.
set -euo pipefail
cd "$(dirname "$0")/.."
ios=$(git rev-parse --verify "${1:-kyro/ios}^{commit}")
tvos_repo=${3:-.}
tvos=$(git -C "$tvos_repo" rev-parse --verify "${2:-kyro/tvos}^{commit}")
manifest=docs/kyro-development/cross-platform-audit/shared-files.txt
if [[ -n "${4:-}" ]]; then
    paths=$(git show "$4:$manifest")
else
    paths=$(<"$manifest")
fi
failed=0
count=0
while IFS= read -r path; do
    case "$path" in '' | \#*) continue ;; esac
    ((count+=1))
    a=$(git rev-parse --verify "$ios:$path" 2>/dev/null) || a=''
    b=$(git -C "$tvos_repo" rev-parse --verify "$tvos:$path" 2>/dev/null) || b=''
    if [[ -z "$a" || -z "$b" || "$a" != "$b" ]]; then
        printf 'DRIFT (or absent): %s\n' "$path"
        failed=1
    fi
done <<< "$paths"
test "$count" -gt 0
printf 'Checked %s declared paths (iOS %s / tvOS %s).\n' "$count" "$ios" "$tvos"
exit "$failed"
