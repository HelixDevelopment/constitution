#!/usr/bin/env bash
# cm_correlation_id_threaded_across_boundaries_mutation_test.sh — paired §1.1
# meta-test for cm_correlation_id_threaded_across_boundaries.sh
# (CM-CORRELATION-ID-THREADED-ACROSS-BOUNDARIES, §11.4.260(B)(2)).
#
# ── Purpose and mutation class ──────────────────────────────────────────────
# Proves the gate is REAL in BOTH polarities. The condition §11.4.260(B)(2)
# mandates is a property of the CONSUMER's declared signal inventory, so each
# case builds a scratch PROJECT ROOT holding its own inventory TSV and asks the
# gate to judge that root — the declared input IS the mandated subject, not a
# proxy for some other state (docs/research/root_cause_mistake_pattern.md §3.2).
#
# The two SKIP cases matter as much as the PASS/FAIL ones: this repository ships
# no running services, so "no inventory declared" must yield exit 3, never a
# PASS. A gate that reports PASS on an empty tree is the exact absence-bluff the
# rule "never PASS on absence" forbids, and GM2/GM5 are the mutants that prove
# the SKIP is load-bearing rather than cosmetic.
#
# Cases:
#   G1 valid inventory, every hop carries the id        -> exit 0
#   G2 no inventory declared at all                     -> exit 3 (SKIP, not PASS)
#   G3 a hop declares survives=no                       -> exit 1
#   G4 a surface declares a BLANK correlation-id field  -> exit 1
#   G5 a malformed row (4 fields)                       -> exit 1
#   G6 inventory present, header only, zero data rows    -> exit 3 (SKIP)
#
# Paired mutations (one-place mutant COPIES; the real file is never edited):
#   GM0 identity control              — an unmodified copy passes every case
#   GM1 row-defect reporting off      — G3, G4 and G5 must be caught
#   GM2 absent-inventory SKIP -> PASS — G2 must be caught
#   GM3 survives=no rule removed      — G3 must be caught
#   GM4 blank-id rule removed         — G4 must be caught
#   GM5 zero-rows SKIP -> PASS        — G6 must be caught
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_correlation_id_threaded_across_boundaries_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_CORRID_GATE_UNDER_TEST  optional gate-path override (the harness sets it
#   for mutants; it never affects the real gate's verdict logic).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` with throwaway project roots (removed on exit).
#   Read-only w.r.t. the real repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.260(B)(2), §11.4.35, §11.4.3, §11.4.201(1)/(6)/(7)(b), §11.4.6,
#   §11.4.18 (guide:
#   docs/scripts/cm_correlation_id_threaded_across_boundaries.md),
#   OWED-GATE-066 (the deferral this closes).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or mutation failed
#   · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_CORRID_GATE_UNDER_TEST:-$HERE/cm_correlation_id_threaded_across_boundaries.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_corrid_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

fixture() { # fixture <dir> <mode>
    local d="$1" mode="$2" inv
    mkdir -p "$d/config"
    inv="$d/config/observability_signals.tsv"
    case "$mode" in
        valid)
            printf '# surface\tsignal\tcorrelation_id_field\thop\tsurvives\n' > "$inv"
            printf 'api-gateway\trequest-log\ttrace_id\tqueue\tyes\n' >> "$inv"
            printf 'api-gateway\trequest-log\ttrace_id\tworker\tyes\n' >> "$inv"
            printf 'api-gateway\trequest-log\ttrace_id\tscheduled-sweep\tyes\n' >> "$inv"
            printf 'batch-job\tjob-log\ttrace_id\tna\tna\n' >> "$inv"
            ;;
        absent) : ;;   # no inventory at all
        drops)
            printf 'api-gateway\trequest-log\ttrace_id\tqueue\tno\n' > "$inv"
            ;;
        blank-id)
            printf 'api-gateway\trequest-log\t\tqueue\tyes\n' > "$inv"
            ;;
        malformed)
            printf 'api-gateway\trequest-log\ttrace_id\tqueue\n' > "$inv"   # 4 fields, survives missing
            ;;
        zero-rows)
            printf '# surface\tsignal\tcorrelation_id_field\thop\tsurvives\n' > "$inv"
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

expect() { # expect <case-id> <wanted-exit> <mode> <gate>
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)_${mode}"
    fixture "$d" "$mode"
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") mode=${mode} -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") mode=${mode} -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)]"
    fi
}

run_cases() {
    local g="$1"
    expect G1 0 valid     "$g"
    expect G2 3 absent    "$g"
    expect G3 1 drops     "$g"
    expect G4 1 blank-id  "$g"
    expect G5 1 malformed "$g"
    expect G6 3 zero-rows "$g"
}

echo "== the real gate, judged on the CONDITION (a scratch project root) =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() {
    local name="$1" old="$2" new="$3" m
    m="$TMP/mut_${name}.sh"
    if ! python3 - "$GATE" "$m" "$old" "$new" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
n = t.count(old)
if n != 1:
    sys.stderr.write("target occurs %d times (need exactly 1)\n" % n)
    sys.exit(2)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    then
        bad "mutation ${name} could not be applied"; return
    fi
    chmod +x "$m"
    local p0=$PASS f0=$FAIL
    run_cases "$m" > "$TMP/mut_${name}.out" 2>&1
    PASS=$p0; FAIL=$f0
    local mf
    mf="$(grep -c '^FAIL' "$TMP/mut_${name}.out" || true)"
    if [ "$name" = GM0_identity ]; then
        if [ "${mf:-0}" -eq 0 ]; then
            ok "GM0 identity control: an unmodified copy passes every case"
        else
            bad "GM0 identity control: an unmodified copy failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140))"
        fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL on the mutant, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_row_defect_reporting_off 'if [ -z "$bad_rows" ]; then' 'if true; then'
mutate GM2_absent_inventory_pass_not_skip '    echo "⏭️  ${GATE}: SKIP — no declared signal inventory; the §11.4.260(B)(2) thread-through claim is UNCONFIRMED for this tree"
    exit 3' '    pass "C1 (mutant: an absent inventory is reported as PASS — a PASS on absence)"
    exit 0'
mutate GM3_survives_no_rule_removed '        if (surv == "no")   reason = reason (reason==""?"":", ") "hop declares survives=no (an id-dropping hop is the defect this anchor forbids)"' '        # mutation: the survives=no rule is disabled'
mutate GM4_blank_id_rule_removed '        if (cid == "")      reason = reason (reason==""?"":", ") "blank correlation-id field (no id emitted)"' '        # mutation: the blank-id rule is disabled'
mutate GM5_zero_rows_pass_not_skip '    echo "⏭️  ${GATE}: SKIP — inventory present with zero declared rows"
    exit 3' '    pass "C2 (mutant: zero declared rows reported as PASS — a PASS on absence)"
    exit 0'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
