#!/usr/bin/env bash
# cm_extracted_tool_documented_and_tested_mutation_test.sh — §1.1 paired mutation
# test for cm_extracted_tool_documented_and_tested.sh (§11.4.274).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Prove the gate is load-bearing (§1.1). The load-bearing mutations are the two
# halves of the rule: remove a tool's GUIDE and the count must rise; add a tool
# that no test names and the count must rise. D43: the mutations create/remove
# the real artefacts, never a comment describing them.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD: one tool, guide + test reference -> --strict PASS.
#   T2 mutate CONDITION: the guide is deleted -> --strict FAIL.
#   T3 restore the guide -> PASS.
#   T4 mutate CONDITION: the tool is renamed so no test names it -> FAIL.
#   T5 ratchet: debt above the baseline FAILs; at the baseline PASSes.
#   T6 --ratchet lowers the baseline when the debt shrinks.
#   T7 an ABSENT guide directory is maximum debt -> FAIL, never a clean tree.
#   T8 test globs matching nothing likewise only ADDS debt -> FAIL.
#   T9 SKIP: no tool root -> rc 3, never PASS.
#
# ── Usage / Side-effects / Dependencies ─────────────────────────────────────
#   bash cm_extracted_tool_documented_and_tested_mutation_test.sh
#   Creates and removes one mktemp -d sandbox; the real tree is never mutated.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.274, cm_extracted_tool_documented_and_tested.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case behaved as required. 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_extracted_tool_documented_and_tested.sh"
[ -x "$gate" ] || { echo "MUTATION-TEST: gate not executable: $gate" >&2; exit 1; }

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }
expect_rc() {
    want="$1"; label="$2"; shift 2
    timeout 120 bash "$gate" "$@" >"${scratch}/out" 2>&1
    got=$?
    if [ "$got" -eq "$want" ]; then
        check 0 "${label} (rc=${got})"
    else
        check 1 "${label} — expected rc=${want}, got rc=${got}: $(tr '\n' ' ' < "${scratch}/out" | cut -c1-260)"
    fi
}

GLOBS="tests/*.sh"
mk_fixture() { # $1 = good | untested
    rm -rf "${scratch}/proj"
    mkdir -p "${scratch}/proj/scripts" "${scratch}/proj/docs/scripts" "${scratch}/proj/tests"
    printf '#!/usr/bin/env bash\ntrue\n' > "${scratch}/proj/scripts/tool_a.sh"
    printf '# tool a guide\n' > "${scratch}/proj/docs/scripts/tool_a.md"
    printf '#!/usr/bin/env bash\nbash scripts/tool_a.sh\n' > "${scratch}/proj/tests/t.sh"
    if [ "$1" = "untested" ]; then
        printf '#!/usr/bin/env bash\ntrue\n' > "${scratch}/proj/scripts/tool_b.sh"
        printf '# tool b guide\n' > "${scratch}/proj/docs/scripts/tool_b.md"
    fi
}

# ---- T1 golden-GOOD
mk_fixture good
expect_rc 0 "T1 golden-GOOD: one tool, guided and test-referenced -> --strict PASS" --root "${scratch}/proj" --test-globs "$GLOBS" --strict

# ---- T2 delete the guide
mk_fixture good
rm -f "${scratch}/proj/docs/scripts/tool_a.md"
expect_rc 1 "T2 mutate CONDITION: the tool's guide is deleted -> --strict FAIL" --root "${scratch}/proj" --test-globs "$GLOBS" --strict

# ---- T3 restore
mk_fixture good
expect_rc 0 "T3 restore the guide -> PASS again" --root "${scratch}/proj" --test-globs "$GLOBS" --strict

# ---- T4 a tool no test names
mk_fixture untested
expect_rc 1 "T4 mutate CONDITION: a guided tool that no test references -> --strict FAIL" --root "${scratch}/proj" --test-globs "$GLOBS" --strict

# ---- T5 ratchet: 1 gap against baseline 0 FAILs, against baseline 1 PASSes
printf '0\n' > "${scratch}/base0.txt"
expect_rc 1 "T5a ratchet: 1 gap against baseline 0 -> FAIL" --root "${scratch}/proj" --test-globs "$GLOBS" --baseline "${scratch}/base0.txt"
printf '1\n' > "${scratch}/base1.txt"
expect_rc 0 "T5b ratchet: the same 1 gap against baseline 1 -> PASS" --root "${scratch}/proj" --test-globs "$GLOBS" --baseline "${scratch}/base1.txt"

# ---- T6 --ratchet lowers the baseline when the debt shrinks
printf '5\n' > "${scratch}/base5.txt"
expect_rc 0 "T6a --ratchet: 1 gap against baseline 5 -> PASS" --root "${scratch}/proj" --test-globs "$GLOBS" --baseline "${scratch}/base5.txt" --ratchet
newbase="$(awk '/^[ \t]*#/{next} /^[ \t]*$/{next} {print; exit}' "${scratch}/base5.txt")"
if [ "${newbase:-x}" = "1" ]; then
    check 0 "T6b --ratchet rewrote the baseline to the measured count (1)"
else
    check 1 "T6b --ratchet rewrote the baseline — got '${newbase:-<empty>}', expected '1'"
fi

# ---- T7 an EMPTY guide corpus is maximum debt, never a clean tree
# (§11.4.201(6) reserve: blindness is for a zero that would read as CLEAN; here a
# zero can only make the verdict worse, so it must FAIL against a zero baseline.)
mk_fixture good
rm -rf "${scratch}/proj/docs/scripts"
expect_rc 1 "T7 an absent guide directory -> the tool is undocumented -> FAIL against baseline 0" --root "${scratch}/proj" --test-globs "$GLOBS" --baseline "${scratch}/base0.txt"

# ---- T8 the test globs matching nothing likewise only adds debt
mk_fixture good
expect_rc 1 "T8 test globs match no file -> every tool untested -> FAIL against baseline 0" --root "${scratch}/proj" --test-globs 'no/such/*.sh' --baseline "${scratch}/base0.txt"

# ---- T9 SKIP: no tool root
rm -rf "${scratch}/empty"; mkdir -p "${scratch}/empty"
expect_rc 3 "T9 SKIP: no tool root -> rc 3, never PASS" --root "${scratch}/empty"

echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
[ "$fail_count" -eq 0 ] || exit 1
exit 0
