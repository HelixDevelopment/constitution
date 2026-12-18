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
# gm_init owns a trap that removes GM_TMP; REPLACING it leaked a gm_pair.* dir per run (N4), so chain both.
trap "rm -rf '${GM_TMP:-}' '$NN_TMP'" EXIT INT TERM
mkdir -p "$NN_TMP/gates/lib"
GATE_SRC="$SELF_DIR/cm_mechanism_observed_refusing.sh"
cp "$GATE_SRC" "$NN_TMP/gates/" && cp "$SELF_DIR"/lib/*.sh "$NN_TMP/gates/lib/"
NN_READER="$SELF_DIR/../lib/critical_blocker_gate.sh"
printf 'cbg_validate_waiver() {\n    echo "mechanism_NEVER_OBSERVED_REFUSING"\n}\n' > "$NN_TMP/golden_true.sh"
printf 'cbg_validate_waiver() { :; }\n' > "$NN_TMP/golden_false.sh"
printf 'cbg_validate_waiver() { :; }\n# TODO: emit mechanism_NEVER_OBSERVED_REFUSING here\n' > "$NN_TMP/golden_false_carrier.sh"
printf '# cbg_validate_waiver is mentioned only here\necho "mechanism_NEVER_OBSERVED_REFUSING"\n' > "$NN_TMP/needle_comment_only.sh"
printf '# no acceptance function here\n' > "$NN_TMP/no_needle.sh"

# Carrier / seam-identity fixtures (round-2 N1/N2): each holds the refusal code in exactly one shape.
printf 'cbg_validate_waiver() {\n    echo ok # mechanism_NEVER_OBSERVED_REFUSING\n}\n' > "$NN_TMP/k1_trailing_comment.sh"
printf 'cbg_validate_waiver() {\n    case $r in\n    *) echo "mechanism_NEVER_OBSERVED_REFUSING" ;;\n    esac\n}\n' > "$NN_TMP/k2_case_star_arm.sh"
printf 'cbg_init() { echo "mechanism_NEVER_OBSERVED_REFUSING"; }\ncbg_validate_waiver() { :; }\n' > "$NN_TMP/k3_emitter_in_init_only.sh"
printf "cbg_validate_waiver() {\\n    : <<'DOC'\\nmechanism_NEVER_OBSERVED_REFUSING\\nDOC\\n}\\n" > "$NN_TMP/k4_colon_heredoc.sh"
printf 'echo hi # cbg_validate_waiver() {\nmechanism_NEVER_OBSERVED_REFUSING\n' > "$NN_TMP/k5_needle_trailing_comment.sh"
printf 'cbg_init() { echo "mechanism_NEVER_OBSERVED_REFUSING"; }\n' > "$NN_TMP/k7_seam_absent.sh"
printf 'cbg_validate_waiver() { :; }\nother() {\n    echo "mechanism_NEVER_OBSERVED_REFUSING"\n}\n' > "$NN_TMP/k9_sibling_emitter.sh"
printf 'cbg_validate_waiver() {\n    echo "control_needle_BLIND"\n}\n' > "$NN_TMP/golden_blind_only.sh"
nn_v() {  # <gate> <reader> -> verdict of MOR-A5-WIRED-AT-SEAM through cn_verdict_of
    # shellcheck disable=SC2086
    bash "$1" --reader "$2" ${NN_FLAGS:-} > "$NN_TMP/o.txt" 2>&1
    cn_verdict_of "$NN_TMP/o.txt" MOR-A5-WIRED-AT-SEAM
}
nn_expect() {  # <label> <want> <gate> <reader>
    _got=$(nn_v "$3" "$4")
    if [ "$_got" = "$2" ]; then ok "$1: MOR-A5-WIRED-AT-SEAM = $_got"; else bad "$1: MOR-A5-WIRED-AT-SEAM = '$_got' (expected $2)"; fi
}
nn_mut() {  # <name> <sed-expr> <reader> <must-not-equal> [changed-lines=1] : mutant gate copy must change the verdict away from the golden one
    sed "$2" "$GATE_SRC" > "$NN_TMP/gates/mut_$1.sh"
    if cmp -s "$GATE_SRC" "$NN_TMP/gates/mut_$1.sh"; then bad "MUTANT $1 did not apply"; return; fi
    _nl=$(diff "$GATE_SRC" "$NN_TMP/gates/mut_$1.sh" | grep -c '^<')
    if [ "$_nl" -ne "${5:-1}" ]; then bad "MUTANT $1 changed $_nl line(s), expected ${5:-1} (an unanchored sed hides what was actually mutated)"; return; fi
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
_RNG='/^ *CN_SCOPE_FUNC=cbg_validate_waiver$/,/^ *CN_SCOPE_FUNC=$/'
nn_expect "k1 real code + TRAILING comment carrier" FAIL "$GATE_SRC" "$NN_TMP/k1_trailing_comment.sh"
nn_expect "k2 emitter in a *) case arm (real code)" PASS "$GATE_SRC" "$NN_TMP/k2_case_star_arm.sh"
nn_expect "k3 emitter only in cbg_init (wrong seam)" FAIL "$GATE_SRC" "$NN_TMP/k3_emitter_in_init_only.sh"
nn_expect "k4 refusal only inside a : <<DOC doc block" FAIL "$GATE_SRC" "$NN_TMP/k4_colon_heredoc.sh"
nn_expect "k5 needle only in a trailing comment" BLIND "$GATE_SRC" "$NN_TMP/k5_needle_trailing_comment.sh"
nn_expect "k7 seam function absent" BLIND "$GATE_SRC" "$NN_TMP/k7_seam_absent.sh"
nn_expect "k9 emitter only in a sibling function" FAIL "$GATE_SRC" "$NN_TMP/k9_sibling_emitter.sh"
# BLIND ordering legs (N3): an unreadable reader is BLIND unless the invocation DECLARES a standalone canon, and SKIP needs BOTH.
bash "$GATE_SRC" --reader "$NN_TMP/does_not_exist.sh" > "$NN_TMP/o.txt" 2>&1
_u=$(cn_verdict_of "$NN_TMP/o.txt" MOR-A5-WIRED-AT-SEAM)
if [ "$_u" = BLIND ]; then ok "unreadable reader without the flag: MOR-A5 = BLIND"; else bad "unreadable reader without the flag: MOR-A5 = '$_u' (expected BLIND)"; fi
bash "$GATE_SRC" --reader "$NN_TMP/does_not_exist.sh" --standalone-canon > "$NN_TMP/o.txt" 2>&1
_u=$(cn_verdict_of "$NN_TMP/o.txt" MOR-A5-WIRED-AT-SEAM)
if [ "$_u" = SKIP ]; then ok "unreadable reader WITH --standalone-canon: MOR-A5 = SKIP"; else bad "unreadable reader WITH --standalone-canon: MOR-A5 = '$_u' (expected SKIP)"; fi
bash "$GATE_SRC" --reader "$NN_TMP/golden_true.sh" --standalone-canon > "$NN_TMP/o.txt" 2>&1
_u=$(cn_verdict_of "$NN_TMP/o.txt" MOR-A5-WIRED-AT-SEAM)
if [ "$_u" = PASS ]; then ok "readable reader WITH --standalone-canon: MOR-A5 = PASS (SKIP needs unreadable too)"; else bad "readable reader WITH --standalone-canon: MOR-A5 = '$_u' (expected PASS)"; fi
# Real reader: assert the EXACT expected verdict (FAIL: the seam does not emit the code today), not "anything but BLIND".
if [ "$_r" = FAIL ]; then ok "real reader verdict is exactly FAIL (seam not wired)"; else bad "real reader verdict '$_r' (expected FAIL while the seam does not emit the code; PASS once it is wired is a deliberate change of this assertion)"; fi
nn_mut wrong_needle "s/^_a5_needle=.*/_a5_needle='open_blocker_gate'/" "$NN_TMP/golden_true.sh" PASS
# (a needle weaker than the seam name, e.g. '(waiver|cbg_init)', is EQUIVALENT once the count is scoped to the seam body: the scope, not the needle, carries identity. A needle naming a DIFFERENT function is not equivalent:)
nn_mut needle_init_only "s/^_a5_needle=.*/_a5_needle='cbg_init'/" "$NN_TMP/golden_true.sh" PASS
nn_mut scope_off "${_RNG}s/^ *CN_SCOPE_FUNC=cbg_validate_waiver$/    CN_SCOPE_FUNC=/" "$NN_TMP/k3_emitter_in_init_only.sh" FAIL
nn_mut dead_query "${_RNG}s/mechanism_NEVER_OBSERVED_REFUSING/zzz_never_matches/" "$NN_TMP/golden_true.sh" PASS
nn_mut bre_dialect "${_RNG}s/cn_certified_absence_noncarrier -E/cn_certified_absence_noncarrier -G/" "$NN_TMP/golden_true.sh" PASS
nn_mut query_fixed_path "${_RNG}s|\"\$READER\"|/dev/null|" "$NN_TMP/golden_true.sh" PASS
nn_mut carrier_counts "${_RNG}s/cn_certified_absence_noncarrier/cn_certified_absence/" "$NN_TMP/golden_false_carrier.sh" FAIL
nn_mut always_pass "s/ABSENT) cn_fail/ABSENT) cn_pass/" "$NN_TMP/golden_false.sh" FAIL
nn_mut no_blind_branch "s/\*) cn_blind/*) cn_pass/" "$NN_TMP/no_needle.sh" BLIND
nn_mut unreadable_fail "/^elif \[ ! -r \"\$READER\" \]; then/{n;s/cn_blind MOR-A5/cn_fail MOR-A5/}" "$NN_TMP/does_not_exist.sh" BLIND
nn_mut unreadable_skip "/^elif \[ ! -r \"\$READER\" \]; then/{n;s/cn_blind MOR-A5/cn_skip MOR-A5/}" "$NN_TMP/does_not_exist.sh" BLIND
NN_FLAGS=--standalone-canon
nn_mut skip_ignores_readability "s/^if \[ ! -r \"\$READER\" \] \&\& \[ \"\$STANDALONE\" -eq 1 \]; then/if [ \"\$STANDALONE\" -eq 1 ]; then/" "$NN_TMP/golden_true.sh" PASS
NN_FLAGS=
# class mismatch (literal needle vs alternation query) must be BLIND; mapping it to PASS must be caught (v6).
_mm="s/^_a5_needle=.*/_a5_needle='cbg_validate_waiver'/"
nn_mut class_mismatch "$_mm;${_RNG}s/mechanism_NEVER_OBSERVED_REFUSING/zzz_a|zzz_b/" "$NN_TMP/golden_true.sh" PASS 2
_mmv="$_mm;${_RNG}s/mechanism_NEVER_OBSERVED_REFUSING/zzz_a|zzz_b/;s/^\\([[:space:]]*\\)\\*) cn_blind MOR-A5/\\1NEEDLE_CLASS_MISMATCH) cn_pass MOR-A5-WIRED-AT-SEAM mutant ;;\\n\\1*) cn_blind MOR-A5/"
sed "$_mmv" "$GATE_SRC" > "$NN_TMP/gates/mut_v6.sh"
_g=$(nn_v "$NN_TMP/gates/mut_class_mismatch.sh" "$NN_TMP/golden_true.sh")
_v=$(nn_v "$NN_TMP/gates/mut_v6.sh" "$NN_TMP/golden_true.sh")
if [ "$_g" = BLIND ] && [ "$_v" = PASS ]; then ok "class mismatch is BLIND ($_g) and the mismatch->PASS mutant is distinguishable ($_v)"; else bad "class-mismatch path: base='$_g' (expected BLIND) v6='$_v' (expected PASS)"; fi

rm -rf "${NN_TMP:?}"

if [ "$fails" -eq 0 ]; then say '=== A5 GUARD VALID ==='; else say "=== A5 GUARD NOT DEMONSTRATED ($fails failed) ==="; fi

[ "$_gm_rc" -eq 0 ] && [ "$fails" -eq 0 ]
exit $?
