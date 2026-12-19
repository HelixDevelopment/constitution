#!/usr/bin/env bash
# tests/constitution/test_gate_timing_store_mutation.sh — PAIRED §1.1 mutation test of the
# timing store + hang-class guard (Roadmap-Item CON-PENDING-GATE-TIMING-STORE).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Replays every REPLAYABLE mutant patch in tests/constitution/mutants/gate_timing/*.patch
# (timeout removed, TIMEOUT counted as PASS, store write failure swallowed, gate capture
# through a pipe, store probe disabled, hard-killed gate not TIMEOUT) onto a private copy of
# the sweep + store library, runs tests/constitution/test_gate_timing_store.sh against the
# mutant through the real runner (SWEEP_UNDER_TEST), and requires it to FAIL. The unmutated
# copy must PASS first (baseline), so a red result is attributable to the mutant.
# Mutants are plain unified diffs: the same files replay in any later review round.
#
# ── Usage / Outputs / Exit codes ─────────────────────────────────────────────
#   bash tests/constitution/test_gate_timing_store_mutation.sh
#   `[ok]`/`[FAIL]` per mutant + `RESULT tests=N failures=N`. 0 all killed, 1 a mutant survived.
# ── Side-effects / Dependencies ──────────────────────────────────────────────
#   mktemp copy removed on exit (guarded). bash, patch, coreutils. ~1-2 min (hang cases).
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
trap 'rm -rf -- "${tmpd:?}"' EXIT

fresh() { # <name> -> copy the two files under test into $tmpd/<name>/scripts
    mkdir -p "$tmpd/$1/scripts/lib"
    cp "$ROOT/scripts/verify-all-constitution-rules.sh" "$tmpd/$1/scripts/"
    cp "$ROOT/scripts/lib/gate_timing_store.sh" "$ROOT/scripts/lib/constitution_rule_audits.sh" "$tmpd/$1/scripts/lib/"
}
run_suite() { SWEEP_UNDER_TEST="$tmpd/$1/scripts/verify-all-constitution-rules.sh" timeout 300 bash "$SUITE" >"$tmpd/$1.out" 2>&1; }

fresh baseline
if run_suite baseline; then ok "baseline: the unmutated copy passes the suite"; else bad "baseline: unmutated copy fails: $(tail -3 "$tmpd/baseline.out" | tr '\n' ' ')"; fi

n=0
for p in "$MUTANTS"/*.patch; do
    [ -f "$p" ] || continue
    n=$((n + 1)); name="$(basename "$p" .patch)"
    fresh "$name"
    if ! ( cd "$tmpd/$name" && patch -p1 -s < "$p" >/dev/null 2>&1 ); then bad "$name: patch does not apply (stale mutant)"; continue; fi
    if cmp -s "$tmpd/$name/scripts/verify-all-constitution-rules.sh" "$tmpd/baseline/scripts/verify-all-constitution-rules.sh" \
       && cmp -s "$tmpd/$name/scripts/lib/gate_timing_store.sh" "$tmpd/baseline/scripts/lib/gate_timing_store.sh"; then bad "$name: patch changed nothing"; continue; fi
    if run_suite "$name"; then bad "$name: SURVIVED (the suite still passes)"; else ok "$name: killed ($(grep -c '^\[FAIL\]' "$tmpd/$name.out") failing case(s))"; fi
done
[ "$n" -ge 6 ] || bad "fewer than 6 mutant patch files found ($n)"

printf '\nRESULT tests=%d failures=%d\n' "$total" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
