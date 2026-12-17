#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_gitignore_precommit_audit_mutation_test.sh — §1.1 paired mutation test for
# CM-GITIGNORE-PRECOMMIT-AUDIT.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves scripts/gates/cm_gitignore_precommit_audit.sh CAN fail. Per D43 every
# mutation plants a REAL violation inside a private scratch git TREE (a fresh
# `git init` where the offending file is genuinely ADDED to the index), never by
# rewriting the ignore file the gate reads in place. Per §11.4.201(1) a
# golden-FALSE scratch tree proves the gate does not refuse a clean project.
#
# Cases: M0 the consumer repo PASSes · M1 golden-FALSE clean scratch TREE PASS ·
#        M2 a tracked `.env` ⇒ FAIL · M3 a tracked `id_rsa` ⇒ FAIL · M4 no
#        ignore file at all ⇒ FAIL · M5 an ignore file without the `.env` rule
#        ⇒ FAIL · M6 not a git work tree ⇒ SKIP 3 · M7 an empty index ⇒ BLIND 2.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_gitignore_precommit_audit_mutation_test.sh [--root DIR] [--quiet]
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The gate under test and the consumer repository (read-only). The scratch
#   trees are created under a mktemp dir; `git init` needs no network.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   One `✅`/`❌` line per case, then the §1.1 verdict.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Creates throw-away git repositories under a mktemp dir removed on exit; the
#   consumer repo is never written. bash, git, mktemp.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §1.1, §11.4.30, §11.4.201(1)/(6), §11.4.115(F),
#   CM-GITIGNORE-PRECOMMIT-AUDIT, docs/scripts/cm_gitignore_precommit_audit.md,
#   §11.4.18.
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 a case misbehaved · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="$HERE/cm_gitignore_precommit_audit.sh"
ROOT=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "usage: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "root not found: $ROOT" >&2; exit 2; }
[ -f "$GATE" ] || { echo "gate missing: $GATE" >&2; exit 2; }

FAILS=0
say() { [ "$QUIET" -eq 1 ] || echo "$@"; }
ok()  { say "✅ $1"; }
bad() { echo "❌ $1"; FAILS=$((FAILS + 1)); }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_gitignore_mut.XXXXXX")" || { echo "cannot mkdir" >&2; exit 2; }
trap 'rm -rf -- "${WORK:?}"' EXIT

run_gate() {
    CM_GITIGNORE_ROOT="$1" bash "$GATE" --root "$1" --quiet >/dev/null 2>&1
    echo $?
}

# make_git_tree <name> -> path ; a real git repository with a clean index
make_git_tree() {
    local d="$WORK/$1"
    mkdir -p "$d"
    git -C "$d" init -q 2>/dev/null || true
    git -C "$d" config user.email "mut@example.invalid"
    git -C "$d" config user.name "mutation test"
    printf '%s\n' '.env' '*.pem' 'node_modules/' '__pycache__/' '*.pyc' > "$d/.gitignore"
    printf 'clean\n' > "$d/README.md"
    git -C "$d" add .gitignore README.md >/dev/null 2>&1
    git -C "$d" commit -qm "clean baseline" >/dev/null 2>&1
    echo "$d"
}

rc=$(run_gate "$ROOT")
if [ "$rc" -eq 0 ]; then ok "M0 consumer repository: gate PASSes (needle detector reachable)"
else bad "M0 consumer repository returned ${rc}, expected 0"; fi

T="$(make_git_tree clean)"
rc=$(run_gate "$T")
if [ "$rc" -eq 0 ]; then ok "M1 golden-FALSE: clean scratch git tree ⇒ exit 0 (no false refusal)"
else bad "M1 clean scratch tree returned ${rc}, expected 0 (§11.4.201(1))"; fi

T="$(make_git_tree mut_tracked_env)"
printf 'SECRET=planted\n' > "$T/.env"
git -C "${T:?}" add -f .env >/dev/null 2>&1
git -C "${T:?}" commit -qm "plant a tracked .env" >/dev/null 2>&1
rc=$(run_gate "$T")
if [ "$rc" -eq 1 ]; then ok "M2 MUTATION: a tracked .env in a real index ⇒ exit 1"
else bad "M2 tracked .env returned ${rc}, expected 1 — the anti-bluff invariant is not load-bearing"; fi

T="$(make_git_tree mut_tracked_key)"
printf 'planted\n' > "$T/id_rsa"
git -C "${T:?}" add -f id_rsa >/dev/null 2>&1
git -C "${T:?}" commit -qm "plant a tracked id_rsa" >/dev/null 2>&1
rc=$(run_gate "$T")
if [ "$rc" -eq 1 ]; then ok "M3 MUTATION: a tracked SSH key ⇒ exit 1"
else bad "M3 tracked id_rsa returned ${rc}, expected 1"; fi

T="$(make_git_tree mut_no_ignore_file)"
rm -f -- "$T/.gitignore"
git -C "${T:?}" rm -q --cached .gitignore >/dev/null 2>&1
git -C "${T:?}" commit -qm "drop the ignore file" >/dev/null 2>&1
rc=$(run_gate "$T")
if [ "$rc" -eq 1 ]; then ok "M4 MUTATION: no ignore file ⇒ exit 1"
else bad "M4 missing ignore file returned ${rc}, expected 1"; fi

T="$(make_git_tree mut_no_env_rule)"
printf '%s\n' '*.pem' 'node_modules/' > "$T/.gitignore"
git -C "${T:?}" add .gitignore >/dev/null 2>&1
git -C "${T:?}" commit -qm "drop the .env rule" >/dev/null 2>&1
rc=$(run_gate "$T")
if [ "$rc" -eq 1 ]; then ok "M5 MUTATION: ignore file without the .env rule ⇒ exit 1"
else bad "M5 missing .env rule returned ${rc}, expected 1"; fi

T="$WORK/not_a_repo"; mkdir -p "$T"; printf 'x\n' > "$T/README.md"
rc=$(run_gate "$T")
if [ "$rc" -eq 3 ]; then ok "M6 absent subject: not a git work tree ⇒ exit 3 (SKIP, never PASS)"
else bad "M6 non-repo returned ${rc}, expected 3"; fi

T="$WORK/empty_index"; mkdir -p "$T"; git -C "$T" init -q 2>/dev/null || true
rc=$(run_gate "$T")
if [ "$rc" -eq 2 ]; then ok "M7 BLIND: a repository with an empty index ⇒ exit 2 (never PASS)"
else bad "M7 empty index returned ${rc}, expected 2"; fi

echo "── cm_gitignore_precommit_audit_mutation_test: ${FAILS} misbehaving case(s)"
if [ "$FAILS" -ne 0 ]; then
    echo "❌ §1.1 mutation verdict: CM-GITIGNORE-PRECOMMIT-AUDIT is unvalidated instrumentation"
    exit 1
fi
echo "✅ §1.1 mutation verdict: CM-GITIGNORE-PRECOMMIT-AUDIT fails on every planted violation and passes a clean tree"
exit 0
