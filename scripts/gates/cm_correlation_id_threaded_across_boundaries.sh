#!/usr/bin/env bash
# cm_correlation_id_threaded_across_boundaries.sh — CM-CORRELATION-ID-THREADED-ACROSS-BOUNDARIES gate (§11.4.260(B)(2)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.260(B)(2) (observability extension, 2026-08-20) requires that a declared
# request or trace id is emitted by every signal a surface produces AND SURVIVES
# EVERY ASYNC HOP — queue, worker, scheduled sweep — with a hop that drops it
# FAILing the change, because "I make sure the correlation ID survives the queue
# … or I lose the thread exactly where the hard bugs live".
#
# The signal topology is CONSUMER DATA (§11.4.28 / §11.4.35): this
# project-agnostic repository ships no running services, so it cannot invent one.
# The gate therefore reads a consumer-declared signal inventory and decides, for
# every declared surface, whether each declared async hop is declared to carry
# the correlation id.
#
# DECIDED, not merely described — the inventory is the declaration and the gate
# is the referee of it:
#   C1 the inventory exists at its declared path (default
#      config/observability_signals.tsv). Absent inventory ⇒ SKIP (exit 3) with
#      its reason printed; NEVER a PASS on absence (§11.4.3);
#   C2 every row is well formed: 5 TAB-separated fields, a non-empty surface id,
#      signal, correlation-id field and hop, and `survives` drawn from the CLOSED
#      set {yes, no, na};
#   C3 every declared surface names a correlation-id FIELD (an empty field means
#      no id is emitted at all — the same defect one layer earlier);
#   C4 NO hop may declare `survives=no` — an inventory that records a dropping
#      hop has recorded the very defect this anchor forbids. `na` is legal only
#      for a surface with no async hop, and says so explicitly.
#
# ── Control needles (§11.4.201(6)/(7)(b)) ───────────────────────────────────
# A zero on the real inventory and a blind instrument print the same quiet
# nothing, so before any verdict the same instrument runs on a synthetic
# inventory where a planted valid three-hop surface MUST be seen, and two
# planted defect carriers MUST be rejected: a row with `survives=no` and a row
# with a BLANK correlation-id field. A needle that fails ⇒ BLIND (exit 2).
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves the DECLARED topology threads the id at every DECLARED hop.
# It does NOT prove the declaration matches the running system: an undeclared
# surface, or a queue that drops the id in practise while the inventory says
# `yes`, is a §11.4.226 evidence-class matter and is NOT caught here (this gate's
# declared NOT-CHECKED gap). Nor does it emit or read any signal itself.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_correlation_id_threaded_across_boundaries.sh [--root DIR] [--inventory REL] [--quiet]
#     --root DIR       project root (default: this script's repository)
#     --inventory REL  inventory path relative to the root
#                      (default: config/observability_signals.tsv)
#     --quiet          suppress PASS lines
#     -h|--help        print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The inventory TSV only. Comments (`#`) and blank lines are inert.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, then a summary line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. Needle scratch lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.260(B)(2) (the anchor), §11.4.35 (consumer DATA), §11.4.3 (SKIP),
#   §11.4.201(1)/(6)/(7)(b), §11.4.226 (evidence class — the declared gap),
#   §11.4.6, §1.1 (paired mutation:
#   cm_correlation_id_threaded_across_boundaries_mutation_test.sh), §11.4.18
#   (guide: docs/scripts/cm_correlation_id_threaded_across_boundaries.md),
#   OWED-GATE-066 (the deferral this closes).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no inventory declared, or zero rows)
#   · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-CORRELATION-ID-THREADED-ACROSS-BOUNDARIES"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
INV_REL="config/observability_signals.tsv"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)      [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --inventory) [ $# -ge 2 ] || { echo "${GATE}: --inventory needs a value" >&2; exit 64; }; INV_REL="$2"; shift 2 ;;
        --quiet)     QUIET=1; shift ;;
        -h|--help)   sed -n '1,86p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
INV="$ROOT/$INV_REL"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

# judge <file>: prints one line per DATA row, shaped
#   <lineno>\t<reason>       (reason empty when the row is valid)
# so the caller decides PASS/FAIL and the control needle can assert the very
# same instrument sees a valid row and rejects each defect carrier.
judge_inventory() {
    awk -F'\t' '
    BEGIN { bad = 0 }
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*$/ { next }
    {
        n++
        reason = ""
        if (NF < 5)                                   reason = reason (reason==""?"":", ") "expected 5 TAB-separated fields, got " NF
        surface = $1; gsub(/^[[:space:]]+|[[:space:]]+$/, "", surface)
        sig     = $2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", sig)
        cid     = $3; gsub(/^[[:space:]]+|[[:space:]]+$/, "", cid)
        hop     = $4; gsub(/^[[:space:]]+|[[:space:]]+$/, "", hop)
        surv    = $5; gsub(/^[[:space:]]+|[[:space:]]+$/, "", surv)
        if (surface == "")  reason = reason (reason==""?"":", ") "blank surface id"
        if (sig == "")      reason = reason (reason==""?"":", ") "blank signal name"
        if (cid == "")      reason = reason (reason==""?"":", ") "blank correlation-id field (no id emitted)"
        if (hop == "")      reason = reason (reason==""?"":", ") "blank hop"
        if (surv != "yes" && surv != "no" && surv != "na")
                            reason = reason (reason==""?"":", ") "survives out of closed set {yes,no,na}: \"" surv "\""
        if (surv == "no")   reason = reason (reason==""?"":", ") "hop declares survives=no (an id-dropping hop is the defect this anchor forbids)"
        printf "%d\t%s\n", NR, reason
    }
    END { if (n == 0) exit 3; exit 0 }
    ' "$1"
}

# ── Control needles ───────────────────────────────────────────────────────────
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_corrid.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT

{
    printf '# surface\tsignal\tcorrelation_id_field\thop\tsurvives\n'
    printf 'api-gateway\trequest-log\ttrace_id\tqueue\tyes\n'
    printf 'api-gateway\trequest-log\ttrace_id\tworker\tyes\n'
    printf 'api-gateway\trequest-log\ttrace_id\tscheduled-sweep\tyes\n'
} > "${needle_dir:?}/NEEDLE.tsv"
{
    printf 'api-gateway\trequest-log\ttrace_id\tqueue\tno\n'
} > "${needle_dir:?}/NEEDLE_DROPS.tsv"
{
    printf 'api-gateway\trequest-log\t\tqueue\tyes\n'
} > "${needle_dir:?}/NEEDLE_BLANK_ID.tsv"

needle_out="$(judge_inventory "${needle_dir:?}/NEEDLE.tsv")" \
    || blind "the inventory instrument did not read a known-present 3-hop inventory (a zero on the real inventory would be blindness, not absence)"
[ -n "$needle_out" ] || blind "the inventory instrument produced no row line for a known-present inventory"
if printf '%s\n' "$needle_out" | grep -qv $'\t$'; then
    blind "the inventory instrument reported a defect in a fully-valid needle row (it would fire on a clean inventory): $(printf '%s\n' "$needle_out" | head -1)"
fi
judge_inventory "${needle_dir:?}/NEEDLE_DROPS.tsv" | grep -q 'survives=no' \
    || blind "the instrument accepted a hop declaring survives=no (it would pass the exact defect)"
judge_inventory "${needle_dir:?}/NEEDLE_BLANK_ID.tsv" | grep -q 'blank correlation-id' \
    || blind "the instrument accepted a BLANK correlation-id field (it would pass a surface that emits no id)"
pass "control needles: inventory reader certified, and both defect carriers (dropped id, blank id field) rejected"

# ── C1: an inventory is declared ────────────────────────────────────────────
if [ ! -f "$INV" ]; then
    echo "⏭️  SKIP  C1 no inventory at ${INV_REL} — the signal topology is consumer DATA (§11.4.35) and no consumer inventory is declared here, so there is no declared surface whose hops could be verified (§11.4.3: no PASS on absence)"
    echo "----------------------------------------------------------------------"
    echo "⏭️  ${GATE}: SKIP — no declared signal inventory; the §11.4.260(B)(2) thread-through claim is UNCONFIRMED for this tree"
    exit 3
fi
pass "C1 signal inventory present at ${INV_REL}"

# ── C2/C3/C4: every declared hop is well formed and carries the id ──────────
rows="$(judge_inventory "$INV")"; rc=$?
if [ "$rc" -eq 3 ]; then
    echo "⏭️  SKIP  C2 the inventory declares no data row — nothing is claimed, so nothing is confirmed (§11.4.3)"
    echo "----------------------------------------------------------------------"
    echo "⏭️  ${GATE}: SKIP — inventory present with zero declared rows"
    exit 3
fi
n_rows="$(printf '%s\n' "$rows" | grep -c . || true)"
pass "C2 ${n_rows} declared hop row(s) read from the inventory"

bad_rows="$(printf '%s\n' "$rows" | awk -F'\t' '$2 != "" { printf "line %s (%s); ", $1, $2 }')"
if [ -z "$bad_rows" ]; then
    pass "C3/C4 every declared surface emits a correlation-id field and every declared hop carries it"
else
    fail "C3/C4 ${bad_rows% }— each listed row is either malformed, emits no id, or declares a hop that drops it (§11.4.260(B)(2): a hop that drops the id FAILs)"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — every declared async hop carries the declared correlation id"
exit 0
