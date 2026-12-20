#!/usr/bin/env bash
# Mutant replay shard 2 of 4 for scripts/review/pre_review_checklist.sh (own unit of the full-suite runner, own timeout).
# Runs tests/test_pre_review_checklist.sh with PRC_MODE=mutants PRC_SHARD=2/4; the baseline scenarios are another unit.
# The E* equivalent controls are shared out round robin, so every shard holds at least one. See docs/scripts/pre_review_checklist.md (Tests).
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PRC_MODE=mutants PRC_SHARD=2/4 exec bash "$HERE/test_pre_review_checklist.sh" "$@"
