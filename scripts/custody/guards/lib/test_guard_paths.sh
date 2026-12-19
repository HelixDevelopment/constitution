#!/usr/bin/env bash
# scripts/custody/guards/lib/test_guard_paths.sh
#
# Purpose : behaviour test for scripts/custody/guards/lib/guard_paths.sh — the ONE
#           resolver every §11.4.146(D3) custody guard uses to answer "which
#           repository am I guarding, and which tag is it at?". The test proves the
#           ADVERTISED order (env override -> `git rev-parse --show-toplevel` ->
#           the caller's relative fallback) and, just as importantly, the two
#           cases that must REFUSE rather than guess: an override that is not a
#           directory, and nothing resolvable with no fallback.
#
#           Every positive case carries a negative control: a resolver that always
#           answers `$CUSTODY_GUARD_REPO`, or always answers the fallback, passes
#           one half of each pair and fails the other (§11.4.201(1)).
#
# Usage   : bash scripts/custody/guards/lib/test_guard_paths.sh
#
# Inputs  : the library under test, beside this file; bash; git; mktemp.
# Outputs : one `<case-id> PASS|FAIL <detail>` line per assertion, then
#           `VERDICT: PASS|FAIL` and a `<n>/<n>` summary line. Nothing is written
#           outside the mktemp station.
#
# Exit    : 0 every assertion passed | 1 an assertion failed | 2 environment error
#           (the library or a required tool is missing) — a refusal, never a PASS.
#
# Side-effects: one mktemp station holding two throwaway git repositories and one
#           non-git directory, removed on exit through `safe_rm_rf` (§11.4.287,
#           `${VAR:?}`-guarded).
#
# Deps    : bash, git, mktemp, and scripts/lib/safe_rm.sh.
#
# Cross-refs: scripts/custody/guards/lib/guard_paths.sh (the subject);
#           docs/scripts/guard_paths.md; §11.4.6 (never guess a path),
#           §11.4.201(1) (a check must not refuse a correct result either),
#           §11.4.251, §11.4.287, §11.4.17.
# Classification: universal (§11.4.17) — no project literal; every path is built
#           inside the station at run time.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
LIB="${HERE}/guard_paths.sh"
SAFE_RM="${HERE}/../../../lib/safe_rm.sh"

[ -f "$LIB" ] || { echo "guard_paths 0/1 FAIL the library is absent: $LIB"; echo "VERDICT: FAIL"; exit 2; }
[ -f "$SAFE_RM" ] || { echo "guard_paths 0/1 FAIL scripts/lib/safe_rm.sh is absent (§11.4.287)"; echo "VERDICT: FAIL"; exit 2; }
command -v git >/dev/null 2>&1 || { echo "guard_paths 0/1 FAIL git is missing, so rev-parse cannot be exercised"; echo "VERDICT: FAIL"; exit 2; }
# shellcheck source=/dev/null
. "$SAFE_RM" || { echo "guard_paths 0/1 FAIL cannot load safe_rm.sh"; echo "VERDICT: FAIL"; exit 2; }
# shellcheck source=/dev/null
. "$LIB" || { echo "guard_paths 0/1 FAIL cannot load the library"; echo "VERDICT: FAIL"; exit 2; }

T="$(mktemp -d "${TMPDIR:-/tmp}/guard_paths.XXXXXX")" || { echo "guard_paths 0/1 FAIL mktemp station"; echo "VERDICT: FAIL"; exit 2; }
trap 'safe_rm_rf "${T:?}" >/dev/null 2>&1' EXIT

# ── fixtures: two real git repositories and one non-git directory ────────────
mk_repo() { # $1 dir, $2 tag (may be empty)
    mkdir -p "$1" || return 1
    git -c init.defaultBranch=main -C "$1" init -q || return 1
    git -C "$1" config user.email t@example.invalid || return 1
    git -C "$1" config user.name t || return 1
    printf 'x\n' > "$1/f" || return 1
    git -C "$1" add f || return 1
    git -C "$1" commit -qm init || return 1
    [ -z "$2" ] || git -C "$1" tag "$2" || return 1
}
REPO_A="${T}/repo_a"
REPO_B="${T}/repo_b"
NOT_A_REPO="${T}/plain"
mkdir -p "$NOT_A_REPO"
mk_repo "$REPO_A" "v-test-1" || { echo "guard_paths 0/1 FAIL cannot build the fixture repository A"; echo "VERDICT: FAIL"; exit 2; }
mk_repo "$REPO_B" "" || { echo "guard_paths 0/1 FAIL cannot build the fixture repository B"; echo "VERDICT: FAIL"; exit 2; }
mkdir -p "${REPO_A}/scripts/custody/guards" || exit 2
FALLBACK="${REPO_A}/scripts/custody/guards/../../../.."   # deliberately wrong depth
DEEP="${REPO_A}/scripts/custody/guards"

pass=0; fail=0
ok()   { pass=$((pass + 1)); printf '%s PASS %s\n' "$1" "$2"; }
bad()  { fail=$((fail + 1)); printf '%s FAIL %s\n' "$1" "$2"; }

# T1 — the env override WINS over both git and the fallback.
out="$(CUSTODY_GUARD_REPO="$REPO_B" guard_repo_root "$DEEP" "$NOT_A_REPO" 2>/dev/null)"; rc=$?
if [ "$rc" -eq 0 ] && [ "$out" = "$(cd "$REPO_B" && pwd)" ]; then
    ok T1 "CUSTODY_GUARD_REPO wins: $out"
else
    bad T1 "CUSTODY_GUARD_REPO did not win (rc=$rc out=$out)"
fi

# T2 — negative control for T1: with the override unset the SAME call must NOT
#      return repo B, because nothing but the override could have produced it.
out="$(unset CUSTODY_GUARD_REPO; guard_repo_root "$DEEP" "$NOT_A_REPO" 2>/dev/null)"; rc=$?
if [ "$rc" -eq 0 ] && [ "$out" != "$(cd "$REPO_B" && pwd)" ] && [ "$out" = "$(cd "$REPO_A" && pwd)" ]; then
    ok T2 "without the override, git rev-parse resolves the enclosing repository ($out)"
else
    bad T2 "rev-parse step is wrong (rc=$rc out=$out)"
fi

# T3 — a start directory that is NOT inside any git repository falls through to
#      the caller's relative fallback (this is the live-target deployment shape).
out="$(unset CUSTODY_GUARD_REPO; guard_repo_root "$NOT_A_REPO" "$REPO_B" 2>/dev/null)"; rc=$?
if [ "$rc" -eq 0 ] && [ "$out" = "$(cd "$REPO_B" && pwd)" ]; then
    ok T3 "non-git start dir falls back to the caller's directory ($out)"
else
    bad T3 "the fallback did not apply (rc=$rc out=$out)"
fi

# T4 — nothing resolvable and no fallback: REFUSE (2), never print a guess.
out="$(unset CUSTODY_GUARD_REPO; guard_repo_root "$NOT_A_REPO" "" 2>/dev/null)"; rc=$?
if [ "$rc" -eq 2 ] && [ -z "$out" ]; then
    ok T4 "unresolvable with no fallback refuses (rc=2, no stdout)"
else
    bad T4 "unresolvable did not refuse (rc=$rc out=$out)"
fi

# T5 — an override that is not a directory is REFUSED, not silently ignored.
out="$(CUSTODY_GUARD_REPO="${T}/does-not-exist" guard_repo_root "$DEEP" "$REPO_B" 2>/dev/null)"; rc=$?
if [ "$rc" -eq 2 ] && [ -z "$out" ]; then
    ok T5 "a non-directory override refuses instead of falling through"
else
    bad T5 "a bad override did not refuse (rc=$rc out=$out)"
fi

# T6 — --allow-empty: the same unresolvable call returns nothing and succeeds, for
#      a guard that has its own "no repository" path (it must not print a path).
out="$(unset CUSTODY_GUARD_REPO; guard_repo_root "$NOT_A_REPO" "" --allow-empty 2>/dev/null)"; rc=$?
if [ "$rc" -eq 0 ] && [ -z "$out" ]; then
    ok T6 "--allow-empty yields empty stdout with rc=0"
else
    bad T6 "--allow-empty is wrong (rc=$rc out=$out)"
fi

# T7 — the tag: the env override wins.
out="$(CUSTODY_GUARD_TAG="tag-from-env" guard_git_tag "$REPO_A" 2>/dev/null)"; rc=$?
if [ "$rc" -eq 0 ] && [ "$out" = "tag-from-env" ]; then
    ok T7 "CUSTODY_GUARD_TAG wins ($out)"
else
    bad T7 "CUSTODY_GUARD_TAG did not win (rc=$rc out=$out)"
fi

# T8 — the tag: without the override, `git describe` names the real tag (the
#      positive needle proving T7 was not simply always answering the env).
out="$(unset CUSTODY_GUARD_TAG; guard_git_tag "$REPO_A" 2>/dev/null)"; rc=$?
if [ "$rc" -eq 0 ] && [ "$out" = "v-test-1" ]; then
    ok T8 "git describe resolves the real tag ($out)"
else
    bad T8 "git describe path is wrong (rc=$rc out=$out)"
fi

# T9 — the tag of a repository with no tag and no override: `git describe
#      --always` degrades to a commit id, and it must NOT be an invented tag.
out="$(unset CUSTODY_GUARD_TAG; guard_git_tag "$REPO_B" 2>/dev/null)"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Eq '^[0-9a-f]{7,}$'; then
    ok T9 "an untagged repository degrades to git describe --always ($out)"
else
    bad T9 "untagged resolution is wrong (rc=$rc out=$out)"
fi

# T10 — the tag of a non-repository: refuse (1), never fabricate one.
out="$(unset CUSTODY_GUARD_TAG; guard_git_tag "$NOT_A_REPO" 2>/dev/null)"; rc=$?
if [ "$rc" -eq 1 ] && [ -z "$out" ]; then
    ok T10 "a non-repository tag request refuses (rc=1, no stdout)"
else
    bad T10 "non-repository tag request did not refuse (rc=$rc out=$out)"
fi

echo "VERDICT: $([ "$fail" -eq 0 ] && echo PASS || echo FAIL)"
echo "$pass/$((pass + fail)) assertions passed"
[ "$fail" -eq 0 ] || exit 1
exit 0
