#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_cutting_edge_posture_always_on_mutation_test.sh — paired §1.1 meta-test for
# cm_cutting_edge_posture_always_on.sh (CM-CUTTING-EDGE-POSTURE-ALWAYS-ON, §11.4.260).
#
# ── Purpose and mutation class ──────────────────────────────────────────────
# Proves the gate is REAL. The condition of §11.4.260 IS the readiness tracker
# document — the anchor mandates a per-component × invariant matrix over a
# CLOSED invariant set and has no independent tree state to compare it against,
# so each case below builds a whole scratch PROJECT ROOT with its own
# `docs/PRODUCTION_READINESS.md` and asks the gate to judge that root. This is
# the config-validity class (docs/research/root_cause_mistake_pattern.md §3.2):
# the document is not a PROXY record about some other state — it is the mandated
# subject itself.
#
# Cases (BOTH polarities — a gate that cannot FAIL is as much a bluff as one
# that cannot PASS):
#   G1 full matrix, every invariant evaluated       -> exit 0
#   G2 tracker absent                               -> exit 1
#   G3 header missing one invariant column ('U')    -> exit 1
#   G4 an invariant cell outside the closed symbols -> exit 1
#   G5 an invariant cell left BLANK (unexamined)    -> exit 1
#   G6 tracker with zero component rows             -> exit 3 (SKIP, never PASS:
#      "no PASS on absence")
#
# Paired mutations (one-place mutant COPIES of the gate; the real file is never
# edited). A surviving mutant means the check it disables was decorative:
#   GM0 identity control          — an unmodified copy passes every case
#   GM1 C4 legal-symbol check off — G4 and G5 must be caught
#   GM2 C2 header check off       — G3 must be caught
#   GM3 C1 absence check off       — EQUIVALENT MUTANT: measured as redundancy,
#                                    asserted as such (exit unchanged, C1 line gone)
#   GM4 zero-rows SKIP -> PASS    — G6 must be caught (the anti-absence mutant)
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_cutting_edge_posture_always_on_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_CEPOSTURE_GATE_UNDER_TEST  optional override of the gate path (set by the
#   harness for mutants; it never affects the real gate's verdict logic).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` with throwaway project roots (removed on exit).
#   Read-only w.r.t. the real repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp. No git needed (this gate does not read the index).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.260, §11.4.259, §11.4.35, §11.4.201(1)/(6)/(7)(b),
#   §11.4.6, §11.4.18 (guide: docs/scripts/cm_cutting_edge_posture_always_on.md),
#   OWED-GATE-016 (the deferral this closes).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or mutation failed
#   · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_CEPOSTURE_GATE_UNDER_TEST:-$HERE/cm_cutting_edge_posture_always_on.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_ceposture_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

HDR='| Component | F | O | R | S | P | M | D | Doc | T | U |'
SEP='|---|---|---|---|---|---|---|---|---|---|---|'

matrix_body() { # matrix_body <mode>
    local mode="$1"
    printf '# Production readiness — component × invariant × evidence source\n\n'
    printf '| Field | Value |\n|---|---|\n| Revision | 1 |\n| Last modified | 2026-01-01T00:00:00Z |\n\n'
    case "$mode" in
        full)
            printf '%s\n%s\n' "$HDR" "$SEP"
            printf '| gate-engine | G | N/A | A | G | A | G | G | G | A | G |\n'
            printf '| docs-engine | A | N/A | A | G | UNK | G | G | G | A | G |\n'
            ;;
        no-u-column)
            # the closed set is CLOSED: a matrix without the 'U' column makes the
            # operational-runbook invariant invisible for every component
            printf '| Component | F | O | R | S | P | M | D | Doc | T |\n'
            printf '|---|---|---|---|---|---|---|---|---|---|\n'
            printf '| gate-engine | G | N/A | A | G | A | G | G | G | A |\n'
            ;;
        bad-symbol)
            printf '%s\n%s\n' "$HDR" "$SEP"
            printf '| gate-engine | YELLOW | N/A | A | G | A | G | G | G | A | G |\n'
            ;;
        blank-cell)
            printf '%s\n%s\n' "$HDR" "$SEP"
            printf '| gate-engine | G | N/A |  | G | A | G | G | G | A | G |\n'
            ;;
        zero-rows)
            # the header declares the whole closed set, but no component is listed
            printf '%s\n%s\n' "$HDR" "$SEP"
            ;;
        *) echo "BLIND: unknown fixture mode $1" >&2; exit 2 ;;
    esac
}

fixture() { # fixture <dir> <mode>
    local d="$1" mode="$2"
    mkdir -p "$d/docs"
    case "$mode" in
        absent) : ;;
        *) matrix_body "$mode" > "$d/docs/PRODUCTION_READINESS.md" ;;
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
    expect G1 0 full        "$g"
    expect G2 1 absent      "$g"
    expect G3 1 no-u-column "$g"
    expect G4 1 bad-symbol  "$g"
    expect G5 1 blank-cell  "$g"
    expect G6 3 zero-rows   "$g"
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
mutate GM1_C4_symbol_check_disabled '    if [ -z "$bad_rows" ]; then' '    if true; then'
mutate GM2_C2_header_check_disabled 'if [ -z "$declared_cols" ]; then' 'if false; then'
# GM3 is an EQUIVALENT MUTANT, decided by measurement rather than asserted.
# Two attempts to kill it failed, and each failure is itself the finding:
#   (a) mutating C1's `fail` line changed nothing, because that branch ends in an
#       explicit `exit 1` — the `fail` call there is diagnostic, not decisive;
#   (b) disabling the C1 absence TEST still exits 1, because C2 independently
#       rejects a document with no declaring header.
# So C1 is REDUNDANCY plus diagnosis: real, but not the sole detector. The check
# below asserts exactly that measured shape (exit unchanged AND the C1 line gone),
# so the record is evidence, never a claim of a kill.
eq_c1_absence() {
    local m="$TMP/eq_GM3_C1_off.sh" d out rc
    if ! python3 - "$GATE" "$m" 'if [ ! -f "$DOC" ]; then' 'if false; then' <<'PYPATCH'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
if t.count(old) != 1:
    sys.exit(2)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PYPATCH
    then
        bad "equivalence GM3 could not be constructed"; return
    fi
    chmod +x "$m"
    d="$TMP/eq_absent"; fixture "$d" absent
    out="$(bash "$m" --root "$d" 2>&1)"; rc=$?
    if [ "$rc" -eq 1 ] && ! printf '%s' "$out" | grep -q 'C1  no'; then
        ok "EQUIVALENT MUTANT GM3 (C1 absence check disabled): exit still 1 because C2 independently rejects a missing tracker, and the C1 diagnostic line is gone — C1 is redundancy+diagnosis, NOT the sole detector (measured, not asserted)"
    else
        bad "equivalence GM3: expected exit 1 without a C1 diagnostic line, got rc=$rc out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-140)]"
    fi
}
eq_c1_absence
mutate GM4_zero_rows_pass_not_skip '        echo "⏭️  ${GATE}: SKIP — tracker present with zero declared components; no posture claim to verify"
        exit 3' '        pass "C4 (mutant: zero declared components reported as PASS — a PASS on absence)"
        exit 0'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
