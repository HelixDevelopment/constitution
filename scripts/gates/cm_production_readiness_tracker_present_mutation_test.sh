#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_production_readiness_tracker_present_mutation_test.sh — paired §1.1
# meta-test for cm_production_readiness_tracker_present.sh
# (CM-PRODUCTION-READINESS-TRACKER-PRESENT, §11.4.260).
#
# ── Purpose and mutation class ──────────────────────────────────────────────
# Proves the gate is REAL. The condition of §11.4.260 IS the tracker document —
# the anchor mandates a specific artefact (a per-component × invariant × evidence
# matrix over a CLOSED invariant set) and has no independent tree state to
# compare it against, so each case below builds a whole scratch PROJECT ROOT with
# its own `docs/PRODUCTION_READINESS.md` (and, where tracked-ness is under test,
# its own git index) and asks the gate to judge that root. This is the
# config-validity class the root-cause note allows explicitly
# (docs/research/root_cause_mistake_pattern.md §3.2): the document is not a
# PROXY record about some other state — it is the mandated subject itself.
#
# Cases:
#   G1 complete tracker, tracked in git                  -> exit 0
#   G2 tracker absent                                    -> exit 1
#   G3 tracker present but NOT in the git index          -> exit 1
#   G4 no §11.4.44 revision header                       -> exit 1
#   G5 one invariant token of the closed set removed     -> exit 1
#      ('**T**' — testability: an undeclared invariant is invisible)
#   G6 legend present but NO matrix data row             -> exit 1
#
# Paired mutations (one-place mutant COPIES of the gate; the real file is never
# edited). A surviving mutant means the check it disables was decorative:
#   GM0 identity control        — an unmodified copy passes every case
#   GM1 C4 token check disabled — G5 must be caught
#   GM2 C5 matrix check disabled— G6 must be caught
#   GM3 C1 absence returns 0    — G2 must be caught
#   GM4 C2 tracked-check bypassed — G3 must be caught
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_production_readiness_tracker_present_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_PRTRACKER_GATE_UNDER_TEST  optional override of the gate path (the harness
#   sets it for mutants; it never affects the real gate's verdict logic).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` with throwaway project roots + git repos (removed on
#   exit). Read-only w.r.t. the real repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.260, §11.4.259, §11.4.44, §11.4.215,
#   §11.4.201(1)/(6)/(7)(b), §11.4.6, §11.4.18 (guide:
#   docs/scripts/cm_production_readiness_tracker_present.md),
#   docs/research/root_cause_mistake_pattern.md §3.2 (mutation class).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or mutation failed
#   · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_PRTRACKER_GATE_UNDER_TEST:-$HERE/cm_production_readiness_tracker_present.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required" >&2; exit 2; }
command -v git >/dev/null 2>&1 || { echo "BLIND: git required" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_prtracker_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

tracker_body() { # tracker_body <omit-token|--> <with-matrix|no-matrix>
    local omit="$1" matrix="$2" invs=(F O R S P M D Doc T U) line="" tab
    for t in "${invs[@]}"; do
        [ "$t" = "$omit" ] && continue
        line="$line **$t** ·"
    done
    printf '# Production readiness — component × invariant × evidence source\n'
    printf '\n'
    printf '| Field | Value |\n'
    printf '|---|---|\n'
    printf '| Revision | 1 |\n'
    printf '| Last modified | 2026-01-01T00:00:00Z |\n'
    printf '\n'
    printf '## 1. The closed invariant set\n'
    printf '%s\n' "${line% ·}"
    printf '\n'
    printf '## 2. The matrix\n'
    if [ "$matrix" = with-matrix ]; then
        printf '| Component | F | O | R | S | P | M | D | Doc | T | U |\n'
        printf '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |\n'
        printf '| gate-engine | G | G | A | G | A | G | G | G | G | G |\n'
    fi
}

fixture() { # fixture <dir> <mode>
    local d="$1" mode="$2"
    mkdir -p "$d/docs"
    git -C "$d" init -q >/dev/null 2>&1 || { echo "BLIND: git init failed" >&2; exit 2; }
    case "$mode" in
        complete)
            tracker_body - with-matrix > "$d/docs/PRODUCTION_READINESS.md"
            git -C "$d" add docs/PRODUCTION_READINESS.md >/dev/null 2>&1
            ;;
        missing) : ;;
        untracked)
            tracker_body - with-matrix > "$d/docs/PRODUCTION_READINESS.md"
            ;;  # present on disk, deliberately NOT added to the index
        no-header)
            tracker_body - with-matrix | grep -v '^| Revision \|^| Last modified ' > "$d/docs/PRODUCTION_READINESS.md"
            git -C "$d" add docs/PRODUCTION_READINESS.md >/dev/null 2>&1
            ;;
        missing-invariant)
            tracker_body T with-matrix > "$d/docs/PRODUCTION_READINESS.md"
            git -C "$d" add docs/PRODUCTION_READINESS.md >/dev/null 2>&1
            ;;
        no-matrix)
            tracker_body - no-matrix > "$d/docs/PRODUCTION_READINESS.md"
            git -C "$d" add docs/PRODUCTION_READINESS.md >/dev/null 2>&1
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

expect() {
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode"
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)]"
    fi
}

run_cases() {
    local g="$1"
    expect G1 0 complete          "$g"
    expect G2 1 missing           "$g"
    expect G3 1 untracked         "$g"
    expect G4 1 no-header         "$g"
    expect G5 1 missing-invariant "$g"
    expect G6 1 no-matrix         "$g"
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
mutate GM1_C4_token_check_disabled \
    '    grep -qF -- "**${_inv}**" "$DOC" || missing="$missing ${_inv}"' \
    '    : "C4 check disabled by the mutation harness"'
mutate GM2_C5_matrix_check_disabled \
    'if awk "$MATRIX_AWK" "$DOC"; then' \
    'if true; then'
mutate GM3_C1_absence_returns_pass \
    '    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
pass "C1 tracker present at ${RELPATH}"' \
    '    echo "✅ ${GATE}: PASS -- (mutant: an absent tracker is reported as a pass)"
    exit 0
fi
pass "C1 tracker present at ${RELPATH}"'
mutate GM4_C2_tracked_check_bypassed \
    '    if git -c core.hooksPath=/dev/null -C "$ROOT" ls-files --error-unmatch -- "$RELPATH" >/dev/null 2>&1; then' \
    '    if true; then'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
