#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_commit_push_always_unblocked_mutation_test.sh — §1.1 paired mutation test
# for CM-COMMIT-PUSH-ALWAYS-UNBLOCKED (§11.4.234).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Prove the gate is load-bearing: each mutation CHANGES THE CONDITION the gate
# asserts (it never merely deletes the gate's own literal strings), and the gate
# MUST flip to FAIL, or BLIND for the control-needle mutation.
#
#   M1 wire an executable pre-push hook via core.hooksPath   -> C2 FAIL
#   M2 a routine script running `git push --no-verify`       -> C1 FAIL
#   M3 the in-tree hook-logic directory removed              -> C3 FAIL
#   M4 the documented deferral escape removed                -> C4 FAIL
#   M5 the detector blinded while a blocking hook stays wired -> BLIND (exit 2)
#   M0 golden case: the unmutated fixture tree                -> PASS (exit 0)
#
# §11.4.201(1) golden-FALSE: M0 is the negative control that keeps a gate which
# refuses everything from passing this suite.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_commit_push_always_unblocked_mutation_test.sh
#     (no arguments; works only in a mktemp -d scratch tree, §11.4.287)
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   The gate under test, beside this file. No environment variable, no network.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   `PASS <name>` / `FAIL <name>` lines and a final verdict line; exit 0 when
#   every expectation holds, 1 otherwise.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Creates and removes one mktemp -d scratch tree; the project tree is never
#   written.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, git, mktemp, sed. Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.234, §11.4.201(1)(6), §11.4.287,
#   scripts/gates/cm_commit_push_always_unblocked.sh,
#   docs/scripts/cm_commit_push_always_unblocked.md.
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 all expectations hold · 1 at least one expectation failed
#
# ── Last verified ───────────────────────────────────────────────────────────
#   2026-12-06 — 6/6 expectations hold against the real gate.
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
GATE="$HERE/cm_commit_push_always_unblocked.sh"
[ -f "$GATE" ] || { echo "FATAL: gate not found at $GATE" >&2; exit 1; }

PASSES=0
FAILS=0
expect() {
    local name=$1 want=$2 got=$3
    if [ "$want" = "$got" ]; then PASSES=$((PASSES+1)); echo "PASS $name (rc=$got)"
    else FAILS=$((FAILS+1)); echo "FAIL $name want=$want got=$got"; fi
}

T=$(mktemp -d)
trap 'rm -rf "${T:?}"' EXIT

# _fixture <dir> — a golden-good tree: clean routine script, preserved hook
# logic, documented deferral, no hook wiring.
_fixture() {
    local d=$1
    rm -rf "${d:?}"; mkdir -p "$d/scripts/hooks" "$d/docs"
    printf '#!/usr/bin/env bash\nset -u\ngit push origin main\n' > "$d/scripts/release.sh"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$d/scripts/hooks/pre-commit"
    printf '# Guide\n\nA recorded deferral keeps the skipped gate owed.\n' > "$d/docs/guide.md"
    git -C "$d" init -q -b main
    git -C "$d" config user.email t@example.com
    git -C "$d" config user.name t
}

R="$T/root"
_fixture "$R"

# M0 golden case
bash "$GATE" --root "$R" --quiet >/dev/null 2>&1
expect "M0 golden-good fixture tree -> 0" 0 $?

# M1 a blocking hook is wired
mkdir -p "$R/hooks"
printf '#!/bin/sh\nexit 1\n' > "$R/hooks/pre-push"
chmod +x "$R/hooks/pre-push"
git -C "$R" config core.hooksPath hooks
bash "$GATE" --root "$R" --quiet >/dev/null 2>&1
expect "M1 executable pre-push wired via core.hooksPath -> 1" 1 $?
git -C "$R" config --unset core.hooksPath
rm -rf "$R/hooks"

# M2 routine --no-verify
printf '#!/usr/bin/env bash\nset -u\ngit push --no-verify origin main\n' > "$R/scripts/release.sh"
bash "$GATE" --root "$R" --quiet >/dev/null 2>&1
expect "M2 routine git push --no-verify -> 1" 1 $?
printf '#!/usr/bin/env bash\nset -u\ngit push origin main\n' > "$R/scripts/release.sh"

# M3 hook logic deleted
mv "$R/scripts/hooks" "$R/scripts/hooks.gone"
bash "$GATE" --root "$R" --quiet >/dev/null 2>&1
expect "M3 hook-logic directory removed -> 1" 1 $?
mv "$R/scripts/hooks.gone" "$R/scripts/hooks"

# M4 documented deferral removed
printf '# Guide\n\nNothing about escapes here.\n' > "$R/docs/guide.md"
bash "$GATE" --root "$R" --quiet >/dev/null 2>&1
expect "M4 documented deferral escape removed -> 1" 1 $?
printf '# Guide\n\nA recorded deferral keeps the skipped gate owed.\n' > "$R/docs/guide.md"

# M5 detector blinded while a blocking hook STAYS wired -> the control needle is
# the only thing that can tell this apart from a clean tree.
mkdir -p "$R/hooks"
printf '#!/bin/sh\nexit 1\n' > "$R/hooks/pre-push"
chmod +x "$R/hooks/pre-push"
git -C "$R" config core.hooksPath hooks
MG="$T/gate_blind.sh"
sed 's#^_blocking_hooks() {#_blocking_hooks() {\n    return 0#' "$GATE" > "$MG"
chmod +x "$MG"
bash "$MG" --root "$R" --quiet >/dev/null 2>&1
expect "M5 detector blinded with a blocking hook wired -> 2 (BLIND, never PASS)" 2 $?

echo "----------------------------------------------------------------------"
if [ "$FAILS" -ne 0 ]; then
    echo "❌ CM-COMMIT-PUSH-ALWAYS-UNBLOCKED mutation test: $FAILS of $((PASSES+FAILS)) expectation(s) FAILED"
    exit 1
fi
echo "✅ CM-COMMIT-PUSH-ALWAYS-UNBLOCKED mutation test: all $PASSES expectation(s) hold — MUTATION PAIR VALID"
exit 0
