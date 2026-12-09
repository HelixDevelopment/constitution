#!/usr/bin/env bash
# test_git_env_wrappers.sh - regression guard for the subshell git wrappers of the git-env class (CON-653 round 2, F2).
#
# Purpose: scripts/jev/lib_decide.sh (jd__git, used by jev_constitution_sha) and
#   scripts/custody/guards/lib/guard_paths.sh (gp__git, used by guard_repo_root and guard_git_tag) are SOURCED
#   libraries, so they cannot carry a file-level scrub; each wraps its git calls in a subshell that clears the full
#   list of repository-locating variables. This test proves each wrapped function answers about ITS repository when
#   the sourcing caller exports an ambient GIT_DIR pointing at a sentinel repository (different HEAD, different tag),
#   and that the caller's own GIT_DIR is left exported. Paired mutation: the same libraries with the wrapper call
#   replaced by bare `git` MUST make the check fail (kills "revert to bare git").
# Usage: tests/test_git_env_wrappers.sh   (no arguments; no network; writes only under a mktemp sandbox)
# Exit: 0 all checks pass, 1 a check failed, 2 setup could not run. Dependencies: bash, git, sed, coreutils.
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
SB="$(mktemp -d "${TMPDIR:-/tmp}/gewr.XXXXXX")" || exit 2
SB="${SB:?mktemp returned nothing}"
case "$SB" in "${TMPDIR:-/tmp}"/gewr.*) ;; *) echo "refusing odd sandbox $SB"; exit 2 ;; esac
trap 'rm -rf -- "${SB:?}"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); echo "PASS $1"; }
no() { fail=$((fail+1)); echo "FAIL $1"; }
G() { git -c user.email=t@example.invalid -c user.name=t "$@"; }

# sentinel repository: its HEAD sha and tag differ from every real repository below
S="$SB/sentinel"; mkdir -p "$S" && G -C "$S" init -q . && G -C "$S" commit -q --allow-empty -m sentinel && G -C "$S" tag sentinel-tag || exit 2
SENT_SHA="$(G -C "$S" rev-parse --short=12 HEAD)"

# mk_tree <root>: a mini repository carrying the two libraries (and their sibling the jev lib needs), one tagged commit
mk_tree() {
  local r="${1:?}" src="${2:?}"
  mkdir -p "$r/scripts/jev" "$r/scripts/custody/guards/lib" || return 1
  cp "$REPO"/scripts/jev/lib_keys.sh "$r/scripts/jev/" || return 1
  cp "$src"/lib_decide.sh "$r/scripts/jev/" || return 1
  cp "$src"/guard_paths.sh "$r/scripts/custody/guards/lib/" || return 1
  G -C "$r" init -q . && G -C "$r" add -A && G -C "$r" commit -q -m real && G -C "$r" tag realtag
}
# probe <root>: source both libs under an ambient GIT_DIR=sentinel and print what the functions answer
probe() {
  local r="${1:?}"
  env -i PATH="$PATH" GIT_DIR="$S/.git" bash -c '
    . "$1/scripts/jev/lib_decide.sh"; . "$1/scripts/custody/guards/lib/guard_paths.sh"
    echo "sha=$(jev_constitution_sha)"
    echo "tag=$(guard_git_tag "$1")"
    echo "top=$(guard_repo_root "$1" "")"
    echo "gitdir=${GIT_DIR:-UNSET}"' _ "$r" 2>&1
}

# 1. GREEN: the real libraries
R="$SB/real"; mk_tree "$R" "$SB/none" 2>/dev/null
mkdir -p "$SB/srcreal"; cp "$REPO/scripts/jev/lib_decide.sh" "$REPO/scripts/custody/guards/lib/guard_paths.sh" "$SB/srcreal/"
rm -rf -- "${R:?}"; mk_tree "$R" "$SB/srcreal" || exit 2
REAL_SHA="$(G -C "$R" rev-parse --short=12 HEAD)"
out="$(probe "$R")"
[ "$REAL_SHA" != "$SENT_SHA" ] || { echo "setup: real and sentinel sha collide"; exit 2; }
[ "$(echo "$out" | sed -n 's/^sha=//p')" = "$REAL_SHA" ] && ok "jev_constitution_sha answers about its own repository under an ambient GIT_DIR" || no "jev_constitution_sha (got: $out)"
[ "$(echo "$out" | sed -n 's/^tag=//p')" = "realtag" ] && ok "guard_git_tag answers about its own repository under an ambient GIT_DIR" || no "guard_git_tag (got: $out)"
[ "$(echo "$out" | sed -n 's/^top=//p')" = "$R" ] && ok "guard_repo_root resolves the guard's own repository under an ambient GIT_DIR" || no "guard_repo_root (got: $out)"
[ "$(echo "$out" | sed -n 's/^gitdir=//p')" = "$S/.git" ] && ok "the caller's exported GIT_DIR is untouched (subshell-scoped)" || no "caller GIT_DIR changed (got: $out)"

# 2. paired mutations: wrapper call replaced by bare git MUST be caught
mutate() {  # $1 name, $2 file, $3 sed expression
  local d="$SB/src_$1"; mkdir -p "$d"; cp "$REPO/scripts/jev/lib_decide.sh" "$REPO/scripts/custody/guards/lib/guard_paths.sh" "$d/"
  sed -i "$3" "$d/$2"; cmp -s "$d/$2" "$( [ "$2" = lib_decide.sh ] && echo "$REPO/scripts/jev/lib_decide.sh" || echo "$REPO/scripts/custody/guards/lib/guard_paths.sh")" && { no "mutation $1 did not change the file"; return; }
  local m="$SB/mut_$1"; mk_tree "$m" "$d" || { no "mutation $1 setup"; return; }
  local o msha; o="$(probe "$m")"; msha="$(G -C "$m" rev-parse --short=12 HEAD)"
  case "$1" in
    jev) [ "$(echo "$o" | sed -n 's/^sha=//p')" != "$msha" ] && ok "mutation jev (bare git) caught: sentinel sha leaked" || no "mutation jev SURVIVED";;
    gptag) [ "$(echo "$o" | sed -n 's/^tag=//p')" != "realtag" ] && ok "mutation gptag (bare git in guard_git_tag) caught" || no "mutation gptag SURVIVED";;
  esac
}
mutate jev lib_decide.sh 's/jd__git -C "\$d" rev-parse/git -C "$d" rev-parse/'
mutate gptag guard_paths.sh 's/tag="\$(gp__git --no-optional-locks -C "\$repo" describe/tag="$(git --no-optional-locks -C "$repo" describe/'
# (guard_repo_root under -C <dir> returns <dir> with or without an ambient GIT_DIR: bare-git mutant measured equivalent, so none is claimed)

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
