#!/usr/bin/env bash
# cm_unchecked_throwing_call_ratchet_mutation_test.sh — §1.1 paired mutation test
# for cm_unchecked_throwing_call_ratchet.sh (CM-UNCHECKED-THROWING-CALL-RATCHET).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the unchecked-throwing-call ratchet is genuinely LOAD-BEARING (§1.1) in
# BOTH directions, and that a census which cannot run is BLIND rather than clean
# (§11.4.201(6)):
#   * a NEW file carrying an UNGUARDED file/OS call raises the measured count
#     above the checked-in ceiling and MUST FAIL (the whole point of the ratchet);
#   * removing that file MUST PASS — a ratchet that cannot be satisfied punishes
#     exactly the behaviour it wants;
#   * a NEW CLEAN file MUST NOT fail (a §11.4.201(1) false-positive refusal would
#     make paying the debt unattractive);
#   * a call GUARDED by try/except MUST NOT count — the census must actually
#     detect the guard, not merely the call site;
#   * `str.replace()` MUST NOT count — this is the measured regression that
#     produced 341 phantom sites in the first census draft, where an
#     attribute-name match could not tell `str.replace` from `os.replace`
#     (§11.4.201(7)(a): a match on a CARRIER, not the thing);
#   * a census that cannot run — missing baseline, unparseable baseline, a
#     baseline whose dir: rows disagree with its TOTAL, an empty population —
#     MUST report FAIL or BLIND and never PASS;
#   * the L1 fence MUST exclude captured evidence (docs/qa).
#
# Every case runs in a disposable `mktemp -d` scratch project (§11.4.84); the
# real tree is never touched, and the gate is exercised through its real CLI
# against the real `python3` interpreter (no mocking, §11.4.289).
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_unchecked_throwing_call_ratchet_mutation_test.sh [--root <dir>]
#     --root <dir>  constitution checkout holding the gate (default: two levels
#                   above this script).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#  0 every mutation was caught, every control behaved as declared
#  1 at least one mutation survived (the gate is decoration) or a control misfired
#  2 the harness itself could not run (python3 missing, no gate to copy)
#
# ── Cross-references ────────────────────────────────────────────────────────
#  §1.1 (this pairing), §11.4.261 (the ratchet mandate), §11.4.201(1)/(6)/(7)(b),
#  §11.4.273 (control needles), §11.4.224(E) (the fence), the gate itself, and
#  `docs/scripts/cm_unchecked_throwing_call_ratchet.md`.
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

command -v python3 >/dev/null 2>&1 || { echo "MUTATION: cannot run — python3 not on PATH" >&2; exit 2; }
gate="${root}/scripts/gates/cm_unchecked_throwing_call_ratchet.sh"
[ -f "$gate" ] || { echo "MUTATION: cannot run — gate not found at ${gate}" >&2; exit 2; }

pass=0
fail=0
note() { printf '  %-9s %s\n' "$1" "$2"; }

clean_file() {  # a GUARDED and otherwise uninteresting module
    cat > "$1" <<'PY'
import os


def read_it(path):
    try:
        with open(path, "rb") as fh:
            return fh.read()
    except OSError:
        return None


def join(a, b):
    return os.path.join(a, b)
PY
}

unguarded_file() {  # one bare open() outside any try -> +1 unguarded call
    cat > "$1" <<'PY'
def read_it(path):
    with open(path, "rb") as fh:
        return fh.read()
PY
}

make_scratch() {
    local d
    d="$(mktemp -d "${TMPDIR:-/tmp}/uthrowratchet.XXXXXX")" || return 1
    mkdir -p "${d}/scripts/gates/lib" "${d}/docs/findings"
    cp "$gate" "${d}/scripts/gates/cm_unchecked_throwing_call_ratchet.sh"
    chmod +x "${d}/scripts/gates/cm_unchecked_throwing_call_ratchet.sh"
    # population must be non-empty, and the default control needle must exist
    clean_file "${d}/scripts/gates/lib/gate_env_census.py"
    printf '%s\n' "$d"
}

run_gate() {  # $1=scratch dir, rest=extra args ; echoes "rc::output"
    local d="$1"; shift
    local out rc
    out="$( bash "${d}/scripts/gates/cm_unchecked_throwing_call_ratchet.sh" --root "$d" "$@" 2>&1 )"
    rc=$?
    printf '%s::%s' "$rc" "$out"
}

seed_baseline() {
    bash "$1/scripts/gates/cm_unchecked_throwing_call_ratchet.sh" --root "$1" --print-baseline --quiet \
        > "$1/docs/findings/unchecked_throwing_call_ratchet.tsv" 2>/dev/null
}

d="$(make_scratch)" || { echo "MUTATION: cannot run — scratch failed" >&2; exit 2; }
trap 'rm -rf "$d"' EXIT

seed_baseline "$d" || { echo "MUTATION: cannot run — baseline seed failed" >&2; exit 2; }

# ── M1: GROWTH must FAIL (the mutation that proves the gate is not decoration)
unguarded_file "${d}/scripts/gates/dirty_new.py"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'RATCHET_EXCEEDED'; then
    pass=$((pass + 1)); note CAUGHT "M1 growth: planted unguarded open() raised the count -> FAIL (rc=1)"
else
    fail=$((fail + 1)); note SURVIVED "M1 growth: expected rc=1 + RATCHET_EXCEEDED, got rc=${rc}"
fi

# ── M1b golden-FALSE: paying the debt back MUST PASS
rm -f "${d}/scripts/gates/dirty_new.py"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q 'PASS'; then
    pass=$((pass + 1)); note OK "M1b golden-FALSE: debt removed -> PASS (rc=0)"
else
    fail=$((fail + 1)); note MISFIRED "M1b golden-FALSE: expected rc=0 PASS after removing the debt, got rc=${rc}"
fi

# ── M2: a NEW CLEAN file MUST NOT fail (false-positive refusal guard)
clean_file "${d}/scripts/gates/clean_new.py"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 0 ]; then
    pass=$((pass + 1)); note OK "M2 golden-FALSE: a new clean file did not trip the ratchet (rc=0)"
else
    fail=$((fail + 1)); note MISFIRED "M2 golden-FALSE: a new CLEAN file failed the gate (rc=${rc}) — false-positive refusal"
fi
rm -f "${d}/scripts/gates/clean_new.py"

# ── M3: a GUARDED call inside try/except MUST NOT count. This is the domain
#    half of the rule — if the census only counted call sites, `wrapped` would be
#    decoration and every already-correctly-handled site would read as debt.
cat > "${d}/scripts/gates/guarded_new.py" <<'PY'
import json


def load(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return None
PY
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 0 ]; then
    pass=$((pass + 1)); note OK "M3 try/except-guarded calls are not counted as debt (rc=0)"
else
    fail=$((fail + 1)); note MISFIRED "M3 a guarded open()/json.load() was counted as debt (rc=${rc}) — the guard detection is not working"
fi
rm -f "${d}/scripts/gates/guarded_new.py"

# ── M4: `str.replace()` MUST NOT count. Regression guard for the measured
#    341-phantom-site false match (§11.4.201(7)(a)).
{
    echo 'def norm(s):'
    i=0
    while [ "$i" -lt 60 ]; do
        echo "    s = s.replace('a$i', 'b$i')"
        i=$((i + 1))
    done
    echo '    return s'
} > "${d}/scripts/gates/string_replace.py"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 0 ]; then
    pass=$((pass + 1)); note OK "M4 60x str.replace() did not count (carrier != os.replace) (rc=0)"
else
    fail=$((fail + 1)); note MISFIRED "M4 str.replace() was counted as an OS call (rc=${rc}) — the carrier false match is back"
fi
rm -f "${d}/scripts/gates/string_replace.py"

# ── M5: a MISSING baseline MUST FAIL, never pass silently
mv "${d}/docs/findings/unchecked_throwing_call_ratchet.tsv" "${d}/docs/findings/moved.tsv"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'RATCHET_BASELINE_MISSING'; then
    pass=$((pass + 1)); note CAUGHT "M5 missing baseline -> FAIL (rc=1), not a silent pass"
else
    fail=$((fail + 1)); note SURVIVED "M5 missing baseline: expected rc=1 + RATCHET_BASELINE_MISSING, got rc=${rc}"
fi
mv "${d}/docs/findings/moved.tsv" "${d}/docs/findings/unchecked_throwing_call_ratchet.tsv"

# ── M6: an UNPARSEABLE baseline MUST be BLIND (exit 2), never PASS
cp "${d}/docs/findings/unchecked_throwing_call_ratchet.tsv" "${d}/docs/findings/good.tsv"
printf 'TOTAL\tnot-a-number\n' > "${d}/docs/findings/unchecked_throwing_call_ratchet.tsv"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 2 ]; then
    pass=$((pass + 1)); note CAUGHT "M6 malformed baseline value -> BLIND (rc=2)"
else
    fail=$((fail + 1)); note SURVIVED "M6 malformed baseline: expected rc=2 BLIND, got rc=${rc}"
fi

# ── M7: dir: rows that do not sum to TOTAL MUST FAIL (inconsistent ceilings
#    could otherwise hide debt behind a lenient per-directory row)
python3 - "${d}/docs/findings/good.tsv" "${d}/docs/findings/unchecked_throwing_call_ratchet.tsv" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
rows = open(src, encoding="utf-8").read().splitlines()
out, seen = [], False
for l in rows:
    if l.startswith("TOTAL\t") and not seen:
        seen = True
        out.append("TOTAL\t1")          # deliberately disagree with the dir: sum
    else:
        out.append(l)
open(dst, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'BASELINE_DIR_SUM_MISMATCH'; then
    pass=$((pass + 1)); note CAUGHT "M7 dir:/TOTAL ceiling disagreement -> FAIL (rc=1)"
else
    fail=$((fail + 1)); note SURVIVED "M7 dir sum mismatch: expected rc=1 + BASELINE_DIR_SUM_MISMATCH, got rc=${rc}"
fi
cp "${d}/docs/findings/good.tsv" "${d}/docs/findings/unchecked_throwing_call_ratchet.tsv"

# ── M8: an EMPTY population MUST be BLIND, not a serene zero
rm -f "${d}/scripts/gates/lib/gate_env_census.py"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 2 ] && printf '%s' "$out" | grep -q 'BLIND'; then
    pass=$((pass + 1)); note CAUGHT "M8 empty population -> BLIND (rc=2), not a clean zero"
else
    fail=$((fail + 1)); note SURVIVED "M8 empty population: expected rc=2 BLIND, got rc=${rc}"
fi

# ── M9: the L1 fence must actually exclude captured evidence
clean_file "${d}/scripts/gates/lib/gate_env_census.py"
seed_baseline "$d"
mkdir -p "${d}/docs/qa"
unguarded_file "${d}/docs/qa/dirty_evidence.py"
r="$(run_gate "$d")"; rc="${r%%::*}"; out="${r#*::}"
if [ "$rc" -eq 0 ]; then
    pass=$((pass + 1)); note OK "M9 fence: unguarded calls under docs/qa (captured evidence) are excluded (rc=0)"
else
    fail=$((fail + 1)); note MISFIRED "M9 fence: docs/qa debt was counted (rc=${rc}) — the L1 fence is not applied"
fi

# ── M10: the planted positive control must be able to go BLIND rather than
#     report a serene zero. A gate copy whose classifier was hollowed out must
#     BLIND, proving the control is load-bearing and not decoration.
sed 's/^THROWING_BARE = {"open"}$/THROWING_BARE = set()/' \
    "${d}/scripts/gates/cm_unchecked_throwing_call_ratchet.sh" > "${d}/hollowed.sh"
if cmp -s "${d}/hollowed.sh" "${d}/scripts/gates/cm_unchecked_throwing_call_ratchet.sh"; then
    fail=$((fail + 1)); note SURVIVED "M10 could not hollow the classifier (sed matched nothing) — mutation not applied"
else
    chmod +x "${d}/hollowed.sh"
    out="$( bash "${d}/hollowed.sh" --root "$d" --census-only 2>&1 )"; rc=$?
    if [ "$rc" -eq 2 ] && printf '%s' "$out" | grep -q 'planted control probe'; then
        pass=$((pass + 1)); note CAUGHT "M10 hollowed classifier -> BLIND (rc=2), never a serene zero"
    else
        fail=$((fail + 1)); note SURVIVED "M10 hollowed classifier: expected rc=2 BLIND, got rc=${rc}"
    fi
fi

echo
if [ "$fail" -eq 0 ]; then
    echo "MUTATION: PASS — ${pass} cases, 0 survived"
    exit 0
fi
echo "MUTATION: FAIL — ${pass} passed, ${fail} survived/misfired" >&2
exit 1
