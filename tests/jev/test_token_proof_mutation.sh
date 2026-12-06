#!/usr/bin/env bash
# test_token_proof_mutation.sh — PAIRED §1.1 MUTATIONS: every assertion of the measurement can FAIL.
#
# A green harness proves nothing until a broken harness is caught by it. Each case copies jev-token-proof.sh, applies ONE
# defect to the measurement, and requires a downstream suite to go RED; the unmutated copy must stay GREEN. The five
# defects are the ones that would quietly turn an honest measurement into good news:
#   M1 the reduction formula's sign is flipped        -> the reduction is reported with the wrong sign
#   M2 the pass criterion is hardcoded to "met"       -> a layer that costs more would look like a win
#   M3 the zero-BEFORE guard is removed               -> 0 <= 0 passes vacuously
#   M4 the agreement filter is removed                -> every item counts as agreement
#   M5 the BEFORE row drops its provider usage fields -> the artifacts no longer satisfy the gate contract
#
# The suite under test is selected with TP_SCRIPT_UNDER_TEST (set AFTER lib_assert.sh has scrubbed the environment).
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
SCRIPT="$REPO/scripts/jev/jev-token-proof.sh"
STUB_SUITE="$HERE/test_token_proof_stub.sh"
UNIT_SUITE="$HERE/test_token_proof_unit.sh"
[ -f "$SCRIPT" ] || { echo "missing harness: $SCRIPT" >&2; exit 1; }
cleanup() { tp_stop; rm -rf "${TP_TMP:?must be non-empty}"; }
trap cleanup EXIT
command -v jq >/dev/null 2>&1 || { assert_skip "jq absent"; finish; exit 0; }
command -v python3 >/dev/null 2>&1 || { assert_skip "python3 absent (the mutator needs it)"; finish; exit 0; }

# The mutant lives beside symlinks to the real libraries and workload, so its own path resolution keeps working without
# touching the repository tree.
SB="$TP_TMP/sandbox"; mkdir -p "$SB/workloads"
ln -s "$REPO/scripts/jev/lib_decide.sh" "$SB/lib_decide.sh"
ln -s "$REPO/scripts/jev/lib_keys.sh"   "$SB/lib_keys.sh"
ln -s "$REPO/scripts/jev/workloads/jev-token-proof-v1.jsonl" "$SB/workloads/jev-token-proof-v1.jsonl"
ln -s "$REPO/scripts/jev/workloads/jev-token-proof-gate-policy-v1.txt" "$SB/workloads/jev-token-proof-gate-policy-v1.txt"

mutate() { # mutate <out-name> <old> <new> — exact single replacement; rc 9 when the pattern does not occur
  python3 - "$SCRIPT" "$SB/$1.sh" "$2" "$3" <<'PY'
import sys
src, dst, old, new = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
s = open(src).read()
if old not in s:
    sys.stderr.write("mutation pattern absent: %r\n" % old[:90])
    sys.exit(9)
open(dst, "w").write(s.replace(old, new, 1))
PY
}

# Control: an unmutated copy must keep every suite green (otherwise the mutation results mean nothing).
cp "$SCRIPT" "$SB/control.sh"
TP_SCRIPT_UNDER_TEST="$SB/control.sh" bash "$UNIT_SUITE" > "$TP_TMP/control-unit.txt" 2>&1
assert_rc 0 "$?" "control: the unmutated harness passes the unit suite"

# ---------------------------------------------------------------- M1 sign flipped
mutate m1 '(b - a) * 100.0 / b' '(a - b) * 100.0 / b'
assert_rc 0 "$?" "M1 applies"
TP_SCRIPT_UNDER_TEST="$SB/m1.sh" bash "$UNIT_SUITE" > "$TP_TMP/m1.txt" 2>&1
assert_nonzero "$?" "M1 (reduction sign flipped) is caught by the unit suite"
assert_contains "$TP_TMP/m1.txt" "FAIL - case 1 reduction is exactly 60.000%" "M1 is caught by the reduction-value assertion"

# ---------------------------------------------------------------- M2 criterion always met
mutate m2 '(a <= f*b) ? 1 : 0' '1'
assert_rc 0 "$?" "M2 applies"
TP_SCRIPT_UNDER_TEST="$SB/m2.sh" bash "$UNIT_SUITE" > "$TP_TMP/m2.txt" 2>&1
assert_nonzero "$?" "M2 (criterion hardcoded to met) is caught by the unit suite"
assert_contains "$TP_TMP/m2.txt" "FAIL - case 2 criterion false" "M2 is caught by the negative-reduction criterion assertion"

# ---------------------------------------------------------------- M3 zero-BEFORE guard removed
mutate m3 '[ "${b_total:-0}" -gt 0 ] 2>/dev/null || unmeasured' ': || unmeasured'
assert_rc 0 "$?" "M3 applies"
TP_SCRIPT_UNDER_TEST="$SB/m3.sh" bash "$UNIT_SUITE" > "$TP_TMP/m3.txt" 2>&1
assert_nonzero "$?" "M3 (zero-BEFORE guard removed) is caught by the unit suite"
assert_contains "$TP_TMP/m3.txt" "FAIL - case 3 zero BEFORE total is UNMEASURED" "M3 is caught by the vacuous-pass assertion"

# ---------------------------------------------------------------- M4 agreement filter removed
mutate m4 '| select($a != null) | select($a.answer == $b.answer) ] | length' '| select($a != null) ] | length'
assert_rc 0 "$?" "M4 applies"
TP_SCRIPT_UNDER_TEST="$SB/m4.sh" bash "$UNIT_SUITE" > "$TP_TMP/m4.txt" 2>&1
assert_nonzero "$?" "M4 (agreement filter removed) is caught by the unit suite"
assert_contains "$TP_TMP/m4.txt" "FAIL - case 1 agreement counts only identical answers" "M4 is caught by the agreement-count assertion"

# ---------------------------------------------------------------- M5 the BEFORE row loses its provider usage
mutate m5 "usage:{input_tokens:\$in, output_tokens:\$out, total_tokens:(\$in+\$out)}, provider_usage:\$raw}' >> \"\$bf\"" \
          "usage:{}, provider_usage:\$raw}' >> \"\$bf\""
assert_rc 0 "$?" "M5 applies"
if command -v curl >/dev/null 2>&1; then
  TP_SCRIPT_UNDER_TEST="$SB/m5.sh" bash "$STUB_SUITE" > "$TP_TMP/m5.txt" 2>&1
  assert_nonzero "$?" "M5 (provider usage dropped from the artifact) is caught by the stub integration suite"
  assert_contains "$TP_TMP/m5.txt" "FAIL" "M5 makes the integration suite report a failure"
else
  assert_skip "curl absent: the integration half of M5 cannot run"
fi

finish
