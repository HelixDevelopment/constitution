# (sourced helper; deliberately no shebang and no .sh extension: not a test entry point for the full-suite census)
# tests/update/common.inc — shared helpers for the scripts/update.sh suite (sourced, never executed).
#
# Every scenario builds a REAL set of git repositories in an explicit `mktemp -d` sandbox: bare "remotes"
# (deep, own, third, main), a recursive clone of main as the work tree (root + own + own/deep + vendor/third),
# real commits with fixed dates. No network (file paths and loopback only), no mocks of git, no stubs of the
# system under test. Hooks used by the interrupt test are REAL git hooks written into a sandbox clone.
# Safety: $HOME is never reassigned; the sandbox is removed with safe_rm_rf restricted to its parent.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
UPDATE_SH="${UPDATE_SH:-$REPO/scripts/update.sh}"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"
export GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 CONSTITUTION_JEV_HOOK=off
export GIT_AUTHOR_NAME=update-test GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=update-test GIT_COMMITTER_EMAIL=t@example.invalid
unset ANTHROPIC_API_KEY NO_COLOR 2>/dev/null || true

T_PASS=0; T_FAIL=0
ok()  { T_PASS=$((T_PASS+1)); [ "${T_QUIET:-0}" = 1 ] || printf '  ok   %s\n' "$*"; }
nok() { T_FAIL=$((T_FAIL+1)); printf '  FAIL %s\n' "$*"; }
check() { local d="$1"; shift; if "$@"; then ok "$d"; else nok "$d"; fi; }
eq() { if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi; }
has() { case "$3" in *"$2"*) ok "$1" ;; *) nok "$1 (missing [$2])" ;; esac; }
hasnt() { case "$3" in *"$2"*) nok "$1 (found [$2])" ;; *) ok "$1" ;; esac; }

SANDBOXES=()
TICK=0
# the post_update_hook.sh fixture (a REAL script the system under test runs): records its environment when asked.
hook_text() { # cap|nocap → script text (cap = declares the project-root capability like the real hook)
  printf '%s\n' '#!/usr/bin/env bash'
  [ "$1" = cap ] && printf '%s\n' '# HELIX_HOOK_CAPABILITIES: project-root'
  printf '%s\n' '[ -n "${UPD_TEST_MARKER:-}" ] && printf "ran\n" >>"$UPD_TEST_MARKER"' \
    '[ -n "${UPD_TEST_ENVLOG:-}" ] && printf "PROJECT_ROOT=%s\nCONST_DIR=%s\nARGS=%s\nPWD=%s\n" "${PROJECT_ROOT:-}" "${CONST_DIR:-}" "$*" "$PWD" >"$UPD_TEST_ENVLOG"' \
    'exit "${UPD_TEST_HOOK_RC:-0}"'
}
stat_mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1" 2>/dev/null; }
mk_nf_path() { # hidden-command… → prints a directory of symlinks to every tool the suite needs EXCEPT the hidden ones
  local d="$S/nfbin" c p hide=" $* "; mkdir -p "$d"
  for c in git bash sh env sed awk tr cut cksum grep date mktemp cat mkdir rm rmdir kill sort head tail ls stat chmod dirname uname sleep cp python3 touch basename find id wc readlink timeout gtimeout flock setsid expr true false mv; do
    case "$hide" in *" $c "*) continue ;; esac
    p=$(command -v "$c" 2>/dev/null) && [ -x "$p" ] && ln -sf "$p" "$d/$c"
  done
  printf '%s' "$d"
}
tick() { TICK=$((TICK+1)); export GIT_AUTHOR_DATE="@$((1600000000+TICK*60)) +0000"; export GIT_COMMITTER_DATE="$GIT_AUTHOR_DATE"; }
cleanup_all() { local s; for s in ${SANDBOXES[@]+"${SANDBOXES[@]}"}; do SAFE_RM_ALLOWED_ROOTS="${s%/*}" SAFE_RM_MIN_DEPTH=2 safe_rm_rf "$s" >/dev/null 2>&1; done; SANDBOXES=(); }
trap cleanup_all EXIT

cf() { # dir file content msg  — write, add, commit with a fixed date
  local d="$1" f="$2" c="$3" m="$4"
  mkdir -p "$(dirname "$d/$f")"; printf '%s\n' "$c" >"$d/$f"
  git -C "$d" add -- "$f" && tick && git -C "$d" commit -q -m "$m"
}
advance() { # remote-name file content msg — a commit pushed to R/<name>.git main (what a teammate does)
  local n="$1" w; w=$(mktemp -d "$S/adv.XXXXXX")
  git clone -q "$R/$n.git" "$w/c" 2>/dev/null && cf "$w/c" "$2" "$3" "$4" && git -C "$w/c" push -q origin HEAD:main 2>/dev/null
}
mkworld() { # sets S R W ; fresh sandbox with remotes and a recursive clone
  S=$(mktemp -d "${TMPDIR:-/tmp}/upd.XXXXXX"); SANDBOXES+=("$S"); R="$S/remotes"; W="$S/work"
  mkdir -p "$R" "$S/seed"
  export GIT_CONFIG_GLOBAL="$S/gitconfig"
  printf '[init]\n\tdefaultBranch = main\n[protocol "file"]\n\tallow = always\n[protocol "ext"]\n\tallow = always\n[user]\n\tname = update-test\n\temail = t@example.invalid\n[advice]\n\tdetachedHead = false\n' >"$GIT_CONFIG_GLOBAL"
  local x
  for x in deep third; do git init -q "$S/seed/$x"; cf "$S/seed/$x" "$x.txt" "$x v1" "$x: initial"; git clone -q --bare "$S/seed/$x" "$R/$x.git"; done
  git init -q "$S/seed/own"; cf "$S/seed/own" own.txt "own v1" "own: initial"
  git -C "$S/seed/own" submodule -q add "$R/deep.git" deep 2>/dev/null; tick; git -C "$S/seed/own" commit -q -m "own: add deep"
  git clone -q --bare "$S/seed/own" "$R/own.git"
  git init -q "$S/seed/main"; cf "$S/seed/main" root.txt "root v1" "root: initial"
  cf "$S/seed/main" shared.txt "base line" "root: shared"
  mkdir -p "$S/seed/main/scripts"
  hook_text cap >"$S/seed/main/scripts/post_update_hook.sh"
  git -C "$S/seed/main" add scripts/post_update_hook.sh; tick; git -C "$S/seed/main" commit -q -m "root: hook"
  git -C "$S/seed/main" submodule -q add "$R/own.git" own 2>/dev/null
  git -C "$S/seed/main" submodule -q add "$R/third.git" vendor/third 2>/dev/null
  tick; git -C "$S/seed/main" commit -q -m "root: add submodules"
  git clone -q --bare "$S/seed/main" "$R/main.git"
  git clone -q --recursive "$R/main.git" "$W" 2>/dev/null
  OWN="$R/own.git $R/deep.git"
  mkdir -p "$S/state"
}
GITC_DATE="@1700000000 +0000"
run_upd() { # args… → OUT (stdout+stderr), RC
  OUT=$(env UPDATE_STATE_DIR="$S/state" UPDATE_OWN_ORGS="$OWN" GIT_COMMITTER_DATE="$GITC_DATE" GIT_AUTHOR_DATE="$GITC_DATE" ${RUNPATH:+PATH=$RUNPATH} \
        "$(command -v bash)" "$UPDATE_SH" --root "${ROOTOVR:-$W}" --no-color "$@" 2>&1 </dev/null); RC=$?
}
norm() { # normalise volatile parts of an output for comparisons
  printf '%s\n' "$1" | sed -E -e "s#$S#<S>#g" -e 's#[0-9a-f]{7,40}#<sha>#g' -e 's#elapsed=[0-9]+s#elapsed=Ns#' -e 's#/[^ ]*\.jsonl#<snapshot>#' -e 's#[0-9]{8}T[0-9]{6}Z-[0-9]+#<ts>#'
}
mkproj() { # needs mkworld: a project repo whose submodule 'constitution' carries the hook; sets P (work clone)
  local w="$S/seed/cons"; git init -q "$w"; cf "$w" cons.txt c1 "cons: initial"; mkdir -p "$w/scripts"
  hook_text cap >"$w/scripts/post_update_hook.sh"; git -C "$w" add scripts/post_update_hook.sh; tick; git -C "$w" commit -q -m "cons: hook"
  git clone -q --bare "$w" "$R/cons.git"
  git init -q "$S/seed/proj"; cf "$S/seed/proj" p.txt p1 "proj: initial"
  git -C "$S/seed/proj" submodule -q add "$R/cons.git" constitution 2>/dev/null; tick; git -C "$S/seed/proj" commit -q -m "proj: add constitution"
  git clone -q --bare "$S/seed/proj" "$R/proj.git"
  git clone -q --recursive "$R/proj.git" "$S/projw" 2>/dev/null; P="$S/projw"
  OWN="$OWN $R/cons.git $R/proj.git"
}
head_of() { git -C "$1" rev-parse HEAD 2>/dev/null; }
refs_of() { git -C "$1" for-each-ref --format='%(refname) %(objectname)' 2>/dev/null; }
remote_state() { local x; for x in main own deep third; do echo "== $x"; refs_of "$R/$x.git"; done; }
tree_state() { # every repo's HEAD + branch + status, for "nothing changed" checks
  local d
  for d in "$W" "$W/own" "$W/own/deep" "$W/vendor/third"; do
    [ -e "$d/.git" ] || continue
    echo "$d $(head_of "$d") $(git -C "$d" symbolic-ref -q HEAD || echo detached)"; git -C "$d" status --porcelain; refs_of "$d"
  done
}
# finish — print the tally; non-zero iff any assertion failed. T_MIN_ASSERTIONS (opt-in per suite,
# default 0 = off) is an assertion floor: a suite that runs FEWER assertions than it declares — a
# scenario silently skipped, a crash mid-run — has lost coverage and must FAIL, never print a green
# tally (a suite that ran 0 assertions used to exit 0). The value must be a non-negative integer;
# anything else is a config error and fails loudly instead of disabling the floor.
finish() {
  local _min="${T_MIN_ASSERTIONS:-0}" _ran=$((T_PASS + T_FAIL))
  case "$_min" in
    ''|*[!0-9]*) printf '  FAIL T_MIN_ASSERTIONS is not a non-negative integer: [%s]\n' "$_min"; T_FAIL=$((T_FAIL + 1)) ;;
    *) if [ "$_min" -gt 0 ] && [ "$_ran" -lt "$_min" ]; then
         printf '  FAIL assertion floor: %d assertion(s) ran, %d required (T_MIN_ASSERTIONS)\n' "$_ran" "$_min"
         T_FAIL=$((T_FAIL + 1))
       fi ;;
  esac
  echo "${T_NAME:-update-tests}: pass=$T_PASS fail=$T_FAIL"
  [ "$T_FAIL" -eq 0 ]
}
