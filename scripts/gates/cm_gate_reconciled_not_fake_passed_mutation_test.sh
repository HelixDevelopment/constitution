#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_gate_reconciled_not_fake_passed_mutation_test.sh — §1.1 paired mutation test
# for CM-GATE-RECONCILED-NOT-FAKE-PASSED.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) by moving the CONDITION in a disposable
# scratch TREE (D43): the deferral ledger gains a row whose gate IS implemented
# (a stale deferral), a sweep row loses its runner, its runner loses the execute
# bit, its paired mutation test disappears, or a row stops parsing as seven TAB
# fields. This repository's own ledger and sweep are never rewritten to make a
# mutation "work" — every case is planted under $D and the real gate is run
# against it with --ledger / --sweep / --gates-dir.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_gate_reconciled_not_fake_passed_mutation_test.sh
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   Constitution.md §11.4.227(A) · §11.4.32 · §11.4.201 · §11.4.273 · §1.1
#   Gate: cm_gate_reconciled_not_fake_passed.sh
#   Guide: docs/scripts/cm_gate_reconciled_not_fake_passed.md
#
# Classification: universal (§11.4.17).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_gate_reconciled_not_fake_passed.sh"
D="$(mktemp -d)"
trap 'rm -rf "$D"' EXIT
OUT="$D/out.txt"
fail_count=0
note() { echo "MUTATION-TEST: $*"; }

GATES="$D/tree/scripts/gates"
mkdir -p "$GATES"
printf 'echo runner\n' > "$D/tree/scripts/gates/cm_runner.sh"
printf 'echo paired\n' > "$D/tree/scripts/gates/cm_runner_mutation_test.sh"

write_baseline() {  # <names...>
    { printf '# baseline fixture\n'; for n in "$@"; do printf '%s\tscripts/gates/x.sh\t2026-12-08\tfixture\n' "$n"; done; } > "$D/tree/baseline.tsv"
}

write_ledger() {   # <extra-row: none|stale|stale-with-script>
    {
        printf '# ledger fixture\n'
        printf 'CM-REALLY-DEFERRED\tOWED-GATE-900\tno executable seam yet; registered for the fixture\n'
        case "$1" in stale|stale-with-script) printf 'CM-STALE-DEFERRAL\tOWED-GATE-901\tclaims no seam exists\n' ;; esac
    } > "$D/tree/ledger.tsv"
    case "$1" in
        stale|stale-with-script)
            printf '#!/usr/bin/env bash\n# cm_stale_deferral.sh — CM-STALE-DEFERRAL gate (fixture).\n' > "$GATES/cm_stale_deferral.sh"
            printf '#!/usr/bin/env bash\n# paired fixture\n' > "$GATES/cm_stale_deferral_mutation_test.sh" ;;
    esac
    return 0
}

write_sweep() {    # <shape: good|no-runner|broken-runner|no-paired|six-fields|builtin-only|empty>
    local f="$D/tree/sweep.tsv"
    {
        printf '# sweep fixture\n'
        case "$1" in
            good)
                printf 'CHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_runner_mutation_test.sh\tfixture runner\t-\n' ;;
            no-runner)
                printf 'CHK-1\t§1.1\tgate\tscripts/gates/cm_missing_runner.sh\tscripts/gates/cm_runner_mutation_test.sh\tfixture runner\t-\n' ;;
            broken-runner)
                printf 'if then fi done\n' > "$D/tree/scripts/gates/cm_broken_runner.sh"
                printf 'CHK-1\t§1.1\tgate\tscripts/gates/cm_broken_runner.sh\tscripts/gates/cm_runner_mutation_test.sh\tfixture runner\t-\n' ;;
            no-paired)
                printf 'CHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_missing_test.sh\tfixture runner\t-\n' ;;
            six-fields)
                printf 'CHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_runner_mutation_test.sh\tfixture runner but only six fields\n' ;;
            builtin-only)
                printf 'CHK-2\t§11.4.32(2)\tbuiltin\tconst053_gitignore\t-\tbuilt-in audit, no runner script\t-\n' ;;
            empty) : ;;
        esac
    } > "$f"
}

EXTRA=()   # extra gate arguments for the case under test (e.g. --ondemand FILE)
run_gate() {
    bash "$gate" --root "$D/tree" --gates-dir "$GATES" \
        --ledger "$D/tree/ledger.tsv" --sweep "$D/tree/sweep.tsv" \
        --baseline "$D/tree/baseline.tsv" ${EXTRA[@]+"${EXTRA[@]}"} >"$OUT" 2>&1
}
SW="$D/tree/sweep.tsv"; OD="$D/tree/ondemand.tsv"
GOODROW=$'CHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_runner_mutation_test.sh\tfixture runner\t-'
printf '#!/usr/bin/env bash\necho other\n' > "$GATES/cm_other.sh"; printf '#!/usr/bin/env bash\necho p\n' > "$GATES/cm_other_mutation_test.sh"

expect_rc() {                       # <label> <expected-rc> [<cite>]
    local label="$1" want="$2" cite="${3:-}" rc
    run_gate
    rc=$?
    if [ "$rc" -ne "$want" ]; then
        note "$label INCORRECT rc=${rc} (expected ${want}) — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    if [ -n "$cite" ] && ! grep -qF -- "$cite" "$OUT"; then
        note "$label rc correct but did NOT cite '$cite' — output:"; sed 's/^/    /' "$OUT"
        fail_count=$((fail_count + 1)); return
    fi
    note "$label behaved as required (rc=${rc}${cite:+, cited '$cite'})"
}

# T1 — golden-GOOD: one genuinely deferred gate + one runnable sweep row
write_baseline; write_baseline; write_ledger none; write_sweep good
expect_rc "T1 golden-GOOD (unimplemented deferral, runnable sweep row)" 0 "VERDICT: PASS"

# T2 — CONDITION: a NEW stale deferral that the baseline does not cover
write_baseline
write_ledger stale-with-script; write_sweep good
expect_rc "T2 mutation (NEW stale deferral: ledger says 'no seam' while the script exists and the baseline does not cover it)" 1 "reason=NEW_STALE_DEFERRAL"

# T2a — golden-FALSE: the SAME stale row, now carried by the baseline → PASSes
write_baseline CM-STALE-DEFERRAL
expect_rc "T2a golden-FALSE (stale row carried by the checked-in baseline)" 0 "VERDICT: PASS"

# T2c — CONDITION: a baseline row that is no longer stale (debt paid, baseline not pruned)
write_baseline CM-GONE-DEBT
write_ledger none; write_sweep good
expect_rc "T2c mutation (baseline row no longer stale: must be pruned so the baseline can only shrink)" 1 "reason=BASELINE_ROW_NOT_STALE"

# T2b — same condition planted by adding the script AFTER the ledger row exists
rm -f "$GATES/cm_stale_deferral.sh" "$GATES/cm_stale_deferral_mutation_test.sh"
write_baseline
write_ledger stale; write_sweep good
printf '#!/usr/bin/env bash\n# cm_stale_deferral.sh — CM-STALE-DEFERRAL gate (fixture).\n' > "$GATES/cm_stale_deferral.sh"
printf '#!/usr/bin/env bash\n# paired fixture\n' > "$GATES/cm_stale_deferral_mutation_test.sh"
expect_rc "T2b mutation (script lands while the deferral row survives)" 1 "gate=CM-STALE-DEFERRAL"
rm -f "$GATES/cm_stale_deferral.sh" "$GATES/cm_stale_deferral_mutation_test.sh"

# T3 — CONDITION: the sweep's runner does not exist
write_baseline; write_ledger none; write_sweep no-runner
expect_rc "T3 mutation (sweep names a runner that is not there)" 1 "reason=RUNNER_ABSENT_OR_UNPARSEABLE"

# T4 — CONDITION: the runner exists but is not executable
write_baseline; write_ledger none; write_sweep broken-runner
expect_rc "T4 mutation (runner present but no longer parses)" 1 "reason=RUNNER_ABSENT_OR_UNPARSEABLE"

# T5 — CONDITION: the paired §1.1 mutation test is absent
write_baseline; write_ledger none; write_sweep no-paired
expect_rc "T5 mutation (unpaired gate: its §1.1 mutation test is missing)" 1 "reason=PAIRED_TEST_ABSENT_OR_UNPARSEABLE"

# T6 — CONDITION: a sweep row stops parsing as the declared seven fields
write_baseline; write_ledger none; write_sweep six-fields
expect_rc "T6 mutation (row truncated to six fields)" 1 "reason=ROW_MALFORMED"

# T7 — negative control: a builtin audit needs no runner and must NOT fire
write_baseline; write_ledger none; write_sweep builtin-only
expect_rc "T7 golden-FALSE (builtin audit row: no runner required)" 0 "VERDICT: PASS"

# T8 — SKIP when nothing is declared (never a vacuous PASS)
write_baseline; write_ledger none; write_sweep empty
: > "$D/tree/ledger.tsv"
expect_rc "T8 nothing declared SKIPs (never a PASS)" 3 "VERDICT: SKIP"

# T9 — BLIND when a declared input cannot be read
write_baseline; write_ledger none; write_sweep good
bash "$gate" --root "$D/tree" --gates-dir "$GATES" \
    --ledger "$D/tree/no-such-ledger.tsv" --sweep "$D/tree/sweep.tsv" >"$OUT" 2>&1
rc=$?
if [ "$rc" -ne 2 ]; then
    note "T9 unreadable ledger INCORRECT rc=${rc} (expected 2) — output:"; sed 's/^/    /' "$OUT"
    fail_count=$((fail_count + 1))
else
    note "T9 unreadable ledger is BLIND (rc=2), never a PASS"
fi

# T10 — restore → PASS again
write_baseline; write_ledger none; write_sweep good
expect_rc "T10 restore after mutations" 0 "VERDICT: PASS"

# ── round-4 cases (G6-R3-6 sweep-row pins, and the on-demand registry) ─────────────────
# T11 — CONDITION: the same check id declared twice (RS3)
write_baseline; write_ledger none; { printf '# f\n%s\n%s\n' "$GOODROW" "$GOODROW"; } > "$SW"
expect_rc "T11 mutation (duplicate check id in the sweep)" 1 "reason=DUPLICATE_CHECK_ID"
# T12 — CONDITION: the paired test belongs to a different gate (RS2)
write_baseline; write_ledger none
printf '# f\nCHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_other_mutation_test.sh\tfixture\t-\n' > "$SW"
expect_rc "T12 mutation (paired test of a DIFFERENT gate)" 1 "reason=PAIRED_TEST_STEM_MISMATCH"
# T12a — golden-FALSE: paired stem contains / is contained by the runner stem (the two real exceptions)
printf '#!/usr/bin/env bash\necho x\n' > "$GATES/cm_runner_accounting_mutation_test.sh"
printf '# f\nCHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_runner_accounting_mutation_test.sh\tfixture\t-\n' > "$SW"
expect_rc "T12a golden-FALSE (paired stem extends the runner stem)" 0 "VERDICT: PASS"
# T13 — CONDITION: a scope-narrowing arg with no declared reason (RS1)
write_baseline; write_ledger none
printf '# f\nCHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_runner_mutation_test.sh\tfixture runner\t--no-pdf\n' > "$SW"
expect_rc "T13 mutation (--no-pdf narrows the gate with no ARGS-SCOPE-REASON)" 1 "reason=ARGS_NARROW_SCOPE_UNDECLARED"
# T13a — golden-FALSE: the same arg WITH a declared reason, and a neutral arg
printf '# f\nCHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_runner_mutation_test.sh\tfixture runner. ARGS-SCOPE-REASON: HTML only by design\t--no-pdf\n' > "$SW"
expect_rc "T13a golden-FALSE (narrowing arg with a declared reason)" 0 "VERDICT: PASS"
printf '# f\nCHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_runner_mutation_test.sh\tfixture runner\tgates\n' > "$SW"
expect_rc "T13b golden-FALSE (neutral arg)" 0 "VERDICT: PASS"
# T13c — an EMPTY reason after the key is not a reason (G6-R4-2 / R1e)
printf '# f\nCHK-1\t§1.1\tgate\tscripts/gates/cm_runner.sh\tscripts/gates/cm_runner_mutation_test.sh\tfixture runner. ARGS-SCOPE-REASON:\t--no-pdf\n' > "$SW"
expect_rc "T13c mutation (ARGS-SCOPE-REASON: with nothing after it)" 1 "reason=ARGS_NARROW_SCOPE_UNDECLARED"
# T14 — on-demand registry: a good row is counted and PASSes
write_baseline; write_ledger none; write_sweep good
{ printf '# od\n'; printf 'OD-1\t§1.1\tgate\tscripts/gates/cm_other.sh\tscripts/gates/cm_other_mutation_test.sh\ton demand\t-\n'; } > "$OD"
EXTRA=(--ondemand "$OD")
expect_rc "T14 golden-GOOD (on-demand registry with a runnable row)" 0 "sweep_gate_rows=2"
# T15 — CONDITION: the on-demand row loses its runner
{ printf '# od\n'; printf 'OD-1\t§1.1\tgate\tscripts/gates/cm_nope.sh\tscripts/gates/cm_other_mutation_test.sh\ton demand\t-\n'; } > "$OD"
expect_rc "T15 mutation (on-demand row names a runner that is not there)" 1 "reason=RUNNER_ABSENT_OR_UNPARSEABLE"
# T16 — CONDITION: an id duplicated ACROSS the default and the on-demand registry
{ printf '# od\n%s\n' "$GOODROW"; } > "$OD"
expect_rc "T16 mutation (same check id in the default and the on-demand registry)" 1 "reason=DUPLICATE_CHECK_ID"
# T17 — BLIND when an explicitly named on-demand registry is unreadable
EXTRA=(--ondemand "$D/tree/no-such-ondemand.tsv")
expect_rc "T17 explicit unreadable on-demand registry is BLIND" 2 "BLIND"
EXTRA=()
write_baseline; write_ledger none; write_sweep good
expect_rc "T18 restore after the round-4 mutations" 0 "VERDICT: PASS"

echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fail_count} sub-case(s) did not behave as required; CM-GATE-RECONCILED-NOT-FAKE-PASSED is not proven load-bearing"
    exit 1
fi
echo "MUTATION-TEST: PASS — golden-good PASSes; a NEW stale deferral, a baseline row that is no longer stale, a missing runner, an unparseable runner, a missing paired test and a six-field row each FAIL citing their own reason; a stale row carried by the baseline is golden-FALSE and does not fire; a builtin audit row does not fire; nothing-declared SKIPs; an unreadable ledger is BLIND; restore PASSes"
exit 0
