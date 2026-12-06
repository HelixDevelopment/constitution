#!/usr/bin/env bash
# test_token_proof_determinism.sh — DETERMINISM (§11.4.50): N repeats must produce IDENTICAL canonical results.
#
# A measurement that moves between identical runs is not a measurement. The harness runs the whole workload N times and
# compares a canonical digest of (per-item answers of both arms + both token totals) per repeat:
#   1. a stable endpoint over 3 repeats    -> DETERMINISTIC, rc 0, one digest for every repeat;
#   2. an endpoint whose answer alternates -> DETERMINISM-VIOLATION, rc 2 UNMEASURED (never averaged into a PASS);
#   3. two independent harness invocations -> the same per-item answers (reproducible across processes, not only within one).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"

# Scratch root. $TMPDIR may be a VOLATILE agent scratch directory (this environment sets it to ~/.cache/claude-tmp),
# where a sibling sweep can delete our fixture directory mid-run — measured 2026-12-04: one chaos run lost its mktemp
# dir between two cases and reported a false failure with "No such file or directory". A stable temp root is part of
# the fixture, not an accident of the environment.
TMPDIR="${TP_TMPDIR:-/tmp}"; export TMPDIR
# shellcheck source=lib_assert.sh
. "$HERE/lib_assert.sh"
TP_TMP="$(mktemp -d)"
# shellcheck source=lib_token_proof.sh
. "$HERE/lib_token_proof.sh"
SCRIPT="${TP_SCRIPT_UNDER_TEST:-$REPO/scripts/jev/jev-token-proof.sh}"
[ -f "$SCRIPT" ] || { echo "missing harness: $SCRIPT" >&2; exit 1; }
cleanup() { tp_stop; rm -rf "${TP_TMP:?must be non-empty}"; }
trap cleanup EXIT
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent"; finish; exit 0; }
command -v jq      >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit 0; }
command -v curl    >/dev/null 2>&1 || { assert_skip "curl absent"; finish; exit 0; }

# ---------------------------------------------------------------- 1. a stable endpoint is deterministic
tp_start_stub ok || { echo "stub did not start" >&2; exit 1; }
P="$TP_PORT"; tp_fixture_env "$P"
OUT="$TP_TMP/stable"
bash "$SCRIPT" --out "$OUT" --max-items 3 --repeats 3 --budget-calls 40 > "$TP_TMP/stable.txt" 2>&1
assert_rc 0 "$?" "3 repeats against a stable endpoint exit 0"
assert_eq "DETERMINISTIC" "$(jq -r '.determinism.verdict' "$OUT/summary.json")" "determinism verdict is DETERMINISTIC"
assert_eq "3" "$(jq -r '.determinism.repeats' "$OUT/summary.json")" "the repeat count is recorded in the evidence"
assert_eq "3" "$(find "$OUT" -maxdepth 1 -type d -name 'run*' | wc -l | tr -d ' ')" "one run dir per repeat is kept for audit"
assert_ne "" "$(jq -r '.determinism.canonical_sha256' "$OUT/summary.json")" "the canonical digest is recorded"
sha="$(jq -r '.determinism.canonical_sha256' "$OUT/summary.json")"
assert_eq "1" "$(printf '%s' "$sha" | grep -cE '^[0-9a-f]{64}$')" "the canonical digest is a sha256"

# ---------------------------------------------------------------- 2. an alternating endpoint is a violation
tp_start_stub vary || { echo "vary stub did not start" >&2; exit 1; }
P2="$TP_PORT"; tp_fixture_env "$P2"
OUT2="$TP_TMP/vary"
bash "$SCRIPT" --out "$OUT2" --max-items 3 --repeats 3 --budget-calls 40 > "$TP_TMP/vary.txt" 2>&1
assert_rc 2 "$?" "an endpoint that answers differently per repeat is UNMEASURED (rc 2)"
assert_contains "$TP_TMP/vary.txt" "DETERMINISM VIOLATION" "the violation is named"
assert_eq "DETERMINISM-VIOLATION" "$(jq -r '.determinism.verdict' "$OUT2/summary.json" 2>/dev/null)" "the evidence records the violation"
assert_eq "UNMEASURED" "$(jq -r '.verdict' "$OUT2/summary.json" 2>/dev/null)" "a violation never becomes a measured PASS"

# ---------------------------------------------------------------- 3. reproducibility across processes
tp_start_stub ok || { echo "stable stub did not start" >&2; exit 1; }
P3="$TP_PORT"; tp_fixture_env "$P3"
A="$TP_TMP/rep-a"; B="$TP_TMP/rep-b"
bash "$SCRIPT" --out "$A" --max-items 3 --budget-calls 20 >/dev/null 2>&1
bash "$SCRIPT" --out "$B" --max-items 3 --budget-calls 20 >/dev/null 2>&1
canon() { jq -sc 'map({item_id,answer}) | sort_by(.item_id)' "$1"; }
assert_eq "$(canon "$A/after.jsonl")" "$(canon "$B/after.jsonl")" "two separate invocations agree item-by-item (AFTER arm)"
assert_eq "$(canon "$A/before.jsonl")" "$(canon "$B/before.jsonl")" "two separate invocations agree item-by-item (BEFORE arm)"

finish
