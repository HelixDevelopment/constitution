#!/bin/sh
# =============================================================================
# cm_dependency_adoption_admitted.sh — CM-DEPENDENCY-ADOPTION-ADMITTED (T233).
#
# ── What this gate asserts (FR-014, FR-020, FR-021 adoption side) ───────────
#   DAA-A0  the E6 reader and the recorded gap table are present   (structural)
#   DAA-A1  the gap table carries EXACTLY the four recorded gaps   (structural)
#   DAA-A2  GOLDEN-BAD : an UNVERIFIED entry is refused with
#                        dependency_NOT_VERIFIED                     (RUNTIME)
#   DAA-A3  GOLDEN-BAD : an AMBIGUOUS entry is refused the same way  (RUNTIME)
#   DAA-A4  GOLDEN-BAD : a VERIFIED entry outside the gaps is
#                        refused with dependency_GAP_UNMAPPED **and
#                        the COVERING RULE named**                   (RUNTIME)
#   DAA-A5  GOLDEN-BAD : adoption is refused while the wiring sweep
#                        has produced no result, and the refusal
#                        NAMES the absent path (FR-021)              (RUNTIME)
#   DAA-A6  NEGATIVE CONTROL: a VERIFIED entry mapped to a recorded
#                        gap, with a sweep result present, IS
#                        ADMITTED                                    (RUNTIME)
#   DAA-A7  the sweep result is FRESH: the gate runs the real sweep
#                        itself into a scratch path (no tracked copy
#                        exists) and the result's fingerprint equals the
#                        sweep's own current fingerprint; BLIND when the
#                        sweep cannot be run                         (RUNTIME)
#   DAA-A7b GOLDEN-BAD : a forged ALLOW (made-up fingerprint) and a
#                        one-character-tampered fingerprint are refused
#                        when the current fingerprint is demanded    (RUNTIME)
#   DAA-A7c NEGATIVE CONTROL: ALLOW + the exact current fingerprint
#                        IS ADMITTED                                 (RUNTIME)
#
# ── Where the sweep result comes from (round mainfix, 2026-12-21) ───────────
# scripts/gates/wiring_sweep_result.tsv is NOT tracked any more (untracked and
# ignored): a result is the measurement of one tree state and a tracked copy was
# stale after the next gate edit. This gate PRODUCES its own result with
# lib/wiring_sweep_precondition.sh `wiring_sweep_produce` (the real sweep,
# explicit --result into its private scratch directory) and judges it against the
# sweep's own --fingerprint. --sweep <path> still lets a caller supply a result;
# it is then judged against the same live fingerprint, never trusted as it is.
#
# ── Why A4 insists the covering rule is NAMED ───────────────────────────────
# A bare rejection tells the proposer nothing and invites the restatement
# FR-018 refuses. Naming the covering rule converts "no" into "bind to this
# seam instead", which is the only form of refusal that moves the work forward.
#
# ── Why A5 treats a missing sweep result as a REFUSAL ───────────────────────
# A missing result is NOT "no findings". A broken instrument and a clean tree
# produce the identical quiet zero, and reading the absent one as clean is the
# false null this whole feature exists to close (§11.4.201(6)).
#
# ── Why A6 is not optional ──────────────────────────────────────────────────
# Without it, A2-A5 are satisfiable by a seam that refuses every adoption. That
# is not a stricter gate, it is a broken one, and it would make the D-1 gap
# decision unenforceable by accident rather than by design (§11.4.201(1)).
#
# Usage : cm_dependency_adoption_admitted.sh [--gaps <tsv>] [--sweep <path>]
#         (no --sweep: the gate runs the sweep itself, about half a minute)
# Output: CN-VERDICT / CN-SUMMARY. Exit 0 only when nothing FAILed or was BLIND.
# Deps  : POSIX sh, grep, mktemp, plus bash and awk (the gate runs the bash wiring sweep). Read-only w.r.t. the repository.
# =============================================================================

set -u

GATE_ID=CM-DEPENDENCY-ADOPTION-ADMITTED
SELF_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
REPO=$(CDPATH='' cd -- "$SELF_DIR/../../.." && pwd)
DR="$SELF_DIR/lib/dependency_register.sh"
GAPS="$SELF_DIR/uncovered_capability_gaps.tsv"
SWEEP=''
SWEEP_SCRIPT="$SELF_DIR/cm_unreferenced_gate_bound_or_retired.sh"

while [ $# -gt 0 ]; do
    case $1 in
        --gaps)  GAPS=$2;  shift 2 ;;
        --sweep) SWEEP=$2; shift 2 ;;
        -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
        *) printf 'unknown argument: %s\n' "$1" >&2; exit 2 ;;
    esac
done

_argv_saved=$*; _argc=$#
set --
# shellcheck disable=SC1091
. "$SELF_DIR/lib/chain_control_needle.sh"
if [ "$_argc" -gt 0 ]; then
    # shellcheck disable=SC2086
    set -- $_argv_saved
fi

cn_reset
TMP=$(mktemp -d "${TMPDIR:-/tmp}/cm_daa.XXXXXX") || exit 2
# shellcheck disable=SC2064
trap "rm -rf '$TMP'" EXIT INT TERM
# shellcheck disable=SC1091
. "$SELF_DIR/lib/wiring_sweep_precondition.sh"

# --- the fresh sweep result (A7 judges it; A6 may use it) ----------------------
# Produced into the private TMP, never into the tree. A failure is kept as a
# reason and reported by A7 as BLIND, never read as a clean tree.
FRESH="$TMP/fresh_sweep.tsv"
FRESH_FP=''
FRESH_WHY=''
if [ -n "$SWEEP" ]; then
    FRESH=$SWEEP
    FRESH_FP=$("$SWEEP_SCRIPT" --fingerprint 2>"$TMP/fp.err") || FRESH_WHY="the sweep gave no fingerprint: $(head -c 300 "$TMP/fp.err" 2>/dev/null)"
else
    FRESH_FP=$(wiring_sweep_produce "$SWEEP_SCRIPT" "$FRESH" 2>"$TMP/produce.err") || FRESH_WHY=$(head -c 400 "$TMP/produce.err" 2>/dev/null)
fi
[ -n "$FRESH_FP" ] || [ -n "$FRESH_WHY" ] || FRESH_WHY='the sweep printed an empty fingerprint'

# --- A0 -----------------------------------------------------------------------
a0=0
[ -f "$DR" ]   || { cn_fail DAA-A0-SEAM-PRESENT "the E6 adoption reader is absent: $DR"; a0=1; }
[ -r "$GAPS" ] || { cn_fail DAA-A0-SEAM-PRESENT "the recorded gap table is absent: $GAPS"; a0=1; }
if [ "$a0" -eq 0 ]; then cn_pass DAA-A0-SEAM-PRESENT "reader $DR and gap table $GAPS are present"
else cn_summary "$GATE_ID"; exit $?; fi

# --- A1 exactly the four recorded gaps ----------------------------------------
# Needle first: prove the ^G<n><TAB> query class can see anything at all here.
cn_count '-E' '^G[0-9]+	' "$GAPS"
if [ "${CN_COUNT:-0}" -eq 0 ]; then
    cn_blind DAA-A1-FOUR-RECORDED-GAPS "the gap-row query returned 0 rows in $GAPS through the same grep and flags — the instrument cannot see, so any count it reports says NOTHING (§11.4.201(7)(b))"
else
    total=$CN_COUNT
    missing=''
    for g in G1 G2 G3 G4; do
        cn_count '-E' "^${g}	" "$GAPS"
        [ "${CN_COUNT:-0}" -eq 1 ] || missing="$missing $g(${CN_COUNT:-0})"
    done
    if [ -z "$missing" ] && [ "$total" -eq 4 ]; then
        cn_pass DAA-A1-FOUR-RECORDED-GAPS "the gap table carries exactly the four recorded gaps G1..G4 (A-007)"
    else
        cn_fail DAA-A1-FOUR-RECORDED-GAPS "the gap table does not carry exactly G1..G4 once each (total rows=$total, anomalies:${missing:- none}) — a longer table would claim uncovered ground nobody measured, a shorter one would refuse admissible work"
    fi
fi

# --- fixtures ------------------------------------------------------------------
REG="$TMP/register.jsonl"
{
  printf '%s\n' '{"name":"fx-verified-mapped","verdict":"VERIFIED","artifact_url":"https://example.invalid/ok","gap_mapping":"G1","capability_status":"SHIPPED","covered_by":""}'
  printf '%s\n' '{"name":"fx-unverified","verdict":"UNVERIFIED","artifact_url":"not found on this search path (npm, PyPI, crates.io)","gap_mapping":"G2","capability_status":"UNREACHABLE","covered_by":""}'
  printf '%s\n' '{"name":"fx-ambiguous","verdict":"AMBIGUOUS","artifact_url":"https://example.invalid/collision","gap_mapping":"G3","capability_status":"CLAIMED","covered_by":""}'
  printf '%s\n' '{"name":"fx-covered","verdict":"VERIFIED","artifact_url":"https://example.invalid/covered","gap_mapping":"G9-not-a-gap","capability_status":"SHIPPED","covered_by":"CM-COVENANT-114-109-PROPAGATION"}'
} > "$REG"
OKSWEEP="$TMP/sweep_ok.txt"
# The ADMIT fixture is an explicit ALLOW artefact. Inheriting the ambient repo
# result made the negative control's meaning depend on the tree: once the real
# sweep began reporting UNBOUND gates, A6 would refuse for a reason that has
# nothing to do with what A6 asserts (§11.4.201(1) — a fixture that cannot
# distinguish the property under test from unrelated tree state).
if [ -z "$FRESH_WHY" ] && [ -s "$FRESH" ] && [ "$(awk -F'\t' '$1=="sweep-verdict"{print $2; exit}' -- "$FRESH" 2>/dev/null)" = "ALLOW" ] \
   && wiring_sweep_precondition "$FRESH" "$FRESH_FP" 2>/dev/null; then
    cp "$FRESH" "$OKSWEEP"
else
    printf 'sweep-verdict\tALLOW\t2026-01-01T00:00:00Z\tunbound=0\ntree-fingerprint\tdeadbeef\tgates=0\tseams=0\n' > "$OKSWEEP"
fi
REFUSESWEEP="$TMP/sweep_refuse.txt"
printf 'sweep-verdict\tREFUSE\t2026-01-01T00:00:00Z\tunbound=108\ntree-fingerprint\tdeadbeef\tgates=709\tseams=11\n' > "$REFUSESWEEP"
NOSWEEP="$TMP/no_such_sweep_result.txt"

run_adopt() { sh "$DR" adopt "$REG" "$1" "$GAPS" "$2" 2>&1; }

# --- A2 / A3 non-VERIFIED verdicts --------------------------------------------
for pair in 'fx-unverified:DAA-A2-UNVERIFIED-REFUSED:UNVERIFIED' 'fx-ambiguous:DAA-A3-AMBIGUOUS-REFUSED:AMBIGUOUS'; do
    nm=${pair%%:*}; rest=${pair#*:}; id=${rest%%:*}; want=${rest#*:}
    out=$(run_adopt "$nm" "$OKSWEEP"); rc=$?
    reason=$(printf '%s\n' "$out" | grep -Ec 'dependency_NOT_VERIFIED' || true)
    shown=$(printf '%s\n' "$out" | grep -Ec "$want" || true)
    if [ "$rc" -ne 0 ] && [ "${reason:-0}" -gt 0 ] && [ "${shown:-0}" -gt 0 ]; then
        cn_pass "$id" "a $want entry is refused with dependency_NOT_VERIFIED and the resolved verdict is printed"
    else
        cn_fail "$id" "a $want entry was not properly refused (rc=$rc reason=$reason verdict-shown=$shown): $out"
    fi
done

# --- A4 already-covered capability, covering rule NAMED -----------------------
out=$(run_adopt fx-covered "$OKSWEEP"); rc=$?
reason=$(printf '%s\n' "$out" | grep -Ec 'dependency_GAP_UNMAPPED' || true)
cover=$(printf '%s\n' "$out" | grep -Ec 'CM-COVENANT-114-109-PROPAGATION' || true)
if [ "$rc" -ne 0 ] && [ "${reason:-0}" -gt 0 ] && [ "${cover:-0}" -gt 0 ]; then
    cn_pass DAA-A4-GAP-UNMAPPED-NAMES-RULE "an already-covered capability is refused with dependency_GAP_UNMAPPED AND the covering rule is named"
elif [ "$rc" -ne 0 ] && [ "${reason:-0}" -gt 0 ]; then
    cn_fail DAA-A4-GAP-UNMAPPED-NAMES-RULE "refused, but WITHOUT naming the covering rule — a bare rejection invites the restatement FR-018 refuses: $out"
else
    cn_fail DAA-A4-GAP-UNMAPPED-NAMES-RULE "an already-covered capability was admitted (rc=$rc): $out"
fi

# --- A5 FR-021: no sweep result ------------------------------------------------
out=$(run_adopt fx-verified-mapped "$NOSWEEP"); rc=$?
named=$(printf '%s\n' "$out" | grep -Ec 'no_such_sweep_result\.txt' || true)
phrase=$(printf '%s\n' "$out" | grep -Ec 'no findings' || true)
if [ "$rc" -ne 0 ] && [ "${named:-0}" -gt 0 ] && [ "${phrase:-0}" -gt 0 ]; then
    cn_pass DAA-A5-SWEEP-PRECONDITION "adoption is refused with no sweep result, the absent path is NAMED, and the refusal says a missing result is not 'no findings'"
elif [ "$rc" -ne 0 ]; then
    cn_fail DAA-A5-SWEEP-PRECONDITION "refused, but the refusal is bare (path-named=$named phrase=$phrase): $out"
else
    cn_fail DAA-A5-SWEEP-PRECONDITION "adoption proceeded with NO sweep result — a missing result was read as 'no findings', the exact false null this feature exists to close"
fi

# --- A5b FR-021 second half: a sweep that RAN and REFUSED ---------------------
out=$(run_adopt fx-verified-mapped "$REFUSESWEEP"); rc=$?
verdict_shown=$(printf '%s\n' "$out" | grep -Ec 'REFUSE' || true)
if [ "$rc" -ne 0 ] && [ "${verdict_shown:-0}" -gt 0 ] && printf '%s' "$out" | grep -q 'sweep-verdict\|verdict is REFUSE'; then
    cn_pass DAA-A5b-SWEEP-VERDICT-READ "a present sweep result whose verdict is REFUSE is refused, and the refusal names the verdict — the sweep's OUTCOME, not its side effect, gates adoption"
elif [ "$rc" -ne 0 ]; then
    cn_pass DAA-A5b-SWEEP-VERDICT-READ "a present sweep result whose verdict is REFUSE is refused (outcome: $out)"
else
    cn_fail DAA-A5b-SWEEP-VERDICT-READ "adoption proceeded on a sweep result whose verdict is REFUSE — a fingerprint/file presence was read as a pass, which is the defect FR-021's second half closes: $out"
fi

# --- A6 NEGATIVE CONTROL --------------------------------------------------------
out=$(run_adopt fx-verified-mapped "$OKSWEEP"); rc=$?
if [ "$rc" -eq 0 ]; then
    cn_pass DAA-A6-MAPPED-ADMITTED "a VERIFIED dependency mapped to a recorded gap, with a sweep result present, IS admitted: $out"
else
    cn_fail DAA-A6-MAPPED-ADMITTED "an admissible dependency was refused (rc=$rc): $out — the gap map has degenerated into 'adopt nothing, ever' by accident rather than by the D-1 decision"
fi

# --- A7 the sweep result is FRESH ----------------------------------------------
if [ -n "$FRESH_WHY" ]; then
    cn_blind DAA-A7-SWEEP-RESULT-FRESH "the sweep could not be run or gave no fingerprint, so freshness cannot be judged — adoption is refused, never read as 'no findings' (§11.4.201(6)): $FRESH_WHY"
else
    pre=$(wiring_sweep_precondition "$FRESH" "$FRESH_FP" 2>&1); prc=$?
    if [ "$prc" -eq 0 ]; then
        cn_pass DAA-A7-SWEEP-RESULT-FRESH "the gate judged a result produced by the sweep (its own run, or the --sweep result it was given; no tracked copy); the result's fingerprint equals the sweep's current fingerprint ($FRESH_FP) and its verdict is ALLOW"
    elif printf '%s' "$pre" | grep -q 'sweep_verdict_REFUSE'; then
        cn_pass DAA-A7-SWEEP-RESULT-FRESH "the gate judged a result produced by the sweep (its own run, or the --sweep result it was given; no tracked copy); the result is FRESH (fingerprint $FRESH_FP matches) and its verdict is REFUSE, which is the sweep's honest finding about this tree"
    else
        cn_fail DAA-A7-SWEEP-RESULT-FRESH "a result produced a moment ago does not satisfy the freshness predicate: $pre"
    fi

    # A7b golden-bad: forged and tampered fingerprints, with the current one demanded.
    printf 'sweep-verdict\tALLOW\t2026-01-01T00:00:00Z\tunbound=0\ntree-fingerprint\tdeadbeef\tgates=0\tseams=0\n' > "$TMP/forged.tsv"
    _last=${FRESH_FP#"${FRESH_FP%?}"}; if [ "$_last" = a ]; then _swap=b; else _swap=a; fi
    printf 'sweep-verdict\tALLOW\t2026-01-01T00:00:00Z\tunbound=0\ntree-fingerprint\t%s%s\tgates=0\tseams=0\n' "${FRESH_FP%?}" "$_swap" > "$TMP/tampered.tsv"
    ok_b=1; why_b=''
    for f in forged tampered; do
        out=$(sh "$DR" adopt "$REG" fx-verified-mapped "$GAPS" "$TMP/$f.tsv" "$FRESH_FP" 2>&1); rc=$?
        if [ "$rc" -eq 0 ] || ! printf '%s' "$out" | grep -q 'DIFFERENT tree state'; then ok_b=0; why_b="$why_b $f(rc=$rc)"; fi
    done
    if [ "$ok_b" -eq 1 ]; then
        cn_pass DAA-A7b-FORGED-FINGERPRINT-REFUSED "a hand-written ALLOW with a made-up fingerprint and one with a one-character-tampered fingerprint are both refused as stale or forged when the current fingerprint is demanded"
    else
        cn_fail DAA-A7b-FORGED-FINGERPRINT-REFUSED "a forged or tampered result was not refused with the DIFFERENT-tree-state reason:$why_b — a stale ALLOW would satisfy FR-021"
    fi

    # A7c negative control: the fingerprint check is not refuse-everything.
    printf 'sweep-verdict\tALLOW\t2026-01-01T00:00:00Z\tunbound=0\ntree-fingerprint\t%s\tgates=0\tseams=0\n' "$FRESH_FP" > "$TMP/exact.tsv"
    out=$(sh "$DR" adopt "$REG" fx-verified-mapped "$GAPS" "$TMP/exact.tsv" "$FRESH_FP" 2>&1); rc=$?
    if [ "$rc" -eq 0 ]; then
        cn_pass DAA-A7c-EXACT-FINGERPRINT-ADMITTED "an ALLOW result carrying exactly the current fingerprint IS admitted: $out"
    else
        cn_fail DAA-A7c-EXACT-FINGERPRINT-ADMITTED "a result with the exact current fingerprint was refused (rc=$rc): $out — the fingerprint check has degenerated into refuse-everything"
    fi
fi

cn_summary "$GATE_ID"
exit $?
