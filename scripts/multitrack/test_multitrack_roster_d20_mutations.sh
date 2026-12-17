#!/usr/bin/env bash
# =============================================================================
# test_multitrack_roster_d20_mutations.sh — paired §1.1 mutations for the D20
#     roster guard (claude1..claude5 are never alias-roster entries) in
#     lib/roster.sh and multitrack_balance.sh.
# -----------------------------------------------------------------------------
# Adopted from the round-2 independent review of the live Claude matrix vehicle
# (reviewer mutants RX17, RX18; §11.4.194(6)(d)): each mutant is now a committed
# row that one of the four roster suites must kill by a FAIL assertion.
#   RX17  lib/roster.sh: claude5 dropped from the D20 name set
#   RX18  multitrack_balance.sh: the D20 name check of the balancer disabled
# For every row, in a SCRATCH shared clone of this checkout with the working
# tree's scripts/multitrack and scripts/lib copied over it:
#   (apply)   the anchor occurs exactly once (else the row FAILs: blind);
#   (kill)    the mutant makes at least one of the four suites exit non-zero
#             AND print a FAIL line (a crash without a FAIL line is reported,
#             and counted as a FAIL of this suite, never as a kill);
#   (control) before any row, the unmutated scratch tree: all four exit 0.
# Suites: test_multitrack_roster_module.sh, test_multitrack_balance_roster.sh,
#   test_multitrack_roster_parity.sh, test_multitrack_default_roster_no_native.sh
# Usage: bash scripts/multitrack/test_multitrack_roster_d20_mutations.sh
# Inputs: TMPDIR (scratch root, default /tmp).
# Outputs: PASS/FAIL lines and "RESULT: pass=N fail=M"; exit 0 only when fail=0.
# Side-effects: one scratch dir, removed with safe_rm_rf (§11.4.287) on exit;
#   this checkout is never written. No claude, no native dir, no network.
# Dependencies: bash, git, cp, mktemp, and what the four suites need.
# =============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u

SELF_DIR=$(cd "$(dirname "$0")" && pwd)
CONST_ROOT=$(cd "${SELF_DIR:?}" && git rev-parse --show-toplevel 2>/dev/null)
[ -n "$CONST_ROOT" ] || { echo "FATAL: not inside a git checkout"; exit 90; }
# shellcheck source=../lib/safe_rm.sh
. "$CONST_ROOT/scripts/lib/safe_rm.sh" || { echo "FATAL: cannot source safe_rm.sh"; exit 90; }

PASS=0; FAIL=0
pass() { PASS=$((PASS+1)); echo "PASS: $*"; }
fail() { FAIL=$((FAIL+1)); echo "FAIL: $*"; }

W=$(mktemp -d "${TMPDIR:-/tmp}/rosmut.XXXXXX") || { echo "FATAL: mktemp"; exit 90; }
cleanup() { safe_rm_rf "${W:?}" >/dev/null 2>&1 || true; }
trap cleanup EXIT

SUITES="test_multitrack_roster_module.sh test_multitrack_balance_roster.sh test_multitrack_roster_parity.sh test_multitrack_default_roster_no_native.sh"

fresh_tree() {  # $1 = dest; a shared clone plus the working tree's scripts/multitrack and scripts/lib
    git clone -q --shared "$CONST_ROOT" "$1" 2>/dev/null || return 1
    cp -a "$CONST_ROOT/scripts/multitrack/." "$1/scripts/multitrack/" || return 1
    cp -a "$CONST_ROOT/scripts/lib/." "$1/scripts/lib/" || return 1
}

run_suites() {  # $1 = tree; prints "ok" | "killed:<suite>:<first FAIL line>" | "crash:<suite>"
    local s out rc
    for s in $SUITES; do
        out=$(cd "$1" && timeout 600 bash "scripts/multitrack/$s" 2>&1); rc=$?
        if [ "$rc" -ne 0 ]; then
            if printf '%s\n' "$out" | grep -q '^FAIL'; then
                echo "killed:$s:$(printf '%s\n' "$out" | grep -m1 '^FAIL' | cut -c1-120)"
            else
                echo "crash:$s:rc=$rc"
            fi
            return 0
        fi
    done
    echo ok
}

# control: the unmutated tree passes every suite
fresh_tree "$W/control" || { echo "FATAL: cannot build the scratch tree"; exit 90; }
r=$(run_suites "$W/control")
[ "$r" = ok ] && pass "control: the unmutated tree passes all four roster suites" || fail "control: the unmutated tree fails ($r)"

# row: name | file | anchor | replacement   (python does the exact single replacement)
mutate() {  # $1 tree $2 file $3 anchor $4 replacement -> prints the match count
    python3 -I - "$1/$2" "$3" "$4" <<'PY'
import sys
p, a, b = sys.argv[1:4]
s = open(p).read()
n = s.count(a)
if n == 1:
    open(p, "w").write(s.replace(a, b))
print(n)
PY
}

row() {  # $1 name $2 file $3 anchor $4 replacement
    local d="$W/m.$((PASS+FAIL))" n r
    fresh_tree "$d" || { fail "$1: cannot build the scratch tree"; return; }
    n=$(mutate "$d" "$2" "$3" "$4")
    if [ "$n" != 1 ]; then fail "$1: MUTATION-DID-NOT-APPLY (blind, matches=$n)"; return; fi
    r=$(run_suites "$d")
    case "$r" in
        killed:*) pass "$1: KILLED <- ${r#killed:}" ;;
        crash:*)  fail "$1: KILLED-BY-CRASH only, no FAIL assertion (${r#crash:})" ;;
        *)        fail "$1: SURVIVED" ;;
    esac
}

row "RX17 roster: claude5 not a D20 name" scripts/multitrack/lib/roster.sh \
    'claude1|claude2|claude3|claude4|claude5) return 0' 'claude1|claude2|claude3|claude4) return 0'
row "RX18 balancer: D20 check disabled" scripts/multitrack/multitrack_balance.sh \
    'if mt_roster_is_d20_name "${_r%%,*}"; then' 'if mt_roster_is_d20_name "${_r%%,*}" && false; then'

echo "RESULT: pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
