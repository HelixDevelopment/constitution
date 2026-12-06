#!/usr/bin/env bash
# test_token_proof_chaos.sh — CHAOS: an unavailable decision endpoint is UNMEASURED, never a fabricated number (§11.4.283).
#
# A harness that can only produce good news is worthless, and one that produces a NUMBER when the endpoint never
# answered is worse than nothing: the reduction would be computed from rows that do not exist, or from an empty pair
# whose 0 <= 0 arithmetic would pass vacuously. Each chaos case asserts:
#   1. the harness exits 2 UNMEASURED (never 0), and writes verdict UNMEASURED to its own summary;
#   2. NO comparison block with invented totals is published;
#   3. the failure is named (rc + reason on stderr), not swallowed;
#   4. the BEFORE arm falling over is treated exactly like the AFTER arm falling over.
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

# A port nothing listens on: start a stub, remember its port, kill it, and WAIT until it really refuses. Retried up to
# three times, because a socket released by a just-killed process can still answer once from the kernel accept queue and
# a single-shot version of this helper made the suite flake (observed once: 9/1, unreproducible afterwards).
DEAD_P=""
dead_port() {
  local try
  for try in 1 2 3; do
    tp_start_stub ok || continue
    DEAD_P="$TP_PORT"
    tp_stop
    tp_wait_dead "$DEAD_P" && return 0
  done
  return 1
}

# ---------------------------------------------------------------- 1. the decision endpoint is DOWN
dead_port || { echo "could not free a port for the down case" >&2; exit 1; }
DP="$DEAD_P"
tp_fixture_env "$DP"
OUT="$TP_TMP/down"
bash "$SCRIPT" --out "$OUT" --max-items 2 --budget-calls 8 --timeout 2 > "$TP_TMP/down.out" 2>&1
assert_rc 2 "$?" "decision endpoint down -> rc 2 UNMEASURED"
assert_contains "$TP_TMP/down.out" "UNMEASURED" "the refusal is named on stderr"
assert_eq "UNMEASURED" "$(jq -r '.verdict' "$OUT/summary.json" 2>/dev/null)" "summary verdict is UNMEASURED"
assert_eq "null" "$(jq -r '.comparison // null' "$OUT/summary.json" 2>/dev/null)" "no comparison block is published for an unmeasured run"

# ---------------------------------------------------------------- 2. the decision endpoint answers 500
tp_start_stub http500 || { echo "stub did not start" >&2; exit 1; }
P5="$TP_PORT"; tp_fixture_env "$P5"
OUT="$TP_TMP/e500"
bash "$SCRIPT" --out "$OUT" --max-items 2 --budget-calls 8 --timeout 5 > "$TP_TMP/e500.out" 2>&1
assert_rc 2 "$?" "decision endpoint 500 -> rc 2 UNMEASURED"
assert_eq "UNMEASURED" "$(jq -r '.verdict' "$OUT/summary.json" 2>/dev/null)" "500 answers produce no verdict but UNMEASURED"

# ---------------------------------------------------------------- 3. the decision endpoint times out
tp_start_stub slow || { echo "stub did not start" >&2; exit 1; }
PS="$TP_PORT"; tp_fixture_env "$PS"
OUT="$TP_TMP/slow"
bash "$SCRIPT" --out "$OUT" --max-items 1 --budget-calls 8 --timeout 1 > "$TP_TMP/slow.out" 2>&1
assert_rc 2 "$?" "decision endpoint timeout -> rc 2 UNMEASURED"

# ---------------------------------------------------------------- 4. the BEFORE arm falls over
dead_port || { echo "could not free a port for the before-down case" >&2; exit 1; }
PD="$DEAD_P"
jq -n --arg url "http://127.0.0.1:$PD" \
  '{endpoints:[{id:"up-systemone", url:$url, model:"jev-stub", key_var:"FIXTURE_JEV_KEY",
                probe_path:"/v1/systemone", reachable:true}]}' > "$TP_TMP/detection2.json"
export JEV_DETECTION_FILE="$TP_TMP/detection2.json"
export JEV_PROOF_CHAT_CHAIN="FIXTURE_CHAT_KEY|http://127.0.0.1:$PD/chat|chat-stub"   # chat arm down too
OUT="$TP_TMP/before-down"
bash "$SCRIPT" --out "$OUT" --max-items 2 --budget-calls 8 --timeout 2 > "$TP_TMP/bdown.out" 2>&1
assert_rc 2 "$?" "BEFORE arm down -> rc 2 UNMEASURED (symmetric with the AFTER arm)"

# ---------------------------------------------------------------- 5. nothing is invented in any chaos case
for d in down e500 slow before-down; do
  f="$TP_TMP/$d/summary.json"
  [ -f "$f" ] || continue
  assert_eq "UNMEASURED" "$(jq -r '.verdict' "$f")" "case $d: verdict stays UNMEASURED"
  assert_eq "0" "$(jq -r 'if .comparison then 1 else 0 end' "$f")" "case $d: no comparison numbers published"
done

# ---------------------------------------------------------------- 6. an endpoint that never answered leaves no comparable pair
OUT="$TP_TMP/down"
after_rows=0
if [ -f "$OUT/after.jsonl" ]; then after_rows="$(jq -s '[.[] | select(.arm=="after")] | length' "$OUT/after.jsonl" 2>/dev/null)"; fi
assert_eq "0" "${after_rows:-0}" "an endpoint that never answered contributed zero measured AFTER rows"
exc=0
if [ -f "$OUT/excluded.jsonl" ]; then exc="$(grep -c . "$OUT/excluded.jsonl" 2>/dev/null)"; fi
assert_eq "0" "${exc:-0}" "the down case is UNMEASURED before any per-item exclusion is recorded (no half-truth artifact set)"

finish
