#!/bin/sh
# =============================================================================
# cm_mechanism_observed_refusing_mutation_test.sh — paired §1.1 mutation for
# CM-MECHANISM-OBSERVED-REFUSING (T229).
#
# MUTATION (behavioural): remove the RESOLUTION check on first_refusal_ref, so
# a reference that points at nothing is accepted merely because the field is
# non-empty. Every literal string the gate matches on is left in place — the
# mutated gate still says "a pointer to no record is not a record", it just no
# longer checks.
#
# NAMED FLIP : MOR-A3-DANGLING-REF-REFUSED   (must go PASS -> FAIL)
# SURGICAL   : MOR-A1 (absent ref still refused) and MOR-A2 (observed mechanism
#              still admitted) must both STAY PASS, so the flip is attributable
#              to this mutation and not to the gate simply breaking.
# =============================================================================

set -u
SELF_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
_argv_saved=$*; _argc=$#
set --
# shellcheck disable=SC1091
. "$SELF_DIR/lib/chain_control_needle.sh"
# shellcheck disable=SC1091
. "$SELF_DIR/lib/gate_mutation_harness.sh"
if [ "$_argc" -gt 0 ]; then
    # shellcheck disable=SC2086
    set -- $_argv_saved
fi

mutate_drop_ref_resolution() {  # <copy>
    awk '
      /if \[ ! -s "\$_mor_p" \]; then/ {
          print "    if false; then   # MUTATED: first_refusal_ref resolution check removed"
          next
      }
      { print }
    ' "$1" > "$1.new" && mv "$1.new" "$1"
}

gm_init "$SELF_DIR/cm_mechanism_observed_refusing.sh"
gm_mutate_target "$SELF_DIR/cm_mechanism_observed_refusing.sh"
gm_pair mutate_drop_ref_resolution \
        MOR-A3-DANGLING-REF-REFUSED \
        MOR-A1-UNOBSERVED-REFUSED MOR-A2-OBSERVED-ADMITTED
gm_report
_gm_rc=$?
fails=0
say() { printf '%s\n' "$*"; }
ok()  { say "  [ok]   $*"; }
bad() { fails=$((fails + 1)); say "  [FAIL] $*"; }
# --- A5 needle/golden guard (G3): TRUE, FALSE, FALSE-with-carrier, wrong needle, class, dead query, carrier-blind mutants ----
# The A5 control needle must name a symbol that EXISTS in the real reader (the original defect: 'open_blocker_gate' => BLIND forever),
# the PASS leg must be reachable, a comment carrier must not satisfy it (§11.4.201(7)(a)), and the needle must share the query's class.
say '--- A5 guard: real needle, golden-TRUE, golden-FALSE-with-carrier, mutants ---'
NN_TMP=$(mktemp -d "${TMPDIR:-/tmp}/cm_mor_nn.XXXXXX") || exit 2
# shellcheck disable=SC2064
trap "rm -rf '$NN_TMP'" EXIT INT TERM
mkdir -p "$NN_TMP/gates/lib"
GATE_SRC="$SELF_DIR/cm_mechanism_observed_refusing.sh"
cp "$GATE_SRC" "$NN_TMP/gates/" && cp "$SELF_DIR"/lib/*.sh "$NN_TMP/gates/lib/"
NN_READER="$SELF_DIR/../lib/critical_blocker_gate.sh"
printf 'cbg_validate_waiver() {\n    echo "mechanism_NEVER_OBSERVED_REFUSING"\n}\n' > "$NN_TMP/golden_true.sh"
printf 'cbg_validate_waiver() { :; }\n' > "$NN_TMP/golden_false.sh"
printf 'cbg_validate_waiver() { :; }\n# TODO: emit mechanism_NEVER_OBSERVED_REFUSING here\n' > "$NN_TMP/golden_false_carrier.sh"
printf '# cbg_validate_waiver is mentioned only here\necho "mechanism_NEVER_OBSERVED_REFUSING"\n' > "$NN_TMP/needle_comment_only.sh"
printf '# no acceptance function here\n' > "$NN_TMP/no_needle.sh"
nn_v() {  # <gate> <reader> -> verdict of MOR-A5-WIRED-AT-SEAM through cn_verdict_of
    bash "$1" --reader "$2" > "$NN_TMP/o.txt" 2>&1
    cn_verdict_of "$NN_TMP/o.txt" MOR-A5-WIRED-AT-SEAM
}
nn_expect() {  # <label> <want> <gate> <reader>
    _got=$(nn_v "$3" "$4")
    if [ "$_got" = "$2" ]; then ok "$1: MOR-A5-WIRED-AT-SEAM = $_got"; else bad "$1: MOR-A5-WIRED-AT-SEAM = '$_got' (expected $2)"; fi
}
nn_mut() {  # <name> <sed-expr> <reader> <must-not-equal> : mutant gate copy must change the verdict away from the golden one
    sed "$2" "$GATE_SRC" > "$NN_TMP/gates/mut_$1.sh"
    if cmp -s "$GATE_SRC" "$NN_TMP/gates/mut_$1.sh"; then bad "MUTANT $1 did not apply"; return; fi
    _got=$(nn_v "$NN_TMP/gates/mut_$1.sh" "$3")
    if [ "$_got" != "$4" ]; then ok "MUTANT $1 killed (verdict $_got != $4)"; else bad "MUTANT $1 SURVIVED (verdict still $_got)"; fi
}
_r=$(nn_v "$GATE_SRC" "$NN_READER")
if [ "$_r" != BLIND ] && [ "$_r" != ABSENT_ID ] && [ -n "$_r" ]; then ok "real reader: MOR-A5-WIRED-AT-SEAM = $_r (needle sees the file, not BLIND)"; else bad "real reader: MOR-A5-WIRED-AT-SEAM = '$_r' — the needle does not exist in the reader (BLIND)"; fi
nn_expect "golden-TRUE (needle + non-comment emitter)" PASS "$GATE_SRC" "$NN_TMP/golden_true.sh"
nn_expect "golden-FALSE (needle, no refusal)" FAIL "$GATE_SRC" "$NN_TMP/golden_false.sh"
nn_expect "golden-FALSE-with-carrier (refusal only in a comment)" FAIL "$GATE_SRC" "$NN_TMP/golden_false_carrier.sh"
nn_expect "needle only in a comment (carrier needle)" BLIND "$GATE_SRC" "$NN_TMP/needle_comment_only.sh"
nn_expect "reader without the needle" BLIND "$GATE_SRC" "$NN_TMP/no_needle.sh"
nn_mut wrong_needle "s/(cbg_validate_waiver|cbg_init)/open_blocker_gate/" "$NN_TMP/golden_true.sh" PASS
nn_mut dead_query "s/mechanism_NEVER_OBSERVED_REFUSING/zzz_never_matches/" "$NN_TMP/golden_true.sh" PASS
nn_mut bre_dialect "s/cn_certified_absence_noncarrier -E/cn_certified_absence_noncarrier -G/" "$NN_TMP/golden_true.sh" PASS
nn_mut query_fixed_path 's|"\$_a5_needle" '"'"'\(.*\)'"'"' "\$READER"|"$_a5_needle" '"'"'\1'"'"' /dev/null|' "$NN_TMP/golden_true.sh" PASS
nn_mut carrier_counts "s/cn_certified_absence_noncarrier/cn_certified_absence/" "$NN_TMP/golden_false_carrier.sh" FAIL
nn_mut always_pass "s/ABSENT) cn_fail/ABSENT) cn_pass/" "$NN_TMP/golden_false.sh" FAIL
nn_mut no_blind_branch "s/\*) cn_blind/*) cn_pass/" "$NN_TMP/no_needle.sh" BLIND

rm -rf "${NN_TMP:?}"

if [ "$fails" -eq 0 ]; then say '=== A5 GUARD VALID ==='; else say "=== A5 GUARD NOT DEMONSTRATED ($fails failed) ==="; fi

[ "$_gm_rc" -eq 0 ] && [ "$fails" -eq 0 ]
exit $?
