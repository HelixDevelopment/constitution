#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_zero_findings_sweep_selftest_mutation_test.sh — §1.1 paired mutation test for
# cm_zero_findings_sweep_selftest.sh (CONST-035 / §11.4.115(F) pairing).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The gate runs the findings sweep's own --selftest and must FAIL when the sweep
# cannot tell clean from dirty, be BLIND when it cannot decide, and PASS only on
# a sweep whose selftest really passed. Until this file existed the sweep row had
# no paired test (triage 2026-12-17, CONST-035), so nothing showed the gate could
# fail. Each case drives the REAL gate with a stand-in SWEEP whose --selftest
# result is the independent variable (gate logic under test, §11.4.289(C)(2)); the
# real sweep's own selftest is exercised by the gate itself on the live tree.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 sweep selftest exits 0 with a verdict word          -> rc 0 (golden-good)
#   T2 sweep selftest exits 1                              -> rc 1 (golden-bad)
#   T3 sweep file absent                                   -> rc 2 BLIND
#   T4 sweep not syntactically valid                       -> rc 1
#   T5 selftest exits 0 and prints nothing                 -> rc 2 BLIND (silence)
#   T6 unknown argument                                    -> rc 2
#   T7 the REAL sweep on this tree                         -> rc 0
#   M1..M4 gate mutants (selftest rc check dropped, silence check dropped,
#      absent-sweep check dropped, syntax check dropped): every mutant must be
#      detected, i.e. at least one of T1..T6 must change its result on it.
#
# ── Usage / Side-effects / Dependencies ─────────────────────────────────────
#   bash scripts/gates/cm_zero_findings_sweep_selftest_mutation_test.sh
#   One mktemp -d sandbox, removed on exit; the real tree is never written.
#   bash, sed, cmp, mktemp, timeout.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case behaved as required and every mutant was killed; 1 otherwise.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.115(F), §11.4.201(1)(6), §11.4.289, cm_zero_findings_sweep_selftest.sh
#
# Classification: universal (§11.4.17).
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="$here/cm_zero_findings_sweep_selftest.sh"
[ -f "$gate" ] || { echo "MUTATION-TEST: gate missing: $gate" >&2; exit 1; }

scratch="$(mktemp -d)" || exit 1
trap 'rm -rf "${scratch:?}"' EXIT

pass=0; failn=0
note() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else failn=$((failn + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }

mk_sweep() { # <path> <selftest-exit> <printed-text>
    printf '#!/usr/bin/env bash\n[ "${1:-}" = "--selftest" ] || exit 9\n[ -z "%s" ] || printf "%%s\\n" "%s"\nexit %s\n' "$3" "$3" "$2" > "$1"
}
mk_sweep "$scratch/good.sh" 0 "selftest OK: golden-good, golden-bad, negative control"
mk_sweep "$scratch/bad.sh" 1 "selftest FAIL: negative_control expected 0 findings, got 9"
mk_sweep "$scratch/silent.sh" 0 ""
printf '#!/usr/bin/env bash\nif then fi (\n' > "$scratch/broken.sh"

# run_cases <gate-file> -> prints the observed exit codes, space separated
run_cases() {
    local g="$1" r=""
    timeout 120 bash "$g" --sweep "$scratch/good.sh"   >/dev/null 2>&1; r="$r $?"
    timeout 120 bash "$g" --sweep "$scratch/bad.sh"    >/dev/null 2>&1; r="$r $?"
    timeout 120 bash "$g" --sweep "$scratch/absent.sh" >/dev/null 2>&1; r="$r $?"
    timeout 120 bash "$g" --sweep "$scratch/broken.sh" >"$scratch/broken.out" 2>&1; r="$r $?"
    # the syntax refusal is a separate, diagnosable reason (rc alone cannot tell it from a failed selftest)
    if grep -q 'not even syntactically valid' "$scratch/broken.out"; then r="$r syn"; else r="$r nosyn"; fi
    timeout 120 bash "$g" --sweep "$scratch/silent.sh" >/dev/null 2>&1; r="$r $?"
    timeout 120 bash "$g" --no-such-arg                >/dev/null 2>&1; r="$r $?"
    echo "${r# }"
}
want="0 1 2 1 syn 2 2"
got="$(run_cases "$gate")"
if [ "$got" = "$want" ]; then note 0 "T1-T6 golden cases behave (rc: $got)"; else note 1 "T1-T6 expected [$want], got [$got]"; fi

timeout 300 bash "$gate" >"$scratch/real.out" 2>&1; rc=$?
if [ "$rc" -eq 0 ] && grep -q '^VERDICT: PASS' "$scratch/real.out"; then note 0 "T7 the real sweep passes its own selftest through the gate"; else note 1 "T7 real tree rc=$rc: $(tail -3 "$scratch/real.out" | tr '\n' ' ')"; fi

# mutants: delete the load-bearing line(s) from a copy and demand a changed result
mutant() { # <label> <sed-expr>
    local m="$scratch/mut.sh"
    sed -e "$2" "$gate" > "$m"
    if cmp -s "$gate" "$m"; then note 1 "$1 mutation did not apply (stale anchor)"; return; fi
    local mg; mg="$(run_cases "$m")"
    if [ "$mg" != "$want" ]; then note 0 "$1 killed (rc: $mg)"; else note 1 "$1 SURVIVED — no case noticed"; fi
}
mutant "M1 selftest-rc check dropped" 's/if \[ "\$rc" -ne 0 \]; then/if false; then/'
mutant "M2 silence check dropped" "s/if ! printf '%s' \"\$out\" | grep -qiE 'selftest|golden|OK|PASS'; then/if false; then/"
mutant "M3 absent-sweep check dropped" 's/if \[ ! -f "\$SWEEP" \]; then/if false; then/'
mutant "M4 syntax check dropped" 's/if ! bash -n "\$SWEEP" 2>\/dev\/null; then/if false; then/'

printf '\nRESULT tests=%d failures=%d\n' "$((pass + failn))" "$failn"
[ "$failn" -eq 0 ]
