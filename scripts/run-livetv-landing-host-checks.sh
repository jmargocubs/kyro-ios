#!/bin/bash
# Exact Build 27 landing source contract; Guide and channel-browser bodies stay outside it.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${1:-} == --behavior-only ]]; then shift; fi
python3 scripts/ci/check-livetv-landing.py "$@"
