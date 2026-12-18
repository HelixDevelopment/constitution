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
READER="$SELF_DIR/../lib/critical_blocker_gate.sh"
fails=0
say() { printf '%s\n' "$*"; }
ok()  { say "  [ok]   $*"; }
bad() { fails=$((fails + 1)); say "  [FAIL] $*"; }
# --- needle-name guard (G3): the A5 control needle must name a symbol that EXISTS in the reader -----
# Wrong/removed needle name => the gate reports BLIND forever (the original defect: 'open_blocker_gate').
say '--- needle-name guard: A5 needle must exist in the real reader ---'
NN_TMP=$(mktemp -d "${TMPDIR:-/tmp}/cm_mor_nn.XXXXXX") || exit 2
mkdir -p "$NN_TMP/gates/lib"
cp "$SELF_DIR/cm_mechanism_observed_refusing.sh" "$NN_TMP/gates/" && cp "$SELF_DIR"/lib/*.sh "$NN_TMP/gates/lib/"
printf 'cbg_validate_waiver() { :; }\n' > "$NN_TMP/with_needle.sh"
printf '# no acceptance function here\n' > "$NN_TMP/no_needle.sh"
sed "s/'cbg_validate_waiver'/'open_blocker_gate'/" "$NN_TMP/gates/cm_mechanism_observed_refusing.sh" > "$NN_TMP/gates/mut_gate.sh"
NN_READER="$SELF_DIR/../lib/critical_blocker_gate.sh"
nn_v() { bash "$1" --reader "$2" 2>&1 | grep -F "$3" | cut -f3; }
_r=$(nn_v "$SELF_DIR/cm_mechanism_observed_refusing.sh" "$NN_READER" MOR-A5-WIRED-AT-SEAM)
if [ "$_r" != BLIND ] && [ -n "$_r" ]; then ok "real reader: MOR-A5-WIRED-AT-SEAM = $_r (needle sees the file, not BLIND)"; else bad "real reader: MOR-A5-WIRED-AT-SEAM = '$_r' — the needle name does not exist in the reader (BLIND)"; fi
_r=$(nn_v "$SELF_DIR/cm_mechanism_observed_refusing.sh" "$NN_TMP/with_needle.sh" MOR-A5-WIRED-AT-SEAM)
if [ "$_r" = FAIL ]; then ok "fixture reader holding the needle: MOR-A5-WIRED-AT-SEAM = FAIL (seeing, absence real)"; else bad "fixture reader with needle: MOR-A5-WIRED-AT-SEAM = '$_r' (expected FAIL)"; fi
_r=$(nn_v "$SELF_DIR/cm_mechanism_observed_refusing.sh" "$NN_TMP/no_needle.sh" MOR-A5-WIRED-AT-SEAM)
if [ "$_r" = BLIND ]; then ok "fixture reader without the needle: MOR-A5-WIRED-AT-SEAM = BLIND"; else bad "fixture reader without needle: MOR-A5-WIRED-AT-SEAM = '$_r' (expected BLIND)"; fi
_r=$(nn_v "$NN_TMP/gates/mut_gate.sh" "$NN_READER" MOR-A5-WIRED-AT-SEAM)
if [ "$_r" = BLIND ]; then ok "MUTANT needle renamed to open_blocker_gate: MOR-A5-WIRED-AT-SEAM = BLIND (wrong name is detected)"; else bad "MUTANT wrong needle name: MOR-A5-WIRED-AT-SEAM = '$_r' (expected BLIND)"; fi
rm -rf "${NN_TMP:?}"

[ "$_gm_rc" -eq 0 ] && [ "$fails" -eq 0 ]
exit $?
