#!/usr/bin/env bash
# test_git_env_wrappers.sh - regression guard for the subshell git wrappers of the git-env class (CON-653 round 2, F2).
#
# Purpose: scripts/jev/lib_decide.sh (jd__git, used by jev_constitution_sha) and
#   scripts/custody/guards/lib/guard_paths.sh (gp__git, used by guard_repo_root and guard_git_tag) are SOURCED
#   libraries, so they cannot carry a file-level scrub; each wraps its git calls in a subshell that clears the full
#   list of repository-locating variables. This test proves each wrapped function answers about ITS repository when
#   the sourcing caller exports an ambient GIT_DIR / GIT_WORK_TREE / a missing GIT_COMMON_DIR (guard_repo_root is probed
#   from a SUBDIRECTORY, the shape of its 34 real callers), and that the caller's own GIT_DIR stays exported and the
#   caller's shell survives a direct wrapper call. Paired mutations (7, each MUST make a named check fail): bare git in
#   jev_constitution_sha, guard_git_tag and guard_repo_root; a wrapper list cut to GIT_DIR only; a wrapper list that lost
#   GIT_DIR; a brace group instead of a subshell in either wrapper. (Round 3: the round-2 test probed guard_repo_root from the
#   repository ROOT, where a bare-git defect is invisible; the claim that such a mutant was "equivalent" was wrong.)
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

# mk_tree <root> <src-dir>: a mini repository carrying the two libraries (and the sibling the jev lib needs), one tagged commit
mk_tree() {
  local r="${1:?}" src="${2:?}"
  mkdir -p "$r/scripts/jev" "$r/scripts/custody/guards/lib" || return 1
  cp "$REPO"/scripts/jev/lib_keys.sh "$r/scripts/jev/" || return 1
  cp "$src"/lib_decide.sh "$r/scripts/jev/" || return 1
  cp "$src"/guard_paths.sh "$r/scripts/custody/guards/lib/" || return 1
  G -C "$r" init -q . && G -C "$r" add -A && G -C "$r" commit -q -m real && G -C "$r" tag realtag
}
# probe <root>: source both libs under three ambient repository-locating variables and print what the functions answer.
#   GIT_DIR=<sentinel>         : sha / tag / the repository root resolved from a SUBDIRECTORY (R2-A: the 34 real callers pass their own
#                                $HERE, a subdirectory, never the repository root; the root as start directory cannot expose a bare-git
#                                defect because git then finds the repository from the directory itself)
#   GIT_WORK_TREE=<sentinel>   : the repository root again, from a subdirectory
#   GIT_COMMON_DIR=<missing>   : the sha (git fails with `not a git repository` under a missing common dir, so only a scrub that clears
#                                GIT_COMMON_DIR answers correctly; this is what kills a wrapper whose list was cut to GIT_DIR only)
# After the direct (non-$(...)) wrapper calls the line `alive=yes` must still print and GIT_DIR must still be exported
# (a brace-group wrapper would `exec git` over the caller's shell and drop the caller's variables).
probe() {
  local r="${1:?}"
  env -i PATH="$PATH" GIT_DIR="$S/.git" bash -c '
    . "$1/scripts/jev/lib_decide.sh"; . "$1/scripts/custody/guards/lib/guard_paths.sh"
    echo "sha=$(jev_constitution_sha)"
    echo "tag=$(guard_git_tag "$1")"
    echo "top=$(guard_repo_root "$1/scripts/custody/guards" "")"
    jd__git -C "$1" rev-parse HEAD >/dev/null 2>&1; gp__git -C "$1" rev-parse HEAD >/dev/null 2>&1
    echo "alive=yes"
    echo "gitdir=${GIT_DIR:-UNSET}"' _ "$r" 2>&1
  env -i PATH="$PATH" GIT_WORK_TREE="$S" bash -c '
    . "$1/scripts/custody/guards/lib/guard_paths.sh"
    echo "wt_top=$(guard_repo_root "$1/scripts/custody/guards" "")"' _ "$r" 2>&1
  env -i PATH="$PATH" GIT_COMMON_DIR="$SB/nonexistent-common" bash -c '
    . "$1/scripts/jev/lib_decide.sh"
    echo "cd_sha=$(jev_constitution_sha)"' _ "$r" 2>&1
}
# verdict <root> <expected-sha>: one token per check, ok|BAD, from the probe output
verdict() {
  local r="${1:?}" esha="${2:?}" o; o="$(probe "$r")"
  local v; v() { [ "$(echo "$o" | sed -n "s/^$1=//p")" = "$2" ] && printf '%s:ok ' "$1" || printf '%s:BAD ' "$1"; }
  v sha "$esha"; v tag realtag; v top "$r"; v alive yes; v gitdir "$S/.git"; v wt_top "$r"; v cd_sha "$esha"; echo
}

# 1. GREEN: the real libraries
R="$SB/real"
mkdir -p "$SB/srcreal"; cp "$REPO/scripts/jev/lib_decide.sh" "$REPO/scripts/custody/guards/lib/guard_paths.sh" "$SB/srcreal/"
mk_tree "$R" "$SB/srcreal" || exit 2
REAL_SHA="$(G -C "$R" rev-parse --short=12 HEAD)"
[ "$REAL_SHA" != "$SENT_SHA" ] || { echo "setup: real and sentinel sha collide"; exit 2; }
got="$(verdict "$R" "$REAL_SHA")"
chk() {  # chk <token-name> <message>  (reads $got)
  case "$got" in *"$1:ok "*) ok "$2";; *) no "$2 (got: $got)";; esac
}
chk sha "jev_constitution_sha answers about its own repository under an ambient GIT_DIR"
chk tag "guard_git_tag answers about its own repository under an ambient GIT_DIR"
chk top "guard_repo_root resolves the guard's own repository from a SUBDIRECTORY under an ambient GIT_DIR (the real caller shape)"
chk wt_top "guard_repo_root resolves the guard's own repository from a SUBDIRECTORY under an ambient GIT_WORK_TREE"
chk cd_sha "jev_constitution_sha answers about its own repository under an ambient GIT_COMMON_DIR"
chk alive "the wrappers are subshell-scoped: a direct call leaves the caller's shell running"
chk gitdir "the caller's exported GIT_DIR is untouched (subshell-scoped)"

# 2. paired mutations: each mutant is the same two libraries with one defect, and MUST make the named token(s) BAD.
#    mutate <name> <file> <sed-script> <tokens-that-must-be-BAD...>
mutate() {
  local n="${1:?}" f="${2:?}" sedx="${3:?}"; shift 3
  local d="$SB/src_$n" orig m o t allbad=1
  mkdir -p "$d"; cp "$REPO/scripts/jev/lib_decide.sh" "$REPO/scripts/custody/guards/lib/guard_paths.sh" "$d/"
  orig="$REPO/scripts/custody/guards/lib/guard_paths.sh"; [ "$f" = lib_decide.sh ] && orig="$REPO/scripts/jev/lib_decide.sh"
  sed -i "$sedx" "$d/$f"
  cmp -s "$d/$f" "$orig" && { no "mutation $n did not change the file"; return; }
  m="$SB/mut_$n"; mk_tree "$m" "$d" || { no "mutation $n setup"; return; }
  o="$(verdict "$m" "$(G -C "$m" rev-parse --short=12 HEAD)")"
  for t in "$@"; do case "$o" in *"$t:BAD "*) ;; *) allbad=0;; esac; done
  [ "$allbad" = 1 ] && ok "mutation $n caught ($*: BAD)" || no "mutation $n SURVIVED (wanted BAD: $*; got: $o)"
}
BARE_JD='s/jd__git -C "\$d" rev-parse/git -C "$d" rev-parse/'
BARE_TAG='s/tag="\$(gp__git --no-optional-locks -C "\$repo" describe/tag="$(git --no-optional-locks -C "$repo" describe/'
BARE_TOP='s/top="\$(gp__git --no-optional-locks -C "\$start" rev-parse/top="$(git --no-optional-locks -C "$start" rev-parse/'
mutate jev      lib_decide.sh   "$BARE_JD" sha cd_sha
mutate gptag    guard_paths.sh  "$BARE_TAG" tag
mutate w4_root  guard_paths.sh  "$BARE_TOP" top wt_top       # reviewer mutant W4 (R2-A): guard_repo_root back to bare git
# W5: the jev wrapper clears GIT_DIR only (the list cut short)
mutate w5_jdlist lib_decide.sh  '/^jd__git() {/,/^}/ s/for _ge_v in GIT_DIR GIT_WORK_TREE [A-Z_ ]*; do/for _ge_v in GIT_DIR; do/' cd_sha
# W6: the guard wrapper's list lost GIT_DIR
mutate w6_gplist guard_paths.sh '/^gp__git() {/,/^}/ s/for _ge_v in GIT_DIR GIT_WORK_TREE /for _ge_v in GIT_WORK_TREE /' top
# W3 / W7: the subshell `( )` changed to a brace group `{ }` (the wrapper would `exec git` over the caller's shell)
mutate w3_jdbrace lib_decide.sh  '/^jd__git() {/,/^}/ { s/^  ($/  {/; s/^  )$/  }/ }' alive gitdir
mutate w7_gpbrace guard_paths.sh '/^gp__git() {/,/^}/ { s/^  ($/  {/; s/^  )$/  }/ }' alive gitdir

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
