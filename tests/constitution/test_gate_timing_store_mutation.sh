#!/usr/bin/env bash
# tests/constitution/test_gate_timing_store_mutation.sh — PAIRED §1.1 mutation test of the
# timing store + hang-class guard (Roadmap-Item CON-PENDING-GATE-TIMING-STORE).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Replays every REPLAYABLE mutant patch in tests/constitution/mutants/gate_timing/*.patch
# (M1-M6 the author's, RM01-RM11 the round-1 reviewer's, RM12-RM17 for the input-class fixes, RM18-RM27 for the round-2 fixes: declared count, reap of the process group and its pgid guards, report verdict set, escape cap; RV1, RV3 and RM28-RM32 for round 3, RV8, RV9 and RM33-RM36 for round 4 (snapshot truncation, inherited LAST_PGID and LIST_ONLY): count and id-set comparison, empty runner, signal reset, signal handler, bad rows;
# timeout removed or kill-after dropped on either path, stdin not /dev/null, TIMEOUT counted as
# PASS, store failure swallowed or outranking FAIL, escaping/tier/validation removed, default store
# in the tree, the report accepting malformed input) onto a private copy of the sweep, the store
# library and the report scripts, runs tests/constitution/test_gate_timing_store.sh against the
# mutant through the real runner (SWEEP_UNDER_TEST), and requires it to FAIL. The unmutated
# copy must PASS first (baseline), so a red result is attributable to the mutant.
# Mutants are plain unified diffs: the same files replay in any later review round.
#
# ── Usage / Outputs / Exit codes ─────────────────────────────────────────────
#   bash tests/constitution/test_gate_timing_store_mutation.sh
#   GT_MUTANTS="RM01 M3" restricts the run to the named patches (baseline always runs).
#   `[ok]`/`[FAIL]` per mutant + `RESULT tests=N failures=N`. 0 all killed, 1 a mutant survived.
# ── Side-effects / Dependencies ──────────────────────────────────────────────
#   mktemp copy removed on exit (guarded); the suite runs from a scratch copy so a mutant's stray `.gate_timing/` (RM14) lands in scratch, never in the real checkout. bash, patch, coreutils. About 45 s per mutant
#   (the suite has hang cases), so the full list takes a quarter of an hour.
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.115(F), docs/scripts/gate_timing_store.md
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SUITE="$HERE/test_gate_timing_store.sh"
MUTANTS="$HERE/mutants/gate_timing"
pass=0; fail=0; total=0
ok()  { pass=$((pass + 1)); total=$((total + 1)); printf '[ok]   %s\n' "$1"; }
bad() { fail=$((fail + 1)); total=$((total + 1)); printf '[FAIL] %s\n' "$1"; }

tmpd="$(mktemp -d)" || { echo "[FAIL] mktemp"; exit 1; }
[ -n "$tmpd" ] && [ -d "$tmpd" ] || { echo "[FAIL] mktemp gave no dir"; exit 1; }
# the suite runs from a COPY under $tmpd/<name>/tests/constitution, so its ROOT is the scratch tree: a mutant
# that writes its store INTO the swept root (RM14) writes into scratch, never into the real checkout.
trap 'rm -rf -- "${tmpd:?}"' EXIT

fresh() { # <name> -> copy the files under test into $tmpd/<name>/scripts
    mkdir -p "$tmpd/$1/scripts/lib" "$tmpd/$1/scripts/gates"
    cp "$ROOT/scripts/verify-all-constitution-rules.sh" "$tmpd/$1/scripts/"
    cp "$ROOT/scripts/lib/gate_timing_store.sh" "$ROOT/scripts/lib/constitution_rule_audits.sh" "$tmpd/$1/scripts/lib/"
    cp "$ROOT/scripts/gates/gate_timing_report.sh" "$ROOT/scripts/gates/gate_timing_report.py" "$tmpd/$1/scripts/gates/"
    mkdir -p "$tmpd/$1/tests/constitution"
    cp "$SUITE" "$tmpd/$1/tests/constitution/"
}
run_suite() {
    SWEEP_UNDER_TEST="$tmpd/$1/scripts/verify-all-constitution-rules.sh" REPORT_UNDER_TEST="$tmpd/$1/scripts/gates/gate_timing_report.sh" \
        timeout 300 bash "$tmpd/$1/tests/constitution/test_gate_timing_store.sh" >"$tmpd/$1.out" 2>&1
}
same_as_baseline() { # <name>
    local f
    for f in verify-all-constitution-rules.sh lib/gate_timing_store.sh gates/gate_timing_report.py gates/gate_timing_report.sh; do
        cmp -s "$tmpd/$1/scripts/$f" "$tmpd/baseline/scripts/$f" || return 1
    done
    return 0
}

fresh baseline
if run_suite baseline; then ok "baseline: the unmutated copy passes the suite"; else bad "baseline: unmutated copy fails: $(grep '^\[FAIL\]' "$tmpd/baseline.out" | head -5 | cut -c1-200 | tr '\n' ' ')"; fi

n=0
for p in "$MUTANTS"/*.patch; do
    [ -f "$p" ] || continue
    name="$(basename "$p" .patch)"
    if [ -n "${GT_MUTANTS:-}" ]; then case " $GT_MUTANTS " in *" ${name%%_*} "*) ;; *) continue ;; esac; fi
    n=$((n + 1))
    fresh "$name"
    if ! ( cd "$tmpd/$name" && patch -p1 -s < "$p" >/dev/null 2>&1 ); then bad "$name: patch does not apply (stale mutant)"; continue; fi
    if same_as_baseline "$name"; then bad "$name: patch changed nothing"; continue; fi
    if run_suite "$name"; then bad "$name: SURVIVED (the suite still passes)"; else ok "$name: killed ($(grep -c '^\[FAIL\]' "$tmpd/$name.out") failing case(s))"; fi
done
if [ -z "${GT_MUTANTS:-}" ]; then [ "$n" -ge 45 ] || bad "fewer than 45 mutant patch files found ($n)"; fi

printf '\nRESULT tests=%d failures=%d\n' "$total" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
