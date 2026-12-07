#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_python_lint_ratchet_mutation_test.sh — §1.1 paired mutation test for
# cm_python_lint_ratchet.sh (CM-PYTHON-LINT-RATCHET, §11.4.261).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the Python-lint ratchet is genuinely LOAD-BEARING (§1.1) in BOTH
# directions, and that a census which cannot run is BLIND rather than clean
# (§11.4.201(6)):
#   * a NEW file carrying lint debt raises the measured count above the
#     checked-in ceiling and MUST FAIL the gate (the whole point of the ratchet);
#   * a NEW CLEAN file MUST NOT fail it — a ratchet that punishes a new, clean
#     file is a §11.4.201(1) false-positive refusal and would make paying the
#     debt unattractive;
#   * PAYING debt (removing findings) MUST PASS and report headroom, so the gain
#     can be locked in by lowering the ceiling;
#   * a census that cannot run — missing baseline, unparseable baseline, a
#     baseline whose dir: rows disagree with its TOTAL, an empty population —
#     MUST report FAIL or BLIND and never PASS;
#   * the linter's own exit status MUST NOT decide the verdict (a tree with
#     findings is data, not a gate failure, so the ratchet can express "no worse
#     than yesterday" rather than "zero, today").
#
# Every case runs in a disposable `mktemp -d` scratch project (§11.4.84); the
# real tree is never touched, and the gate is exercised through its real CLI
# against the real `ruff` binary (no mocking, §11.4.289).
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_python_lint_ratchet_mutation_test.sh [--root <dir>]
#     --root <dir>  constitution checkout holding the gate (default: two levels
#                   above this script).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#  0 every mutation was caught, every control behaved as declared
#  1 at least one mutation survived (the gate is decoration) or a control misfired
#  2 the harness itself could not run (ruff/python3 missing, no gate to copy)
#
# ── Cross-references ────────────────────────────────────────────────────────
#  §1.1 (this pairing), §11.4.261 (the mandate), §11.4.201(1)/(6)/(7)(b),
#  §11.4.224(E) (the fence), the gate itself, and
#  `docs/scripts/cm_python_lint_ratchet.md`.
#
# Classification: universal (§11.4.17) — the mechanism is project-agnostic; the
# population and the baseline are consumer data (§11.4.35).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root="$(cd "${here}/../.." && pwd)"

while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="${2:-}"; shift 2 || { echo "usage: --root needs a value" >&2; exit 2; } ;;
        -h|--help) sed -n '2,/^set -u$/p' "${BASH_SOURCE[0]:-$0}" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown arg '$1'" >&2; exit 2 ;;
    esac
done

command -v ruff    >/dev/null 2>&1 || { echo "MUTATION: cannot run — ruff not on PATH" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "MUTATION: cannot run — python3 not on PATH" >&2; exit 2; }
gate="${root}/scripts/gates/cm_python_lint_ratchet.sh"
[ -f "$gate" ] || { echo "MUTATION: cannot run — gate not found at ${gate}" >&2; exit 2; }

pass=0
fail=0
note() { printf '  %-8s %s\n' "$1" "$2"; }

# ── Build a disposable scratch project around a copy of the real gate ───────
# The gate resolves its root as "two levels above itself", so the copy must sit
# at <scratch>/scripts/gates/ for --root to be honoured the real way.
make_scratch() {
    local d
    d="$(mktemp -d "${TMPDIR:-/tmp}/lintratchet.XXXXXX")" || return 1
    mkdir -p "${d}/scripts/gates" "${d}/scripts/validation" "${d}/docs/findings"
    cp "$gate" "${d}/scripts/gates/cm_python_lint_ratchet.sh"
    chmod +x "${d}/scripts/gates/cm_python_lint_ratchet.sh"
    # the population needs at least one .py file, and the control needle must exist
    printf 'import os\n\n\ndef f() -> str:\n    return os.sep\n' > "${d}/scripts/validation/git_env_class_census.py"
    printf '%s\n' "$d"
}

# A file with KNOWN lint debt (UP031, SIM115, BLE001, PLW1510 => 4+ findings).
add_dirty_file() {
    cat > "$1/dirty_debt.py" <<'PY'
import subprocess


def probe(a):
    try:
        f = open("/tmp/x")
        f.read()
    except Exception:
        pass
    subprocess.run(["true"])
    return "%s" % (a,)
PY
}

case_begin=""
run_gate() {  # $1=scratch dir, rest=extra args ; echoes "rc::output"
    local d="$1"; shift
    local out rc
    out="$( bash "${d}/scripts/gates/cm_python_lint_ratchet.sh" --root "$d" "$@" 2>&1 )"
    rc=$?
    printf '%s::%s' "$rc" "$out"
}

# ── M1: GROWTH must FAIL (the mutation that proves the gate is not decoration)
d="$(make_scratch)" || { echo "MUTATION: cannot run — scratch failed" >&2; exit 2; }
trap 'rm -rf "$d"' EXIT

# seed the baseline from the CLEAN-ish scratch tree, then add debt and re-run.
bash "${d}/scripts/gates/cm_python_lint_ratchet.sh" --root "$d" --print-baseline --quiet > "${d}/docs/findings/python_lint_ratchet.tsv" 2>/dev/null
base_rc=$?
if [ "$base_rc" -ne 0 ]; then
    echo "MUTATION: cannot run — baseline seed failed (rc=${base_rc})" >&2
    exit 2
fi

add_dirty_file "$d"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'RATCHET_EXCEEDED'; then
    pass=$((pass + 1)); note CAUGHT "M1 growth: new lint debt raised the count above the ceiling -> FAIL (rc=1)"
else
    fail=$((fail + 1)); note SURVIVED "M1 growth: expected rc=1 + RATCHET_EXCEEDED, got rc=${rc}"
fi

# ── M1-golden-FALSE: paying the debt back MUST PASS (a ratchet that cannot be
#    satisfied punishes exactly the behaviour it wants)
rm -f "${d}/dirty_debt.py"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q 'PASS'; then
    pass=$((pass + 1)); note OK "M1b golden-FALSE: debt removed -> PASS (rc=0)"
else
    fail=$((fail + 1)); note MISFIRED "M1b golden-FALSE: expected rc=0 PASS after removing the debt, got rc=${rc}"
fi

# ── M2: a NEW CLEAN file MUST NOT fail (false-positive refusal guard)
printf 'import math\n\n\ndef area(r: float) -> float:\n    return math.pi * r * r\n' > "${d}/clean_new.py"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 0 ]; then
    pass=$((pass + 1)); note OK "M2 golden-FALSE: a new clean file did not trip the ratchet (rc=0)"
else
    fail=$((fail + 1)); note MISFIRED "M2 golden-FALSE: a new CLEAN file failed the gate (rc=${rc}) — false-positive refusal"
fi
rm -f "${d}/clean_new.py"

# ── M3: a MISSING baseline MUST FAIL, never pass silently
mv "${d}/docs/findings/python_lint_ratchet.tsv" "${d}/docs/findings/moved.tsv"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'RATCHET_BASELINE_MISSING'; then
    pass=$((pass + 1)); note CAUGHT "M3 missing baseline -> FAIL (rc=1), not a silent pass"
else
    fail=$((fail + 1)); note SURVIVED "M3 missing baseline: expected rc=1 + RATCHET_BASELINE_MISSING, got rc=${rc}"
fi
mv "${d}/docs/findings/moved.tsv" "${d}/docs/findings/python_lint_ratchet.tsv"

# ── M4: an UNPARSEABLE baseline MUST be BLIND (exit 2), never PASS
cp "${d}/docs/findings/python_lint_ratchet.tsv" "${d}/docs/findings/good.tsv"
printf 'TOTAL\tnot-a-number\n' > "${d}/docs/findings/python_lint_ratchet.tsv"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 2 ]; then
    pass=$((pass + 1)); note CAUGHT "M4 malformed baseline value -> BLIND (rc=2)"
else
    fail=$((fail + 1)); note SURVIVED "M4 malformed baseline: expected rc=2 BLIND, got rc=${rc}"
fi

# ── M5: dir: rows that do not sum to TOTAL MUST FAIL (inconsistent ceilings
#    could otherwise hide debt behind a lenient per-directory row)
python3 - "${d}/docs/findings/good.tsv" "${d}/docs/findings/python_lint_ratchet.tsv" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
rows = [l for l in open(src, encoding="utf-8").read().splitlines()]
out, seen_total = [], False
for l in rows:
    if l.startswith("TOTAL\t") and not seen_total:
        seen_total = True
        out.append("TOTAL\t1")          # deliberately disagree with the dir: sum
    else:
        out.append(l)
open(dst, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'BASELINE_DIR_SUM_MISMATCH'; then
    pass=$((pass + 1)); note CAUGHT "M5 dir:/TOTAL ceiling disagreement -> FAIL (rc=1)"
else
    fail=$((fail + 1)); note SURVIVED "M5 dir sum mismatch: expected rc=1 + BASELINE_DIR_SUM_MISMATCH, got rc=${rc}"
fi
cp "${d}/docs/findings/good.tsv" "${d}/docs/findings/python_lint_ratchet.tsv"

# ── M6: an EMPTY population MUST be BLIND, not a serene zero
rm -f "${d}/scripts/validation/git_env_class_census.py"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 2 ] && printf '%s' "$out" | grep -q 'BLIND'; then
    pass=$((pass + 1)); note CAUGHT "M6 empty population -> BLIND (rc=2), not a clean zero"
else
    fail=$((fail + 1)); note SURVIVED "M6 empty population: expected rc=2 BLIND, got rc=${rc}"
fi

# ── M7: the fence must actually exclude captured evidence (a dirty file under
#    docs/qa MUST NOT move the count — otherwise the 2,178 known findings there
#    would drown the signal the ratchet is supposed to carry)
printf 'import os\n\n\ndef f() -> str:\n    return os.sep\n' > "${d}/scripts/validation/git_env_class_census.py"
bash "${d}/scripts/gates/cm_python_lint_ratchet.sh" --root "$d" --print-baseline --quiet > "${d}/docs/findings/python_lint_ratchet.tsv" 2>/dev/null
mkdir -p "${d}/docs/qa"
add_dirty_file "${d}/docs/qa"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 0 ]; then
    pass=$((pass + 1)); note OK "M7 fence: debt under docs/qa (captured evidence) is excluded and did not trip the ratchet (rc=0)"
else
    fail=$((fail + 1)); note MISFIRED "M7 fence: docs/qa debt was counted (rc=${rc}) — the L1 fence is not applied"
fi

echo
if [ "$fail" -eq 0 ]; then
    echo "MUTATION: PASS — ${pass} cases, 0 survived"
    exit 0
fi
echo "MUTATION: FAIL — ${pass} passed, ${fail} survived/misfired" >&2
exit 1
