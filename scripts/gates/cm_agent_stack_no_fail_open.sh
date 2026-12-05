#!/usr/bin/env bash
# =============================================================================
# cm_agent_stack_no_fail_open.sh — CM-AGENT-STACK-NO-FAIL-OPEN gate (CON-656).
#
# ── The CLASS this gate binds (not the six instances) ─────────────────────────
# The stack-conflict audit (docs/qa/stack_conflict_audit_2026_12_05/AUDIT.md, rows
# SC-04, SC-05, SC-06, SC-12, SC-14) found six defects that are three classes:
#
#   (1) FAIL-OPEN DEFAULT      a switch whose permissive value turns an approval
#                              prompt into an approval (§11.4.252)
#   (2) DUPLICATE AUTHORITY     two files declaring one fact, where the loser
#                              silently drops a capability (§11.4.106)
#   (3) UNBOUNDED HOOK          a hook with no timeout, i.e. a hook that can stall
#                              every tool call with no bound (§11.4.232)
#
# The instances are declared as DATA in scripts/agent_stack/policy.tsv and
# evaluated by ONE analyzer (scripts/agent_stack/agent_stack_lib.py) that the
# verifier, the applier and this gate all share. A NEW instance of a known class
# therefore fails this gate the moment it is declared — it does not need new code
# here (§11.4.224).
#
# ── Assertions ───────────────────────────────────────────────────────────────
#   AS-1  the analyzer + policy exist and are runnable                  (structure)
#   AS-2  the analyzer's OWN golden fixtures hold: every class FIRES on a
#         dangerous artifact, and NONE fires on a correct stack, with a declared-
#         grant negative control and BLIND-not-PASS (§11.4.201(1)/(6))  (RUNTIME)
#   AS-3  the REPOSITORY's own declarations are safe: repo-scope authority present,
#         every declared hook emitter carries its budget token, no repo config
#         fails a rule — measured against an EMPTY temp home so the verdict is
#         hermetic and identical on every host                      (RUNTIME)
#   AS-4  the HOST's live posture is REPORTED (never silently skipped). It FAILs
#         only when HELIX_AGENT_STACK_ENFORCE=1 — see HONEST BOUNDARY.  (RUNTIME)
#
# ── HONEST BOUNDARY (§11.4.6) — why AS-4 is report-only by default ───────────
# AS-3 is the part this repository controls and is always enforced. AS-4 judges
# the OPERATOR's host, which this repository cannot change from a build: the
# audit's own resolution is "fix the templates/installer, give the conductor the
# apply commands". A pre-build gate that hard-failed on an un-applied host would
# block every build on a machine nobody has run the applier on yet — a false
# refusal (§11.4.201(1)) — and would train operators to ignore the gate. So AS-4
# prints the measured posture and the exact apply command, and turns into a hard
# assertion the moment the operator declares the host governed
# (HELIX_AGENT_STACK_ENFORCE=1, the seam the release/QA path sets).
#
# ── Usage / env ─────────────────────────────────────────────────────────────
#   bash cm_agent_stack_no_fail_open.sh [--root DIR] [--selftest]
#   HELIX_AGENT_STACK_POLICY  override the policy DATA file (forwarded)
#   HELIX_AGENT_STACK_ENFORCE 1 = AS-4 becomes a hard assertion
#   HELIX_AGENT_STACK_HOME    the home to judge for AS-4 (default $HOME; tests use
#                             a temp fixture — the live home is NEVER written)
# Output: one "CM-VERDICT<TAB>ID<TAB>VERDICT<TAB>message" line per assertion,
#         then a closing PASS/FAIL/BLIND line.
# Exit  : 0 every assertion PASS · 1 an assertion FAILed · 2 BLIND (the analyzer
#         or python3 is absent, so nothing was judged — never a pass).
# Side-effects: NONE. Read-only; fixtures live in mktemp -d and are removed.
# Deps  : bash, python3 (>= 3.8), mktemp.
# Xref  : §11.4.252 · §11.4.201(1)(6)(7) · §11.4.232 · §11.4.106 · §11.4.224 ·
#         docs/manuals/agent_stack_policy_manual.md · CON-656 · SC-04/05/06/12/14
# Classification: universal (§11.4.17).
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_ID=CM-AGENT-STACK-NO-FAIL-OPEN
ROOT="$REPO"
DO_SELFTEST=0
while [ $# -gt 0 ]; do
    case $1 in
        --root) ROOT=$2; shift 2 ;;
        --selftest) DO_SELFTEST=1; shift ;;
        -h|--help) sed -n '2,52p' "$0"; exit 0 ;;
        *) echo "unknown argument: $1" >&2; exit 2 ;;
    esac
done

ANALYZER="$ROOT/scripts/agent_stack/agent_stack_lib.py"
VERIFIER="$ROOT/scripts/agent_stack/verify_agent_stack_policy.py"
APPLIER="$ROOT/scripts/agent_stack/apply_agent_stack_policy.py"
POLICY="${HELIX_AGENT_STACK_POLICY:-$ROOT/scripts/agent_stack/policy.tsv}"

fail=0
blind=0
say() { printf '%s\t%s\t%s\t%s\n' "CM-VERDICT" "$GATE_ID/$1" "$2" "$3"; }
verdict() {
    local id=$1 st=$2 msg=$3
    say "$id" "$st" "$msg"
    case $st in FAIL) fail=1 ;; BLIND) blind=1 ;; esac
}

# ── AS-1: the mechanism is present ──────────────────────────────────────────
if ! command -v python3 >/dev/null 2>&1; then
    verdict AS-1-MECHANISM-PRESENT BLIND "python3 is absent, so the analyzer cannot run and NOTHING was judged (a skip is not a pass)"
    echo "$GATE_ID: BLIND"
    exit 2
fi
missing=""
for f in "$ANALYZER" "$VERIFIER" "$POLICY"; do [ -r "$f" ] || missing="$missing $f"; done
if [ -n "$missing" ]; then
    verdict AS-1-MECHANISM-PRESENT FAIL "missing:$missing — the gate has nothing to assert with"
    echo "$GATE_ID: FAIL"
    exit 1
fi
rows=$(grep -cEv '^[[:space:]]*(#|$)' "$POLICY" || true)
verdict AS-1-MECHANISM-PRESENT PASS "analyzer + policy present; ${rows:-0} policy row(s) declared in $POLICY"

# ── AS-2: the analyzer's own classes fire, and do not over-fire ─────────────
# A gate whose analyzer cannot fail is decoration; a gate whose analyzer refuses a
# correct stack is a false-refusal engine. The selftest asserts BOTH.
if out=$(python3 "$VERIFIER" --selftest --policy "$POLICY" 2>&1); then
    verdict AS-2-ANALYZER-SELFTEST-PASSES PASS "$(printf '%s' "$out" | grep -m1 '^SUMMARY' | tr '\t' ' ')"
else
    rc=$?
    verdict AS-2-ANALYZER-SELFTEST-PASSES FAIL "the analyzer's own golden fixtures do not hold (rc=$rc): $(printf '%s' "$out" | grep -m3 '^FAIL' | tr '\n' ' ')"
fi

# ── AS-3: the repository's own declarations are safe (hermetic) ─────────────
EMPTY_HOME="$(mktemp -d "${TMPDIR:-/tmp}/cm_agent_stack_gate.XXXXXX")" || {
    verdict AS-3-REPO-SCOPE-SAFE BLIND "cannot create a temp home, so the hermetic repo-scope run could not happen"
    echo "$GATE_ID: BLIND"; exit 2
}
trap 'rm -rf -- "$EMPTY_HOME"' EXIT INT TERM
if out3=$(python3 "$VERIFIER" --home "$EMPTY_HOME" --root "$ROOT" --policy "$POLICY" 2>&1); then
    verdict AS-3-REPO-SCOPE-SAFE PASS "$(printf '%s' "$out3" | grep -m1 '^SUMMARY' | tr '\t' ' ')"
else
    rc3=$?
    detail=$(printf '%s' "$out3" | grep -E '^(FAIL|BLIND)' | head -6 | cut -f2 | tr '\n' ' ')
    case $rc3 in
        1) verdict AS-3-REPO-SCOPE-SAFE FAIL "the repository's own declarations violate the declared posture: ${detail:-see the verifier output}" ;;
        2) verdict AS-3-REPO-SCOPE-SAFE BLIND "a repository-scope file could not be judged: ${detail:-see the verifier output}" ;;
        *) verdict AS-3-REPO-SCOPE-SAFE FAIL "the verifier exited $rc3 (usage/internal) — that is never a pass" ;;
    esac
fi

# ── AS-4: the LIVE host posture is reported (hard only when declared) ──────
HOST_HOME="${HELIX_AGENT_STACK_HOME:-$HOME}"
if [ -z "$HOST_HOME" ] || [ ! -d "$HOST_HOME" ]; then
    verdict AS-4-HOST-POSTURE SKIP "no usable home ($HOST_HOME) — the host posture question is not applicable here"
else
    set +e
    out4=$(python3 "$VERIFIER" --home "$HOST_HOME" --root "$ROOT" --policy "$POLICY" 2>&1)
    rc4=$?
    set -e 2>/dev/null || true
    n4=$(printf '%s' "$out4" | grep -cE '^FAIL' || true)
    summary4=$(printf '%s' "$out4" | grep -m1 '^SUMMARY' | tr '\t' ' ')
    if [ "${HELIX_AGENT_STACK_ENFORCE:-0}" = 1 ]; then
        if [ "$rc4" -eq 0 ]; then
            verdict AS-4-HOST-POSTURE PASS "host governed (HELIX_AGENT_STACK_ENFORCE=1) and clean: $summary4"
        else
            verdict AS-4-HOST-POSTURE FAIL "host governed (HELIX_AGENT_STACK_ENFORCE=1) and NOT clean (rc=$rc4): $summary4 — apply: bash $ROOT/scripts/agent_stack/apply_agent_stack_policy.py --apply --home \"\$HOME\" --root <project>"
        fi
    else
        # Report-only by default; the measured count is always printed so this is
        # never a silent skip (§11.4.103: a finding is never hidden).
        verdict AS-4-HOST-POSTURE SKIP "host posture NOT enforced here (set HELIX_AGENT_STACK_ENFORCE=1 to enforce): ${n4:-0} finding(s) on $HOST_HOME — $summary4 — fix with: bash $ROOT/scripts/agent_stack/apply_agent_stack_policy.py --apply --home \"\$HOME\" --root <project>"
    fi
fi

[ "$DO_SELFTEST" -eq 1 ] && echo "($GATE_ID selftest mode: assertions above are the whole test)"

if [ "$fail" -ne 0 ]; then echo "$GATE_ID: FAIL"; exit 1; fi
if [ "$blind" -ne 0 ]; then echo "$GATE_ID: BLIND"; exit 2; fi
echo "$GATE_ID: PASS"
exit 0
