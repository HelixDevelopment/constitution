#!/usr/bin/env bash
# tests/context/test_consumer_mode_shapes.sh
#
# Purpose : table-driven shape suite for scripts/context/consumer_mode.sh (context-efficiency WP12 follow-ups, round 2): 161
#           hook-command shapes executed with bash and compared with the `check` verdict (never accepted unless the hook ran; accepted
#           exactly for the closed templates), 36 markdown fence shapes compared with CommonMark, the exact-match table cases and the
#           registered-path existence cases (F2). It is the oracle of the structural fix: a shape the script gets wrong fails here.
# Usage   : bash tests/context/test_consumer_mode_shapes.sh [path-to-consumer_mode.sh]   (a mutant copy may be passed)
# Inputs  : tests/context/fixtures/consumer_shapes.py and consumer_shapes_data.py, the script under test.
# Outputs : one "ok"/"FAIL" line per case and "RESULT: P passed, F failed".
# Exit    : 0 all pass | 1 a case failed | 2 environment.
# Side-effects: one sandbox under TMPDIR (env -i, temporary HOME), removed at the end. No real project or HOME is touched.
# Deps    : bash, python3, jq, nice.
# Cross-refs: docs/superpowers/plans/2026-12-24-context-efficiency.md (WP12), docs/scripts/test_consumer_mode_shapes.md, §11.4.224.
# Classification: universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
CM="${1:-$REPO/scripts/context/consumer_mode.sh}"
[ -f "$CM" ] || { echo "FAIL consumer_mode.sh missing: $CM"; echo "RESULT: 0 passed, 1 failed"; exit 1; }
SB="$(mktemp -d "${TMPDIR:-/tmp}/cshapes_sb.XXXXXX")" || exit 2
case "$SB" in /*/cshapes_sb.*) ;; *) echo "env error: bad sandbox" >&2; exit 2 ;; esac
trap 'rm -rf -- "${SB:?}"' EXIT
mkdir -p "$SB/home"
env -i PATH=/usr/bin:/bin HOME="$SB/home" TMPDIR="$SB" LC_ALL=C python3 -I "$HERE/fixtures/consumer_shapes.py" "$CM"
