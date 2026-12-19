#!/bin/sh
# =============================================================================
# cm_control_needle_required_mutation_test.sh — paired §1.1 mutation for
# CM-CONTROL-NEEDLE-REQUIRED (T228).
#
# ── The mutation is BEHAVIOURAL, not textual ────────────────────────────────
# §11.4.115(F) refuses a mutation whose diff only deletes the literal strings
# the gate greps for: that proves the gate can read its own source, not that it
# can catch the defect. This mutation instead REMOVES THE NEEDLE-HITS
# COMPARISON from the evaluator — the single line of logic that decides whether
# an instrument proved it can see — and leaves every string in place. The
# mutated evaluator still says the words; it just no longer means them.
#
# ── It asserts the NAMED assertion flipped ──────────────────────────────────
# §11.4.194(6)(d): a mutation that flips SOME assertion proves nothing about
# the one it claims to bind. This test reads CNR-A3 BY NAME through
# cn_verdict_of and requires that specific verdict to move PASS -> FAIL, and it
# additionally requires CNR-A1 (the false-refusal guard) to stay PASS, so the
# mutation is shown to be surgical rather than a general breakage.
#
# ── Single-resource-owner (§11.4.84) ────────────────────────────────────────
# The mutation is applied to a COPY in an out-of-repo mktemp -d. The tracked
# library is never edited; its sha256 is captured before and after and compared,
# so "restored" is a measured fact rather than an assumption.
#
# Usage : sh cm_control_needle_required_mutation_test.sh
#         rc 0 = the pair is valid (mutation flips the named assertion, restore
#                brings it back); rc 1 = the pair was NOT demonstrated.
# =============================================================================

set -u

SELF_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
GATE="$SELF_DIR/cm_control_needle_required.sh"
LIB="$SELF_DIR/lib/control_needle.sh"
REPO=$(CDPATH='' cd -- "$SELF_DIR/../../.." && pwd)
READER="$REPO/scripts/lib/critical_blocker_gate.sh"

fails=0
say() { printf '%s\n' "$*"; }
ok()  { say "  [ok]   $*"; }
bad() { fails=$((fails + 1)); say "  [FAIL] $*"; }

for f in "$GATE" "$LIB"; do
    [ -f "$f" ] || { say "PAIR-NOT-DEMONSTRATED: required file absent: $f"; exit 1; }
done

_argv_saved=$*; _argc=$#
set --
# shellcheck disable=SC1091
. "$SELF_DIR/lib/chain_control_needle.sh"
if [ "$_argc" -gt 0 ]; then
    # shellcheck disable=SC2086
    set -- $_argv_saved
fi

TMP=$(mktemp -d "${TMPDIR:-/tmp}/cm_cnr_mut.XXXXXX") || exit 2
# shellcheck disable=SC2064
trap "rm -rf '$TMP'" EXIT; trap 'exit 130' INT; trap 'exit 143' TERM

sum_before=$(sha256sum "$LIB" | cut -d' ' -f1)

# Out-of-repo working copy, same relative layout so the gate resolves its lib.
mkdir -p "$TMP/gates/lib"
cp "$GATE" "$TMP/gates/" || exit 2
cp "$SELF_DIR/lib/chain_control_needle.sh" "$TMP/gates/lib/" || exit 2
cp "$LIB" "$TMP/gates/lib/" || exit 2
MUT_GATE="$TMP/gates/$(basename "$GATE")"
MUT_LIB="$TMP/gates/lib/$(basename "$LIB")"

say '=== T228 paired §1.1 mutation for CM-CONTROL-NEEDLE-REQUIRED ==='
say "tracked library (READ-ONLY to this harness): $LIB"
say "mutating an out-of-repo copy at:            $MUT_LIB"

# --- direction 0: baseline on the unmutated copy ------------------------------
sh "$MUT_GATE" --reader "$READER" > "$TMP/base.out" 2>&1
base_a3=$(cn_verdict_of "$TMP/base.out" CNR-A3-BLIND-NEEDLE-DISTINCT)
base_a1=$(cn_verdict_of "$TMP/base.out" CNR-A1-NEEDLED-ZERO-ACCEPTED)
say "--- direction 0: unmutated copy ---"
if [ "$base_a3" = PASS ]; then ok "baseline CNR-A3 = PASS (the assertion this mutation targets is live)"
else bad "baseline CNR-A3 = $base_a3; the mutation cannot be shown to flip an assertion that is not passing to begin with"; fi
if [ "$base_a1" = PASS ]; then ok "baseline CNR-A1 = PASS (the false-refusal guard is live)"
else bad "baseline CNR-A1 = $base_a1"; fi

# --- the behavioural mutation -------------------------------------------------
# Remove the needle-hits comparison: `[ "${_cne_h}" -eq 0 ]` becomes a test that
# can never fire. Every literal string the gate looks for is left untouched.
awk '
  /if \[ "\$_cne_h" -eq 0 \]; then/ { print "    if false; then   # MUTATED for paired-mutation: needle-hits comparison removed"; next }
  { print }
' "$MUT_LIB" > "$MUT_LIB.new" && mv "$MUT_LIB.new" "$MUT_LIB"

mut_applied=$(grep -Ec 'MUTATED for paired-mutation' "$MUT_LIB" || true)
if [ "${mut_applied:-0}" -gt 0 ]; then ok "mutation applied to the copy (needle-hits comparison disabled, all literals intact)"
else bad "the mutation did not apply — the pair cannot be demonstrated and is NOT reported as valid"; fi

# It must still parse, or the flip would be a crash rather than a behaviour change.
if sh -n "$MUT_LIB" 2>/dev/null; then ok "the mutated copy still parses (the flip is behavioural, not a syntax error)"
else bad "the mutated copy no longer parses; a crash is not the behaviour change this pair claims"; fi

# --- direction 1: mutated -> the NAMED assertion must FAIL --------------------
say '--- direction 1: needle-hits comparison removed -> CNR-A3 must FAIL ---'
sh "$MUT_GATE" --reader "$READER" > "$TMP/mut.out" 2>&1
mut_a3=$(cn_verdict_of "$TMP/mut.out" CNR-A3-BLIND-NEEDLE-DISTINCT)
mut_a1=$(cn_verdict_of "$TMP/mut.out" CNR-A1-NEEDLED-ZERO-ACCEPTED)
if [ "$mut_a3" = FAIL ]; then ok "CNR-A3 flipped PASS -> FAIL: with the comparison gone, a needle that found NOTHING is accepted as certification"
else bad "CNR-A3 = $mut_a3 under mutation (expected FAIL) — the gate does not actually depend on the needle-hits comparison, so its PASS was not load-bearing"; fi
if [ "$mut_a1" = PASS ]; then ok "CNR-A1 stayed PASS — the mutation is SURGICAL, it did not simply break the gate"
else bad "CNR-A1 = $mut_a1 under mutation; the flip is not attributable to the targeted assertion (§11.4.194(6)(d))"; fi

# --- direction 2: restored -> the assertion must come back --------------------
say '--- direction 2: restore -> CNR-A3 must return to PASS ---'
cp "$LIB" "$MUT_LIB" || exit 2
sh "$MUT_GATE" --reader "$READER" > "$TMP/res.out" 2>&1
res_a3=$(cn_verdict_of "$TMP/res.out" CNR-A3-BLIND-NEEDLE-DISTINCT)
if [ "$res_a3" = PASS ]; then ok "CNR-A3 restored to PASS — the flip tracks the mutation in both directions"
else bad "CNR-A3 = $res_a3 after restore; a one-way flip does not demonstrate a pair"; fi

# --- A5 needle/golden guard (G3): TRUE, FALSE, FALSE-with-carrier, wrong needle, class, dead query, carrier-blind mutants ----
# The A5 control needle must name a symbol that EXISTS in the real reader (the original defect: 'open_blocker_gate' => BLIND forever),
# the PASS leg must be reachable, a comment carrier must not satisfy it (§11.4.201(7)(a)), and the needle must share the query's class.
say '--- A5 guard: real needle, golden-TRUE, golden-FALSE-with-carrier, mutants ---'
NN_TMP=$(mktemp -d "${TMPDIR:-/tmp}/cm_cnr_nn.XXXXXX") || exit 2
# shellcheck disable=SC2064
trap "rm -rf '$TMP' '$NN_TMP'" EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
mkdir -p "$NN_TMP/gates/lib"
GATE_SRC="$SELF_DIR/cm_control_needle_required.sh"
cp "$GATE_SRC" "$NN_TMP/gates/" && cp "$SELF_DIR"/lib/*.sh "$NN_TMP/gates/lib/"
NN_READER="$SELF_DIR/../lib/critical_blocker_gate.sh"
printf 'cbg_validate_waiver() {\n    echo "control_needle_ABSENT"\n}\n' > "$NN_TMP/golden_true.sh"
printf 'cbg_validate_waiver() { :; }\n' > "$NN_TMP/golden_false.sh"
printf 'cbg_validate_waiver() { :; }\n# TODO: emit control_needle_ABSENT here\n' > "$NN_TMP/golden_false_carrier.sh"
printf '# cbg_validate_waiver is mentioned only here\necho "control_needle_ABSENT"\n' > "$NN_TMP/needle_comment_only.sh"
printf '# no acceptance function here\n' > "$NN_TMP/no_needle.sh"

# Carrier / seam-identity fixtures (round-2 N1/N2): each holds the refusal code in exactly one shape.
printf 'cbg_validate_waiver() {\n    echo ok # control_needle_ABSENT\n}\n' > "$NN_TMP/k1_trailing_comment.sh"
printf 'cbg_validate_waiver() {\n    case $r in\n    *) echo "control_needle_ABSENT" ;;\n    esac\n}\n' > "$NN_TMP/k2_case_star_arm.sh"
printf 'cbg_init() { echo "control_needle_ABSENT"; }\ncbg_validate_waiver() { :; }\n' > "$NN_TMP/k3_emitter_in_init_only.sh"
printf "cbg_validate_waiver() {\\n    : <<'DOC'\\ncontrol_needle_ABSENT\\nDOC\\n}\\n" > "$NN_TMP/k4_colon_heredoc.sh"
printf 'echo hi # cbg_validate_waiver() {\ncontrol_needle_ABSENT\n' > "$NN_TMP/k5_needle_trailing_comment.sh"
printf 'cbg_init() { echo "control_needle_ABSENT"; }\n' > "$NN_TMP/k7_seam_absent.sh"
printf 'cbg_validate_waiver() { :; }\nother() {\n    echo "control_needle_ABSENT"\n}\n' > "$NN_TMP/k9_sibling_emitter.sh"
printf 'cbg_validate_waiver() {\n    echo "control_needle_BLIND"\n}\n' > "$NN_TMP/golden_blind_only.sh"
printf 'cbg_validate_waiver() {\n    echo "CONTROL_NEEDLE_absent"\n}\n' > "$NN_TMP/k10_case_variant.sh"
# v3 panel reader (S5-5): emits ONLY under the fully valid drive (D7: id given, register + roster bound, authoriser rostered,
# expiry in the future), so a gate that drops, empties or alters a pinned drive changes the verdict vector
cat > "$NN_TMP/d7only.sh" <<'RDR'
cbg_validate_waiver() {
  [ -n "${1:-}" ] || return 0
  [ -r "${CBG_REGISTER:-}" ] && [ -r "${CBG_ROSTER:-}" ] || return 0
  a=$(awk -F'\t' -v id="$1" '$1==id{print $3; exit}' "$CBG_REGISTER")
  e=$(awk -F'\t' -v id="$1" '$1==id{print $4; exit}' "$CBG_REGISTER")
  [ -n "$a" ] || return 0
  awk -F'\t' -v a="$a" '$1==a{f=1} END{exit !f}' "$CBG_ROSTER" || return 0
  [ "$e" \> "2026-12-31" ] || return 0
  echo control_needle_ABSENT
}
RDR
# round-5 panel readers (R4-4): the reviewer inputs that refuted the old EQUIVALENT claims, copied from the permanent corpus
for _rf in x01_split_redefinition_no_um x28_split_header_dead_branch g06_header_split_by_continuation g07_header_fnkw_redirect x05_realistic_stub_installer x06_emitting_seam_then_noop_stub_fn; do
    cp "$SELF_DIR/fixtures/needle_a5/oracle/$_rf.fx" "$NN_TMP/r4_$_rf.sh"
done
nn_v() {  # <gate> <reader> -> verdict of CNR-A5-WIRED-AT-SEAM through cn_verdict_of
    # shellcheck disable=SC2086
    bash "$1" --reader "$2" ${NN_FLAGS:-} > "$NN_TMP/o.txt" 2>&1
    cn_verdict_of "$NN_TMP/o.txt" CNR-A5-WIRED-AT-SEAM
}
nn_expect() {  # <label> <want> <gate> <reader>
    _got=$(nn_v "$3" "$4")
    if [ "$_got" = "$2" ]; then ok "$1: CNR-A5-WIRED-AT-SEAM = $_got"; else bad "$1: CNR-A5-WIRED-AT-SEAM = '$_got' (expected $2)"; fi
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
if [ "$_r" != BLIND ] && [ "$_r" != ABSENT_ID ] && [ -n "$_r" ]; then ok "real reader: CNR-A5-WIRED-AT-SEAM = $_r (needle sees the file, not BLIND)"; else bad "real reader: CNR-A5-WIRED-AT-SEAM = '$_r' — the needle does not exist in the reader (BLIND)"; fi
nn_expect "golden-TRUE (needle + non-comment emitter)" PASS "$GATE_SRC" "$NN_TMP/golden_true.sh"
nn_expect "golden-FALSE (needle, no refusal)" FAIL "$GATE_SRC" "$NN_TMP/golden_false.sh"
nn_expect "golden-FALSE-with-carrier (refusal only in a comment)" FAIL "$GATE_SRC" "$NN_TMP/golden_false_carrier.sh"
nn_expect "needle only in a comment (carrier needle)" BLIND "$GATE_SRC" "$NN_TMP/needle_comment_only.sh"
nn_expect "reader without the needle" BLIND "$GATE_SRC" "$NN_TMP/no_needle.sh"
_RNG='/cn_certified_emission cbg_validate_waiver/'
nn_expect "k1 real code + TRAILING comment carrier" FAIL "$GATE_SRC" "$NN_TMP/k1_trailing_comment.sh"
nn_expect "k2 emitter in a *) case arm (real code)" PASS "$GATE_SRC" "$NN_TMP/k2_case_star_arm.sh"
nn_expect "k3 emitter only in cbg_init (wrong seam)" FAIL "$GATE_SRC" "$NN_TMP/k3_emitter_in_init_only.sh"
nn_expect "k4 refusal only inside a : <<DOC doc block" FAIL "$GATE_SRC" "$NN_TMP/k4_colon_heredoc.sh"
nn_expect "k5 needle only in a trailing comment" BLIND "$GATE_SRC" "$NN_TMP/k5_needle_trailing_comment.sh"
nn_expect "k7 seam function absent" BLIND "$GATE_SRC" "$NN_TMP/k7_seam_absent.sh"
nn_expect "k9 emitter only in a sibling function" FAIL "$GATE_SRC" "$NN_TMP/k9_sibling_emitter.sh"
# BLIND ordering legs (N3): an unreadable reader is BLIND unless the invocation DECLARES a standalone canon, and SKIP needs BOTH.
bash "$GATE_SRC" --reader "$NN_TMP/does_not_exist.sh" > "$NN_TMP/o.txt" 2>&1
_u=$(cn_verdict_of "$NN_TMP/o.txt" CNR-A5-WIRED-AT-SEAM)
if [ "$_u" = BLIND ]; then ok "unreadable reader without the flag: CNR-A5 = BLIND"; else bad "unreadable reader without the flag: CNR-A5 = '$_u' (expected BLIND)"; fi
bash "$GATE_SRC" --reader "$NN_TMP/does_not_exist.sh" --standalone-canon > "$NN_TMP/o.txt" 2>&1
_u=$(cn_verdict_of "$NN_TMP/o.txt" CNR-A5-WIRED-AT-SEAM)
if [ "$_u" = SKIP ]; then ok "unreadable reader WITH --standalone-canon: CNR-A5 = SKIP"; else bad "unreadable reader WITH --standalone-canon: CNR-A5 = '$_u' (expected SKIP)"; fi
bash "$GATE_SRC" --reader "$NN_TMP/golden_true.sh" --standalone-canon > "$NN_TMP/o.txt" 2>&1
_u=$(cn_verdict_of "$NN_TMP/o.txt" CNR-A5-WIRED-AT-SEAM)
if [ "$_u" = PASS ]; then ok "readable reader WITH --standalone-canon: CNR-A5 = PASS (SKIP needs unreadable too)"; else bad "readable reader WITH --standalone-canon: CNR-A5 = '$_u' (expected PASS)"; fi
# Real reader: assert the EXACT expected verdict (FAIL: the seam does not emit the code today), not "anything but BLIND".
if [ "$_r" = FAIL ]; then ok "real reader verdict is exactly FAIL (seam not wired)"; else bad "real reader verdict '$_r' (expected FAIL while the seam does not emit the code; PASS once it is wired is a deliberate change of this assertion)"; fi
nn_mut wrong_needle "s/^_a5_needle=.*/_a5_needle='open_blocker_gate'/" "$NN_TMP/golden_false.sh" FAIL
# (a needle weaker than the seam name, e.g. '(waiver|cbg_init)', is EQUIVALENT once the count is scoped to the seam body: the scope, not the needle, carries identity. A needle naming a DIFFERENT function is not equivalent:)
nn_mut needle_init_only "s/^_a5_needle=.*/_a5_needle='cbg_init'/" "$NN_TMP/golden_false.sh" FAIL
nn_mut scope_off "${_RNG}s/cn_certified_emission cbg_validate_waiver/cn_certified_emission cbg_init/" "$NN_TMP/k3_emitter_in_init_only.sh" FAIL
nn_mut dead_query "${_RNG}s/control_needle_(ABSENT|BLIND)/zzz_never_matches/" "$NN_TMP/golden_true.sh" PASS
nn_mut bre_dialect "${_RNG}s/cn_certified_emission cbg_validate_waiver -E/cn_certified_emission cbg_validate_waiver -G/" "$NN_TMP/golden_true.sh" PASS
nn_mut query_fixed_path "${_RNG}s|\"\$READER\"|/dev/null|" "$NN_TMP/golden_true.sh" PASS
nn_mut always_pass "s/ABSENT) cn_fail/ABSENT) cn_pass/" "$NN_TMP/golden_false.sh" FAIL
nn_mut no_blind_branch "s/\*) cn_blind/*) cn_pass/" "$NN_TMP/no_needle.sh" BLIND
nn_mut unreadable_fail "/^elif \[ ! -r \"\$READER\" \]; then/{n;s/cn_blind CNR-A5/cn_fail CNR-A5/}" "$NN_TMP/does_not_exist.sh" BLIND
nn_mut unreadable_skip "/^elif \[ ! -r \"\$READER\" \]; then/{n;s/cn_blind CNR-A5/cn_skip CNR-A5/}" "$NN_TMP/does_not_exist.sh" BLIND
NN_FLAGS=--standalone-canon
nn_mut skip_ignores_readability "s/^if \[ ! -r \"\$READER\" \] \&\& \[ \"\$STANDALONE\" -eq 1 \]; then/if [ \"\$STANDALONE\" -eq 1 ]; then/" "$NN_TMP/golden_true.sh" PASS
NN_FLAGS=
nn_mut drop_blind_alt "${_RNG}s/control_needle_(ABSENT|BLIND)/control_needle_(ABSENT)/" "$NN_TMP/golden_blind_only.sh" PASS
nn_expect "golden BLIND-only emitter" PASS "$GATE_SRC" "$NN_TMP/golden_blind_only.sh"
# class mismatch (literal needle vs alternation query) must be BLIND; mapping it to PASS must be caught (v6).
_mm="s/^_a5_needle=.*/_a5_needle='cbg_validate_waiver'/"
nn_mut class_mismatch "$_mm;${_RNG}s/control_needle_(ABSENT|BLIND)/zzz_a|zzz_b/" "$NN_TMP/golden_true.sh" PASS 2
_mmv="$_mm;${_RNG}s/control_needle_(ABSENT|BLIND)/zzz_a|zzz_b/;s/^\\([[:space:]]*\\)\\*) cn_blind CNR-A5/\\1NEEDLE_CLASS_MISMATCH) cn_pass CNR-A5-WIRED-AT-SEAM mutant ;;\\n\\1*) cn_blind CNR-A5/"
sed "$_mmv" "$GATE_SRC" > "$NN_TMP/gates/mut_v6.sh"
_g=$(nn_v "$NN_TMP/gates/mut_class_mismatch.sh" "$NN_TMP/golden_true.sh")
_v=$(nn_v "$NN_TMP/gates/mut_v6.sh" "$NN_TMP/golden_true.sh")
if [ "$_g" = BLIND ] && [ "$_v" = PASS ]; then ok "class mismatch is BLIND ($_g) and the mismatch->PASS mutant is distinguishable ($_v)"; else bad "class-mismatch path: base='$_g' (expected BLIND) v6='$_v' (expected PASS)"; fi

# --- round-3 reviewer mutants (G_CNR_*), re-expressed on the scoped call ------------------------------------------------
# A mutant is KILLED when its verdict VECTOR over the panel below differs from the unmutated gate's. The panel holds every
# reader shape of this file plus the standalone and unreadable legs, so a mutant that no panel member can tell from the
# original gate is genuinely equivalent and is listed with its proof, never silently skipped.
say '--- reviewer mutants adopted: verdict-vector panel ---'
_panel() {  # <gate> -> one line: verdicts over the panel
    _pv=''
    for _pr in golden_true golden_false golden_false_carrier needle_comment_only no_needle k1_trailing_comment k2_case_star_arm \
               k3_emitter_in_init_only k4_colon_heredoc k5_needle_trailing_comment k7_seam_absent k9_sibling_emitter golden_blind_only k10_case_variant d7only r4_x01_split_redefinition_no_um r4_x28_split_header_dead_branch r4_g06_header_split_by_continuation r4_g07_header_fnkw_redirect r4_x05_realistic_stub_installer r4_x06_emitting_seam_then_noop_stub_fn; do
        _pv="$_pv $(nn_v "$1" "$NN_TMP/$_pr.sh")"
    done
    _pv="$_pv $(nn_v "$1" "$NN_TMP/does_not_exist.sh")"
    _pv="$_pv $(grep 'CNR-A5-WIRED-AT-SEAM' "$NN_TMP/o.txt" | cksum | cut -d' ' -f1)"
    NN_FLAGS=--standalone-canon
    _pv="$_pv $(nn_v "$1" "$NN_TMP/does_not_exist.sh") $(nn_v "$1" "$NN_TMP/golden_true.sh")"
    NN_FLAGS=
    echo "$_pv"
}
_base_panel=$(_panel "$GATE_SRC")
_gm() {  # <id> <sed-expr> [equivalent-proof]
    sed "$2" "$GATE_SRC" > "$NN_TMP/gates/gm_$1.sh"
    if cmp -s "$GATE_SRC" "$NN_TMP/gates/gm_$1.sh"; then bad "MUTANT G_cnr_$1 did not apply"; return; fi
    _gp=$(_panel "$NN_TMP/gates/gm_$1.sh")
    if [ "$_gp" != "$_base_panel" ]; then ok "MUTANT G_cnr_$1 killed (panel vector differs)"
    elif [ -n "${3:-}" ]; then ok "MUTANT G_cnr_$1 EQUIVALENT, proof: $3"
    else bad "MUTANT G_cnr_$1 SURVIVED (panel vector identical: $_gp)"; fi
}
_EQ_NEEDLE="Argued from the control flow (not machine-proved over all inputs): the needle is consulted only by the LEXICAL pre-filter, which cn_certified_emission runs only AFTER 'bash -n' accepted the reader (an unparsable reader is BLIND before the needle is read). In a reader bash accepts, every code-position header the tokenizer recognises as the seam is 'NAME (' / 'NAME()' / 'function NAME' followed by white space, '(' or end of line, because bash rejects every other terminator (measured: 14 candidate suffixes, ';' '&' '|' '<' '>' ')' '&>' '<<<' ' ;' '>/dev/null ' are syntax errors, '#' and '}' do not name the function); the scoped region starts AT that header, so the real needle matches it and a weaker needle can only match MORE, never change the boolean 'needle visible in the region' the pre-filter uses. The only input on which the two needles differ is the unparsable g07 (function NAME>/dev/null {); the library-level row 'NEEDLE-g07' of chain_control_needle_fixtures_test.sh pins that difference and the gate-level panel holds g07 (BLIND under both)."
_gm n1_weak_needle "s/^_a5_needle=.*/_a5_needle='(waiver|cbg_init)'/" "$_EQ_NEEDLE"
_gm n2_init_only "s/^_a5_needle=.*/_a5_needle='(cbg_init|zzz_none)'/"
_gm n3_literal "s/^_a5_needle=.*/_a5_needle='cbg_validate_waiver'/"
_gm n4_dot "s/^_a5_needle=.*/_a5_needle='(.|zzz)'/" "$_EQ_NEEDLE"
_gm n5_no_paren_req "s/^_a5_needle=.*/_a5_needle='cbg_validate_(waiver)'/"
_gm s1_scope_off "${_RNG}s/cn_certified_emission cbg_validate_waiver/cn_certified_emission cbg_init/"
_gm s2_scope_typo "${_RNG}s/emission cbg_validate_waiver/emission cbg_validate_waive/"
_gm s4_scope_sibling "${_RNG}s/emission cbg_validate_waiver/emission _cbg_refuse/"
_gm o1_unreadable_fail "/^elif \[ ! -r \"\$READER\" \]; then/{n;s/cn_blind CNR-A5/cn_fail CNR-A5/}"
_gm o2_unreadable_skip "/^elif \[ ! -r \"\$READER\" \]; then/{n;s/cn_blind CNR-A5/cn_skip CNR-A5/}"
_gm o3_skip_ignores_r "s/^if \[ ! -r \"\$READER\" \] \&\& \[ \"\$STANDALONE\" -eq 1 \]; then/if [ \"\$STANDALONE\" -eq 1 ]; then/"
_gm o5_no_unreadable_leg "s/^elif \[ ! -r \"\$READER\" \]; then/elif false; then/"
_gm v2_absent_blind "s/ABSENT) cn_fail CNR-A5-WIRED-AT-SEAM/ABSENT) cn_blind CNR-A5-WIRED-AT-SEAM/"
_gm v3_star_fail "s/\*) cn_blind CNR-A5-WIRED-AT-SEAM/*) cn_fail CNR-A5-WIRED-AT-SEAM/"
_gm v4_star_skip "s/\*) cn_blind CNR-A5-WIRED-AT-SEAM/*) cn_skip CNR-A5-WIRED-AT-SEAM/"
_gm v5_absent_pass "s/PRESENT) cn_pass CNR-A5-WIRED-AT-SEAM/PRESENT|ABSENT) cn_pass CNR-A5-WIRED-AT-SEAM/"
_gm v7_blind_pass "s/^\\([[:space:]]*\\)\\*) cn_blind CNR-A5/\\1INSTRUMENT_BLIND) cn_pass CNR-A5-WIRED-AT-SEAM mutant ;;\\n\\1*) cn_blind CNR-A5/"
_gm f1_fixed "${_RNG}s/cn_certified_emission cbg_validate_waiver -E/cn_certified_emission cbg_validate_waiver -F/"
_gm f3_icase "${_RNG}s/cn_certified_emission cbg_validate_waiver -E/cn_certified_emission cbg_validate_waiver '-E -i'/"
_gm q1_drop "${_RNG}s/control_needle_(ABSENT|BLIND)/control_needle_(ABSENT)/"
_gm q3_bad_regex "${_RNG}s/control_needle_(ABSENT|BLIND)/control_needle_(ABSENT|BLIND/"
_gm q2_drop_absent "${_RNG}s/control_needle_(ABSENT|BLIND)/control_needle_(BLIND)/"
# G_cnr_s3_scope_not_reset: EQUIVALENT BY CONSTRUCTION and by the review's own allowance. The scope is now an ARGUMENT of the
# call, not an ambient variable, so there is no state that could be left set after A5; A5 is also the last certifier call.

# --- v3: pinned-drive gate mutants (G1-G3) and drive-file mutants (D1-D4), judged by the panel vector (S5-5) ---
_gm G1_drop_D7 's/ "\$CBG_D6" "\$CBG_D7"$/ "$CBG_D6"/'
_gm G2_only_D1 's/^\( *\)set -- .*$/\1set -- "$CBG_D1"/'
_gm G3_no_drives 's/^\( *\)set -- "\$CBG_D1".*$/\1set --/'
_gm G4_pin_check_dropped 's/_a5_dok=1; \[ "\$#" -eq 7 \] \&\& \[ "\${CBG_DRIVE_COUNT:-0}" = 7 \] || _a5_dok=0/_a5_dok=1/'
_dm() {  # <id> <sed-expr>  drive-file mutant: a gate dir whose lib/cbg_seam_drives.sh is mutated
    mkdir -p "$NN_TMP/d_$1/lib" && cp "$GATE_SRC" "$NN_TMP/d_$1/" && cp "$SELF_DIR"/lib/*.sh "$NN_TMP/d_$1/lib/"
    sed "$2" "$SELF_DIR/lib/cbg_seam_drives.sh" > "$NN_TMP/d_$1/lib/cbg_seam_drives.sh"
    if cmp -s "$SELF_DIR/lib/cbg_seam_drives.sh" "$NN_TMP/d_$1/lib/cbg_seam_drives.sh"; then bad "MUTANT D_$1 did not apply"; return; fi
    _gp=$(_panel "$NN_TMP/d_$1/cm_control_needle_required.sh")
    if [ "$_gp" != "$_base_panel" ]; then ok "MUTANT D_$1 killed (panel vector differs)"; else bad "MUTANT D_$1 SURVIVED (panel vector identical)"; fi
}
_dm D1_valid_row_expired 's/2999-01-01/1999-01-01/'
_dm D2_all_drives_are_D1 "s/^CBG_D\\([2-7]\\)=.*/CBG_D\\1='cbg_validate_waiver w1'/"
_dm D3_drives_without_id 's/cbg_validate_waiver w1/cbg_validate_waiver/g'
_dm D4_authoriser_not_rostered 's/alice\\tAlice\\tlead/carol\\tCarol\\tlead/'
_dm D5_count_lowered 's/^CBG_DRIVE_COUNT=7/CBG_DRIVE_COUNT=6/'

rm -rf "${NN_TMP:?}"

# --- the tracked library was never touched -----------------------------------
sum_after=$(sha256sum "$LIB" | cut -d' ' -f1)
if [ "$sum_before" = "$sum_after" ]; then ok "tracked library unchanged (sha256 $sum_before) — single-resource-owner respected (§11.4.84)"
else bad "the TRACKED library changed during this run ($sum_before -> $sum_after); that is a working-tree violation, not a test result"; fi

say ''
if [ "$fails" -eq 0 ]; then
    say '=== MUTATION PAIR VALID — CNR-A3 is load-bearing on the needle-hits comparison ==='
    exit 0
fi
say "=== PAIR NOT DEMONSTRATED ($fails failed) ==="
exit 1
