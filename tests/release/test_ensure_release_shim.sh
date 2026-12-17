#!/usr/bin/env bash
# Purpose:  Behavioural test for scripts/release/ensure_release_shim.sh — the helper that gives every
#           Constitution-installed project its scripts/release.sh symlink.
#
# Usage:    bash tests/release/test_ensure_release_shim.sh
# Inputs:   scripts/release/ensure_release_shim.sh + the release engine beside it
# Outputs:  one PASS/FAIL line per case + a total; exit 0 iff all passed
# Side-effects: fixtures live in a mktemp -d removed by a trap
# Dependencies: bash, git, python3, mktemp
# Cross-references: docs/scripts/ensure_release_shim.md, §11.4.177, §11.4.287, §1.1
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HELPER="$REPO/scripts/release/ensure_release_shim.sh"
[ -f "$HELPER" ] || { printf 'FATAL: %s missing\n' "$HELPER"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/release-shim-test.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected [$3], got [$2])"; fi; }

mkproj() { # dir — a minimal project with a git repo and nothing else
    local d="$1"; mkdir -p "$d"
    ( cd "$d" && git init -q -b main . && git config user.email t@t && git config user.name t \
        && printf 'x\n' >file && git add file && git commit -qm i ) >/dev/null 2>&1
}

# --- 1. --check fails when there is no shim -------------------------------
P1="$W/p1"; mkproj "$P1"
out="$(bash "$HELPER" --check "$P1" 2>&1)"; rc=$?
check "--check fails on a project with no shim" "$rc" "1"
case "$out" in *missing:*) ok "--check says the shim is missing" ;; *) bad "--check did not say what is missing" ;; esac

# --- 2. apply creates a RELATIVE symlink that resolves --------------------
out="$(bash "$HELPER" "$P1" 2>&1)"; rc=$?
check "apply succeeds" "$rc" "0"
[ -L "$P1/scripts/release.sh" ] && ok "apply created a symlink (not a copy)" || bad "apply did not create a symlink"
tgt="$(readlink "$P1/scripts/release.sh" 2>/dev/null)"
case "$tgt" in
    /*) bad "the link target is ABSOLUTE ($tgt) — it would break when the checkout moves" ;;
    *release_all.sh) ok "the link target is relative and names the engine" ;;
    *) bad "the link target is unexpected ($tgt)" ;;
esac
[ -r "$P1/scripts/release.sh" ] && ok "the link resolves to a readable engine" || bad "the link does not resolve"

# --- 3. --check passes after apply ---------------------------------------
bash "$HELPER" --check "$P1" >/dev/null 2>&1 && ok "--check passes once the shim exists" || bad "--check still fails after apply"

# --- 4. idempotent: a second apply changes nothing and says so ------------
before="$(readlink "$P1/scripts/release.sh")"
out="$(bash "$HELPER" "$P1" 2>&1)"; rc=$?
check "a second apply exits 0" "$rc" "0"
case "$out" in *"already correct"*) ok "a second apply reports it is already correct" ;; *) bad "a second apply did not report idempotence" ;; esac
check "a second apply left the target unchanged" "$(readlink "$P1/scripts/release.sh")" "$before"

# --- 5. never clobbers a REAL file (it could be the project's own script) -
P2="$W/p2"; mkproj "$P2"; mkdir -p "$P2/scripts"; printf '#!/bin/sh\necho mine\n' >"$P2/scripts/release.sh"
out="$(bash "$HELPER" "$P2" 2>&1)"; rc=$?
check "refuses to replace a real file" "$rc" "1"
case "$out" in *"NOT a symlink"*) ok "the refusal explains why it will not replace it" ;; *) bad "the refusal is unexplained" ;; esac
check "the real file is untouched" "$(cat "$P2/scripts/release.sh")" "$(printf '#!/bin/sh\necho mine')"

# --- 6. --force replaces it ---------------------------------------------
bash "$HELPER" --force "$P2" >/dev/null 2>&1 && ok "--force replaces a real file" || bad "--force failed"
[ -L "$P2/scripts/release.sh" ] && ok "--forced path is now a symlink" || bad "--forced path is not a symlink"

# --- 7. repoints a WRONG symlink ----------------------------------------
P3="$W/p3"; mkproj "$P3"; mkdir -p "$P3/scripts"; ln -s /nonexistent/engine.sh "$P3/scripts/release.sh"
out="$(bash "$HELPER" "$P3" 2>&1)"; rc=$?
check "repoints a dangling/wrong symlink" "$rc" "0"
[ -r "$P3/scripts/release.sh" ] && ok "the repointed link resolves" || bad "the repointed link does not resolve"

# --- 8. the shim really forwards to the engine (not just resolves) -------
P4="$W/p4"; mkproj "$P4"; bash "$HELPER" "$P4" >/dev/null 2>&1
mkdir -p "$P4/scripts/release" 2>/dev/null || true
# the engine needs a version tag AND a target: with no config it derives targets from the remotes, so a
# project with no remotes correctly refuses (that is its own test below). Give it one real remote.
( cd "$P4" && git tag proj-v1.0 && git remote add origin "git@gitlab.com:acme/thing.git" ) >/dev/null 2>&1
out="$(cd "$P4" && bash scripts/release.sh 2>&1)"; rc=$?
check "the shim runs the engine (dry run exits 0)" "$rc" "0"
case "$out" in *"next tag:"*proj-v1.1*) ok "the shim forwards to the engine and derives the project's OWN next version" ;; *) bad "the shim did not reach the engine's preflight" ;; esac

# --- 8b. a project with no config AND no supported remote refuses (env error, not a silent no-op) ---
P6="$W/p6"; mkproj "$P6"; bash "$HELPER" "$P6" >/dev/null 2>&1; ( cd "$P6" && git tag proj-v1.0 ) >/dev/null 2>&1
out="$(cd "$P6" && bash scripts/release.sh 2>&1)"; rc=$?
check "no targets (no config, no supported remote) is an environment error" "$rc" "2"
case "$out" in *"no release targets"*) ok "it explains that no release targets could be determined" ;; *) bad "the no-target refusal is unexplained" ;; esac

# --- 9. paired mutation (§1.1): an ABSOLUTE link must be caught ---------
P5="$W/p5"; mkproj "$P5"; mkdir -p "$P5/scripts"
ln -s "$REPO/scripts/release/release_all.sh" "$P5/scripts/release.sh"   # absolute: the defect this guards
out="$(bash "$HELPER" --check "$P5" 2>&1)"; rc=$?
[ "$rc" -ne 0 ] && ok "mutation killed: an absolute link is reported as wrong by --check" \
                || bad "mutation NOT killed: --check accepted an absolute link"


# --- review findings on the shim helper -------------------------------------------------
# M3: --force must not turn a real DIRECTORY into scripts/release.sh/release_all.sh
P7="$W/p7"; mkproj "$P7"; mkdir -p "$P7/scripts/release.sh"
out7="$(bash "$HELPER" --force "$P7" 2>&1)"; rc7=$?
[ "$rc7" -ne 0 ] && ok "mutation killed: --force refuses a real directory at the shim path" \
                 || bad "--force accepted a real directory (it would create scripts/release.sh/release_all.sh)"
case "$out7" in
    *"real directory"*) ok "the refusal names the real directory as the cause" ;;
    *) bad "the refusal does not say a real directory blocked it" ;;
esac
[ -d "$P7/scripts/release.sh" ] && ok "the directory is untouched" || bad "the directory was replaced"

# M4: a DANGLING link is present-but-broken, never reported as "missing"
P8="$W/p8"; mkproj "$P8"; mkdir -p "$P8/scripts"; ln -s "$W/gone-engine.sh" "$P8/scripts/release.sh"
out8="$(bash "$HELPER" --check "$P8" 2>&1)"; rc8=$?
[ "$rc8" -ne 0 ] && ok "a dangling link fails --check" || bad "a dangling link passed --check"
case "$out8" in
    *dangling*) ok "a dangling link is reported as dangling, not as missing (the cause is stated)" ;;
    *missing*)  bad "a dangling link was reported as 'missing' — misleading cause" ;;
    *)          bad "a dangling link produced no explanation" ;;
esac

# M2 note: the helper's symlink-walk bound is unreachable through execution for the same kernel reason as
# the engine's (ELOOP at 40 hops, rc 126, measured). Kept as defence in depth, deliberately untested.

printf '\ntotal: PASS=%d FAIL=%d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] && { printf 'RESULT: PASS\n'; exit 0; } || { printf 'RESULT: FAIL\n'; exit 1; }
