#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_handoff_resumption_prompt_present_mutation_test.sh — §1.1 paired mutation
# test for cm_handoff_resumption_prompt_present.sh (§11.4.131 /
# CM-HANDOFF-RESUMPTION-PROMPT-PRESENT).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION —
# the RUNNABLE, fetch-first resumption block — in a disposable scratch tree
# (§11.4.84). D43: mutations remove the block / the fetch / the heading, never a
# decoration the gate reads.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1 golden-GOOD (heading + fenced block + fetch + 3 commands) PASSES.
#   T2 mutate CONDITION: the block becomes prose -> FAILs.
#   T3 restore -> PASSES.
#   T4 mutate CONDITION: the block loses its `git fetch` line -> FAILs.
#   T5 mutate CONDITION: the resumption heading is removed -> FAILs.
#   T6 false-positive guard: a compliant block with exactly --min-commands
#      commands PASSES (no over-fire on a minimal-but-valid prompt).
#   T7 BLIND path: a document with no continuation/resumption/status token at
#      all -> exit 2 (the control needle refuses to guess).
#   T8 SKIP path: no declared continuation document -> exit 3, never PASS.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_handoff_resumption_prompt_present_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates + removes a temp directory ($(mktemp -d)).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, mktemp. Invokes the gate from the same directory.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1, §11.4.131, §12.10, §11.4.37, cm_handoff_resumption_prompt_present.sh.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required. 1 — at least one did not.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_handoff_resumption_prompt_present.sh"

scratch="$(mktemp -d)"
cleanup() { rm -rf "${scratch:?must be non-empty}"; }
trap cleanup EXIT

mkdir -p "$scratch/docs"
fail_count=0
pass=0
check() { if [ "$1" -eq 0 ]; then pass=$((pass + 1)); echo "MUTATION-TEST: $2"; else fail_count=$((fail_count + 1)); echo "MUTATION-TEST-FAIL: $2"; fi; }

mk_fixture() {
    cat > "$scratch/docs/CONTINUATION.md" << 'EOF'
# Continuation

| Field | Value |
|---|---|
| Status | active |

## Live state

The suite is green; three items are in flight.

## RESUMPTION — run these first

```bash
cd "$(dirname "$0")"
git fetch --all --prune
git log --oneline HEAD..@{u}
git rev-parse HEAD && git branch --show-current
```
EOF
}
mk_fixture

# ---- T1 golden-GOOD ----
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T1 golden-GOOD (runnable fetch-first prompt) PASSED as required" || { check 1 "T1 golden-GOOD did not PASS"; echo "$out"; }

# ---- T2 mutate the CONDITION: fenced block becomes prose ----
cat > "$scratch/docs/CONTINUATION.md" << 'EOF'
# Continuation

## RESUMPTION

Resume by fetching, then reading the branch, then running the suite.
EOF
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T2 mutation (prose instead of a runnable block) correctly FAILED" || { check 1 "T2 mutation (prose) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T3 restore ----
mk_fixture
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T3 restore PASSED as required" || { check 1 "T3 restore did not PASS"; echo "$out"; }

# ---- T4 mutate the CONDITION: drop the fetch-first step ----
mk_fixture
sed -i '/git fetch --all --prune/d' "$scratch/docs/CONTINUATION.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T4 mutation (no git fetch) correctly FAILED" || { check 1 "T4 mutation (missing fetch) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T5 mutate the CONDITION: remove the resumption heading ----
mk_fixture
sed -i 's|^## RESUMPTION.*|## Notes|' "$scratch/docs/CONTINUATION.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 1 ] && check 0 "T5 mutation (heading removed) correctly FAILED" || { check 1 "T5 mutation (no heading) did NOT fail (rc=$rc)"; echo "$out"; }

# ---- T6 false-positive guard: minimal but valid block, floor lowered ----
cat > "$scratch/docs/CONTINUATION.md" << 'EOF'
# Continuation

## Handoff

```bash
git fetch --all --prune
git rev-parse HEAD
git status --short
```
EOF
out="$("$gate" --root "$scratch" --min-commands 3 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && check 0 "T6 false-positive guard (minimal compliant prompt) PASSED as required" || { check 1 "T6 false-positive guard incorrectly FAILED"; echo "$out"; }

# ---- T7 BLIND path: needle absent -> exit 2 ----
printf '%s\n' '# Untitled dump' '' 'nothing to see' > "$scratch/docs/CONTINUATION.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && check 0 "T7 BLIND path (control needle absent) exited 2 as required" || { check 1 "T7 BLIND path did not exit 2 (rc=$rc)"; echo "$out"; }

# ---- T8 SKIP path: no continuation document -> exit 3, never PASS ----
rm -f "$scratch/docs/CONTINUATION.md"
out="$("$gate" --root "$scratch" 2>&1)"; rc=$?
[ "$rc" -eq 3 ] && check 0 "T8 SKIP path (no continuation doc) exited 3 as required (never PASS)" || { check 1 "T8 SKIP path did not exit 3 (rc=$rc)"; echo "$out"; }

echo "======================================================================"
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: ${fail_count} sub-case(s) FAILED"
    echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=${fail_count}"
    exit 1
fi
echo "MUTATION-TEST: ALL SUB-CASES PASSED — CM-HANDOFF-RESUMPTION-PROMPT-PRESENT is genuinely load-bearing"
echo "MUTATION-TEST-SUMMARY: pass=${pass} fail=0"
exit 0
