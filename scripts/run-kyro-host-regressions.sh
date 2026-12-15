#!/bin/bash
# Current host suites plus historical fixture suites still applicable to this tree.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
failed=()
passed=0
run_suite() {
    local suite=$1
    shift
    printf '\n=== %s ===\n' "$suite"
    if "$@"; then
        ((passed+=1))
    else
        failed+=("$suite")
    fi
}
for suite in scripts/run-*-host-checks.sh; do
    case "$suite" in
        # Already run by Build 14's Live TV chain.
        *build12-livetv*|*build165-livetv*|*build166-livetv*|*livetv-failure*|*build165-host*) continue ;;
        # This release snapshot asserts the obsolete Build 138 version stamp.
        *build138-host*) continue ;;
        # Build 17's immutable source snapshot predates Radio changes.
        # Build 18 checks the protected subtrees and the additive boundaries.
        *build17-runtime-parity*) continue ;;
        # Require external, untracked feed captures.
        *build158-host*|*build159-host*) continue ;;
    esac
    if [[ "$suite" == *run-build27-protected-host-checks.sh && ( ${1:-} == --guide-build28 || ${1:-} == --corrective-build29 ) ]]; then
        run_suite "$suite" bash "$suite" "$1"
    else
        run_suite "$suite" bash "$suite" --behavior-only
    fi
done
run_suite rooms-ipa-fixtures python3 scripts/ci/rooms-ipa.test.py
printf '\nHost suites: %s passed, %s failed\n' "$passed" "${#failed[@]}"
if (( ${#failed[@]} )); then
    printf 'FAILED: %s\n' "${failed[@]}"
    exit 1
fi
