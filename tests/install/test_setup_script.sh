#!/usr/bin/env bash
# tests/install/test_setup_script.sh — suite for scripts/setup.sh BOOTSTRAP mode and scripts/install.sh.
#
# What is REAL here: the scripts under test, real git repositories (bare upstreams, projects, nested
# submodules) built under one mktemp -d sandbox, file:// remotes (no network, no secrets), the real
# codegraph/lumen are never reached (PATH is restricted).
# What is a LABELLED TEST FIXTURE (gate-logic tests, section 11.4.289(C)): the fixture constitution's
# scripts/setup.sh / update_constitution.sh / codegraph_safe.sh (they record their arguments; update.sh and
# update_constitution.sh mirror the flags of the REAL scripts, and one test (t24) runs the REAL update.sh), and the PATH-shimmed
# `codegraph` / `lumen` that record call order and arguments. They prove setup.sh calls them correctly; they
# do not prove codegraph or lumen work. The one test against the REAL constitution scripts is t22.
#
# Usage: bash tests/install/test_setup_script.sh            (all tests)
#        SETUP_TESTS="t06 t07" bash tests/install/test_setup_script.sh
#        SETUP_UNDER_TEST=/path/to/setup.sh ...    (mutation runner uses this)
# Exit 0 when every assertion passed.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
T_NAME="setup-script"
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
SETUP="${SETUP_UNDER_TEST:-$REPO/scripts/setup.sh}"
INSTALL_SH="${INSTALL_UNDER_TEST:-$REPO/scripts/install.sh}"
new_sandbox
export NO_COLOR=1
BIN="$SB/bin"; mkdir -p "$BIN"
LOG="$SB/fixture.log"; : >"$LOG"
export HELIX_FIXTURE_LOG="$LOG"
# restricted PATH: system tools + our shim dir; the host's real codegraph / lumen are NOT on it
SAFE_PATH="$BIN:/usr/bin:/bin"
eq "control needle: real codegraph is not on the restricted PATH" "" "$(PATH="$SAFE_PATH" command -v codegraph || true)"
eq "control needle: real lumen is not on the restricted PATH" "" "$(PATH="$SAFE_PATH" command -v lumen || true)"
check "control needle: git is on the restricted PATH" env PATH="$SAFE_PATH" sh -c 'command -v git >/dev/null'

# ── fixtures ────────────────────────────────────────────────────────────
# mk_nested NAME — bare repo with one commit
mk_nested() {
  local n="$1" w="$SB/nest_$1.work"
  [ -d "$SB/nest_$n.git" ] && return 0
  git init -q "$w" && printf 'nested %s\n' "$n" >"$w/README" && git -C "$w" add README && git -C "$w" commit -q -m "nested $n" \
    && git clone -q --bare "$w" "$SB/nest_$n.git"
}
# mk_upstream NAME [update_sh] [update_const] [nogemini] — LABELLED TEST FIXTURE constitution
mk_upstream() {
  local name="$1"; shift; local f w="$SB/$name.work" b="$SB/$name.git" us=0 uc=0 ng=0 sf=0 cl=0 ru=0 bn=0 vf=0
  for f in "$@"; do case "$f" in update_sh) us=1 ;; update_const) uc=1 ;; nogemini) ng=1 ;; safe) sf=1 ;; carrierlist) cl=1 ;; realupd) ru=1 ;; badnest) bn=1 ;; verifier) vf=1 ;; esac; done
  mk_nested a; mk_nested b; mk_nested tp
  git init -q "$w" || return 1
  printf '# Helix Universal Constitution (TEST FIXTURE)\n' >"$w/Constitution.md"
  local n; for n in CLAUDE AGENTS QWEN GEMINI; do
    [ "$n" = GEMINI ] && [ "$ng" = 1 ] && continue
    printf '# Helix Constitution TEST FIXTURE %s.md\n' "$n" >"$w/$n.md"
  done
  mkdir -p "$w/scripts"
  cat >"$w/scripts/setup.sh" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE hook installer (records its arguments; not the real scripts/setup.sh)
printf 'hooks-setup %s\n' "$*" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
case " $* " in *" --check-only "*) [ "${HELIX_FIXTURE_CHECK_FAIL:-0}" = 1 ] && exit 1; exit 0 ;; esac
if [ -n "${HELIX_FIXTURE_HOOK_SLEEP:-}" ]; then sleep "$HELIX_FIXTURE_HOOK_SLEEP" & printf '%s %s\n' "$$" "$!" >"${HELIX_FIXTURE_PIDFILE:?}"; wait; fi
[ "${HELIX_FIXTURE_HOOK_FAIL:-0}" = 1 ] && exit 1
exit 0
EOF
  printf '#!/usr/bin/env bash\n# TEST FIXTURE\nexit 0\n' >"$w/scripts/post_update_hook.sh"
  if [ "$ru" = 1 ]; then
    # the REAL update.sh (read-only copy of the file under review), not a fixture
    cp "$REAL_UPDATE_SH" "$w/scripts/update.sh" || return 1
  elif [ "$us" = 1 ]; then cat >"$w/scripts/update.sh" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE update.sh. Mirrors the flags of the REAL scripts/update.sh (--root --dry-run --no-fetch --only --timeout --own-org
# --no-init --init-third-party --max-depth --no-hook --no-color --quiet --verbose --restore --help); anything else (--project-root,
# --ref, --check ...) is rejected with exit 2 like the real one. "Rebases": here it detaches the checkout onto origin/main.
printf 'update.sh %s\n' "$*" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
root=""
case "${1:-}" in -h|--help)
  if [ "${HELIX_FIXTURE_USAGE:-}" = old ]; then echo "usage: update.sh [--project-root DIR] [--ref REF]"; else
    echo "update.sh [--root DIR] [--dry-run] [--no-fetch] [--only PATH] [--timeout SEC] [--own-org PATTERN] [--no-init] [--init-third-party] [--max-depth N] [--no-hook]"; fi
  exit 10 ;; esac
while [ $# -gt 0 ]; do case "$1" in
  --root) root="$2"; shift 2 ;; --root=*) root="${1#--root=}"; shift ;;
  --only|--timeout|--own-org|--max-depth|--restore) shift 2 ;;
  --dry-run|--no-fetch|--no-init|--init-third-party|--no-hook|--no-color|--quiet|--verbose) shift ;;
  *) echo "update.sh: unknown argument: $1" >&2; exit 2 ;; esac; done
[ "${HELIX_FIXTURE_UPDATE_RC:-0}" != 0 ] && exit "$HELIX_FIXTURE_UPDATE_RC"
[ "${HELIX_FIXTURE_UPD_NOOP:-0}" = 1 ] && exit 0
git -C "$root" fetch -q origin && git -C "$root" checkout -q --detach origin/main || exit 1
if [ "${HELIX_FIXTURE_UPD_LOCAL:-0}" = 1 ]; then git -C "$root" -c user.name=t -c user.email=t@e commit -q --allow-empty -m "local commit made by the update"; fi
exit 0
EOF
  fi
  if [ "$uc" = 1 ]; then cat >"$w/scripts/update_constitution.sh" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE update_constitution.sh. Mirrors the REAL interface: --check --ref REF --dry-run --no-hook --jev-hook --commit
# --project-root DIR; without --ref the target is the NEWEST RELEASE TAG (helixconstitution-v*), else origin/main.
printf 'update_constitution.sh %s\n' "$*" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
ref=""
while [ $# -gt 0 ]; do case "$1" in
  --ref) ref="$2"; shift 2 ;; --project-root) shift 2 ;;
  --check|--dry-run|--no-hook|--jev-hook|--commit) shift ;;
  *) echo "update_constitution.sh: unknown argument: $1" >&2; exit 2 ;; esac; done
[ "${HELIX_FIXTURE_UC_NOOP:-0}" = 1 ] && exit 0
d="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
git -C "$d" fetch -q --tags origin
if [ -z "$ref" ]; then ref="$(git -C "$d" tag -l 'helixconstitution-v*' | sort -V | tail -n 1)"; [ -n "$ref" ] || ref=origin/main; fi
git -C "$d" checkout -q --detach "$ref"
EOF
  fi
  if [ "$sf" = 1 ]; then mkdir -p "$w/scripts/codegraph"; cat >"$w/scripts/codegraph/codegraph_safe.sh" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE codegraph_safe.sh (the writer entry). It reproduces the REAL entry's DETACH CONTRACT (read from the real
# scripts/codegraph/codegraph_safe.sh, section "Usage"/"Exit codes"): init/index (and a bulk sync) start a DETACHED supervisor
# (setsid nohup) that writes .codegraph/index_runs/run_<id>.pids (indexer=PID supervisor=PID) and, when it ends, run_<id>.result
# (line 1 "EXIT=<code>"); WITHOUT --wait the entry prints "not waiting" and exits 0 at once; WITH --wait it polls for the result file and
# exits with the EXIT code. Knobs: FAKE_SAFE_RC (the run's result code, default 0), FAKE_SAFE_DETACH_S (how long the detached run takes,
# default 0.3), FAKE_SAFE_USAGE_RC (exit at once with that code, like a usage error). It records its arguments and cwd.
printf 'codegraph_safe %s (cwd=%s)\n' "$*" "$(basename "$PWD")" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
[ -n "${FAKE_SAFE_USAGE_RC:-}" ] && exit "$FAKE_SAFE_USAGE_RC"
# --help: setup PROBES this usage text to learn whether the entry has --wait (t62). FAKE_SAFE_NO_WAIT=1 reproduces an OLDER
# writer whose usage has no --wait (and that then ignores the flag), so setup must not pass it and must not claim the run finished.
for a in "$@"; do case "$a" in
  --help|-h) printf 'Usage: codegraph_safe.sh [options] <op>\n  --project DIR   project root\n'
    [ "${FAKE_SAFE_NO_WAIT:-0}" = 1 ] || printf '  --wait          block until a detached bulk run finishes\n'
    exit 0 ;;
esac; done
proj="$PWD"; wait=0; op=""
while [ $# -gt 0 ]; do case "$1" in --project) proj="$2"; shift 2 ;; --wait) wait=1; shift ;; init|index|sync) op="$1"; shift ;; *) shift ;; esac; done
runs="$proj/.codegraph/index_runs"; mkdir -p "$runs"
id="fixture_$$"
: >"$runs/run_$id.pids"
setsid nohup bash -c 'sleep "$1"; printf "EXIT=%s\nVERDICT fixture\n" "$2" >"$3"' _ "${FAKE_SAFE_DETACH_S:-0.3}" "${FAKE_SAFE_RC:-0}" "$runs/run_$id.result.tmp" </dev/null >/dev/null 2>&1 &
sv=$!
printf 'supervisor=%s\nindexer=%s\n' "$sv" "$sv" >"$runs/run_$id.pids"
# the result must appear atomically under its final name (the real one is written by the supervisor when the run ends)
setsid nohup bash -c 'while kill -0 "$1" 2>/dev/null; do sleep 0.1; done; mv -f "$2.tmp" "$2"' _ "$sv" "$runs/run_$id.result" </dev/null >/dev/null 2>&1 &
echo "run $id started detached"
if [ "$wait" -ne 1 ]; then echo "not waiting (use --wait)"; exit 0; fi
while [ ! -f "$runs/run_$id.result" ]; do sleep 0.1; done
code="$(sed -n '1s/^EXIT=//p' "$runs/run_$id.result")"
exit "$code"
EOF
  fi
  if [ "$vf" = 1 ]; then mkdir -p "$w/scripts/deps_manifest"; cat >"$w/scripts/deps_manifest/verify_helix_deps_manifests.sh" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE manifest verifier (gate-logic): --scaffold DIR --write creates DIR/helix-deps.yaml; --validate-file F exits HELIX_FIXTURE_VALIDATE_RC (default 0)
printf 'verifier %s\n' "$*" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
case "${1:-}" in
  --scaffold) printf 'schema_version: 1\ndeps: []\n' >"${2:-.}/helix-deps.yaml"; exit 0 ;;
  --validate-file) exit "${HELIX_FIXTURE_VALIDATE_RC:-0}" ;;
esac
exit 64
EOF
  fi
  if [ "$cl" = 1 ]; then
    printf '# Helix Constitution TEST FIXTURE COPILOT.md\n' >"$w/COPILOT.md"
    printf '# the carriers this constitution declares\nCLAUDE.md\nCOPILOT.md   # extra agent\n../evil.md\nsub/x.md\n' >"$w/agent_carriers.list"
  fi
  cat >"$w/helix-deps.yaml" <<EOF
schema_version: 1
deps:
  - name: nest_a
    ssh_url: git@example.invalid:o/nest_a.git
    ref: main
    why: "fixture own-org dependency"
    layout: grouped
  - name: nest_b
    ssh_url: git@example.invalid:o/nest_b.git
    ref: main
    why: "fixture own-org dependency"
    layout: grouped
  - name: nest_tp
    ssh_url: git@example.invalid:o/nest_tp.git
    ref: main
    why: "fixture third-party dependency"
    layout: grouped
    third_party: true
    licence: MIT
EOF
  git -C "$w" -c protocol.file.allow=always submodule add -q "file://$SB/nest_a.git" submodules/nest_a >/dev/null 2>&1 || return 1
  git -C "$w" -c protocol.file.allow=always submodule add -q "file://$SB/nest_b.git" submodules/nest_b >/dev/null 2>&1 || return 1
  git -C "$w" -c protocol.file.allow=always submodule add -q "file://$SB/nest_tp.git" submodules/nest_tp >/dev/null 2>&1 || return 1
  if [ "$bn" = 1 ]; then git -C "$w" config -f .gitmodules submodule.submodules/nest_a.url "file://$SB/does-not-exist-nest.git"; fi
  git -C "$w" add -A && git -C "$w" commit -q -m "fixture constitution" || return 1
  git clone -q --bare "$w" "$b" || return 1
  git -C "$w" remote add origin "$b" 2>/dev/null; git -C "$w" fetch -q origin 2>/dev/null; git -C "$w" branch -q -u origin/main 2>/dev/null || true
}
tag_up() { git -C "$SB/$1.git" tag -f "$2" main >/dev/null 2>&1; }   # tag the current main of a fixture upstream
advance_up() { # NAME — one more commit on main of the fixture upstream
  local w="$SB/$1.work"
  printf 'advance\n' >>"$w/Constitution.md"; git -C "$w" commit -q -am "advance" && git -C "$w" push -q "$SB/$1.git" HEAD:main
}
UP_F="$SB/up_full.git"; mk_upstream up_full update_sh update_const || { echo "fixture build failed"; exit 2; }
mk_upstream up_uc update_const || exit 2
mk_upstream up_none || exit 2
mk_upstream up_ng nogemini || exit 2
mk_upstream up_us update_sh || exit 2
mk_upstream up_tag update_const || exit 2; tag_up up_tag helixconstitution-v1
mk_upstream up_safe update_const safe || exit 2
mk_upstream up_list carrierlist || exit 2
mk_upstream up_badnest badnest || exit 2
mk_upstream up_ver verifier || exit 2
mk_upstream up_dev update_const || exit 2
{ w="$SB/up_dev.work"; git -C "$w" checkout -q -b dev && printf 'dev\n' >"$w/DEV" && git -C "$w" add DEV && git -C "$w" commit -q -m dev && git -C "$w" push -q "$SB/up_dev.git" dev && git -C "$w" checkout -q main; } || { echo "dev branch fixture failed"; exit 2; }
# the REAL update.sh (read-only copy): HELIX_REAL_UPDATE_SH, else the repository's own, else the branch under review
REAL_UPDATE_SH="${HELIX_REAL_UPDATE_SH:-}"
[ -n "$REAL_UPDATE_SH" ] || { [ -f "$REPO/scripts/update.sh" ] && REAL_UPDATE_SH="$REPO/scripts/update.sh"; }
[ -n "$REAL_UPDATE_SH" ] || { [ -f "$HOME/.cache/claude-tmp/wt-update/scripts/update.sh" ] && REAL_UPDATE_SH="$HOME/.cache/claude-tmp/wt-update/scripts/update.sh"; }
# snapshot once: the source may be a live worktree that another process edits while the suite runs
if [ -n "$REAL_UPDATE_SH" ] && [ -f "$REAL_UPDATE_SH" ]; then cp -- "$REAL_UPDATE_SH" "$SB/real_update.sh.snapshot" && REAL_UPDATE_SH="$SB/real_update.sh.snapshot"; fi
if [ -n "$REAL_UPDATE_SH" ] && [ -f "$REAL_UPDATE_SH" ]; then mk_upstream up_real realupd || exit 2; else REAL_UPDATE_SH=""; fi

# shims: LABELLED TEST FIXTURE codegraph / lumen
mk_shims() {
  cat >"$BIN/codegraph" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE codegraph shim: records cwd + args, creates .codegraph on init, rc from FAKE_CODEGRAPH_RC
printf 'codegraph %s (cwd=%s)\n' "$*" "$(basename "$PWD")" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
[ "$1" = init ] && mkdir -p .codegraph
exit "${FAKE_CODEGRAPH_RC:-0}"
EOF
  cat >"$BIN/lumen" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE lumen shim: records cwd + args, rc from FAKE_LUMEN_RC
printf 'lumen %s (cwd=%s)\n' "$*" "$(basename "$PWD")" >>"${HELIX_FIXTURE_LOG:-/dev/null}"
exit "${FAKE_LUMEN_RC:-0}"
EOF
  chmod +x "$BIN/codegraph" "$BIN/lumen"
}
# TEST FIXTURE mv shim: a pass-through that, with HELIX_FIXTURE_MV_CLOBBER=1, empties the file it just moved (a hook or another
# process rewriting a carrier after setup wrote it); proves the verification step really re-reads the carriers
cat >"$BIN/mv" <<'EOF'
#!/bin/sh
if [ "${HELIX_FIXTURE_MV_CLOBBER:-0}" != 1 ]; then exec /bin/mv "$@"; fi
/bin/mv "$@" || exit $?
for a in "$@"; do :; done
: >"$a"
EOF
chmod +x "$BIN/mv"
rm_shims() { rm -f -- "${BIN:?}/codegraph" "${BIN:?}/lumen"; }

# run_setup PROJECT ARGS... — the curl-pipe form: the script text on stdin of `bash -s --`, cwd = PROJECT
run_setup() {
  local p="$1"; shift
  OUT="$( cd "$p" && PATH="$SAFE_PATH" bash -s -- "$@" <"$SETUP" 2>&1 )"; RC=$?
}
run_setup_in() { # DIR ARGS... — same, cwd = DIR (a subdirectory)
  local d="$1"; shift
  OUT="$( cd "$d" && PATH="$SAFE_PATH" bash -s -- "$@" <"$SETUP" 2>&1 )"; RC=$?
}
NP_N=0
newp() { NP_N=$((NP_N + 1)); NEWP="$SB/proj$NP_N"; new_project "$NEWP" >/dev/null 2>&1; }
logc() { grep -c -- "$1" "$LOG" 2>/dev/null || true; }
has() { grep -qF -- "$1" <<<"$OUT"; }   # here-string, not a pipe: grep -q exiting early would SIGPIPE printf under pipefail
CARRIERS="CLAUDE.md AGENTS.md QWEN.md GEMINI.md"

# ── tests ───────────────────────────────────────────────────────────────
t01_fresh_install() {
  echo "t01 fresh project install"
  local p; newp; p="$NEWP"; : >"$LOG"; local head0; head0="$(git -C "$p" rev-parse HEAD)"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t01 exit 0" 0 "$RC"; has "SETUP VERDICT: OK" && ok "t01 verdict OK" || { nok "t01 verdict OK ($OUT)"; }
  check "t01 submodule checked out" test -f "$p/submodules/constitution/Constitution.md"
  check "t01 .gitmodules written" grep -q 'submodules/constitution' "$p/.gitmodules"
  eq "t01 gitlink in the index" 1 "$(git -C "$p" ls-files -s -- submodules/constitution | grep -c '^160000')"
  local f; for f in $CARRIERS; do
    check "t01 $f created" test -f "$p/$f"
    check "t01 $f has the inheritance heading" grep -qx "## INHERITED FROM submodules/constitution/$f" "$p/$f"
  done
  check "t01 CLAUDE.md has the @import line" grep -qx '@submodules/constitution/CLAUDE.md' "$p/CLAUDE.md"
  check "t01 AGENTS.md has the pointer line" grep -qxF '> Base agent rules: submodules/constitution/AGENTS.md' "$p/AGENTS.md"
  check "t01 nested own-org a initialised" test -e "$p/submodules/constitution/submodules/nest_a/.git"
  check "t01 nested own-org b initialised" test -e "$p/submodules/constitution/submodules/nest_b/.git"
  check "t01 third-party nested NOT initialised" test ! -e "$p/submodules/constitution/submodules/nest_tp/.git"
  eq "t01 hook installer called once with --project-root" 1 "$(grep -c "^hooks-setup --project-root $p\$" "$LOG")"
  eq "t01 nothing committed (HEAD unchanged)" "$head0" "$(git -C "$p" rev-parse HEAD)"
  eq "t01 no push possible/needed: project has no remote" "" "$(git -C "$p" remote)"
}
t02_idempotent() {
  echo "t02 idempotent second run"
  local p; newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index; local rc1=$RC
  local s1; s1="$(project_state "$p")"; local c1; c1="$(cat "$p"/CLAUDE.md "$p"/AGENTS.md "$p"/QWEN.md "$p"/GEMINI.md | sha256sum)"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t02 first run ok" 0 "$rc1"; eq "t02 second run exit 0" 0 "$RC"
  eq "t02 project state unchanged by the second run" "$s1" "$(project_state "$p")"
  eq "t02 carrier bytes unchanged" "$c1" "$(cat "$p"/CLAUDE.md "$p"/AGENTS.md "$p"/QWEN.md "$p"/GEMINI.md | sha256sum)"
  has "unchanged" && ok "t02 second run reports unchanged" || nok "t02 second run reports unchanged"
}
t03_uptodate_no_update() {
  echo "t03 already installed and up to date: no update step"
  local p; newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index; : >"$LOG"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t03 exit 0" 0 "$RC"; eq "t03 update.sh not called" 0 "$(logc '^update\.sh')"; eq "t03 update_constitution.sh not called" 0 "$(logc '^update_constitution\.sh')"
  has "up to date" && ok "t03 says up to date" || nok "t03 says up to date"
}
t04_behind_update_paths() {
  echo "t04 behind latest: update seam, variants (fixtures mirror the flags of the real scripts)"
  local v p tip
  for v in up_full up_uc up_none up_us; do
    newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/$v.git" --no-index; : >"$LOG"
    advance_up "$v"; tip="$(git -C "$SB/$v.git" rev-parse main)"
    run_setup "$p" --repo-url "$SB/$v.git" --no-index
    eq "t04 $v exit 0" 0 "$RC"
    eq "t04 $v checkout moved to the upstream tip" "$tip" "$(git -C "$p/submodules/constitution" rev-parse HEAD)"
    has "updated to" && ok "t04 $v reports the update" || nok "t04 $v reports the update"
    case "$v" in
      up_full) eq "t04 $v used update.sh with the REAL flags" 1 "$(logc '^update\.sh --root .*--no-init --no-hook')"; eq "t04 $v did not need update_constitution.sh" 0 "$(logc '^update_constitution\.sh')" ;;
      up_us)   eq "t04 $v used update.sh with the REAL flags" 1 "$(logc '^update\.sh --root .*--no-init --no-hook')" ;;
      up_uc)   eq "t04 $v fell back to update_constitution.sh with the EXPLICIT target" 1 "$(grep -c "^update_constitution\.sh --project-root .* --ref $tip\$" "$LOG")" ;;
      up_none) eq "t04 $v used the built-in fast-forward (no script called)" 0 "$(( $(logc '^update') ))" ;;
    esac
    eq "t04 $v gitlink staged at the new tip" "$tip" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  done
  # update.sh exit 2 (rejects the arguments) falls through to update_constitution.sh
  newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index; advance_up up_full; : >"$LOG"
  HELIX_FIXTURE_UPDATE_RC=2 run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t04 update.sh exit 2 falls back to update_constitution.sh" 1 "$(logc '^update_constitution\.sh')"
  # a script whose --help does not list the flags setup uses (old interface) is never called with them
  newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index; advance_up up_full; : >"$LOG"
  HELIX_FIXTURE_USAGE=old run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t04 old-interface update.sh: not called with --root" 0 "$(logc '^update\.sh --root')"; eq "t04 old-interface update.sh: fallback used" 1 "$(logc '^update_constitution\.sh')"
  eq "t04 old-interface update.sh: exit 0" 0 "$RC"
  # --force-update runs the seam even when up to date
  newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_full.git" --no-index; : >"$LOG"
  run_setup "$p" --repo-url "$SB/up_full.git" --no-index --force-update
  eq "t04 --force-update calls update.sh" 1 "$(logc '^update\.sh --root')"
  # a failing update is a blocked exit, no indexing
  newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_full.git" --no-index; advance_up up_full; mk_shims; : >"$LOG"
  HELIX_FIXTURE_UPDATE_RC=1 FAKE_X=1 run_setup "$p" --repo-url "$SB/up_full.git"
  eq "t04 failed update: exit 3" 3 "$RC"; eq "t04 failed update: no indexing" 0 "$(logc '^codegraph\|^lumen')"; rm_shims
}
t05_missing_files_only_existing_parents() {
  echo "t05 only parent files that exist are linked"
  local p; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_ng.git" --no-index
  eq "t05 exit 0" 0 "$RC"; check "t05 CLAUDE.md created" test -f "$p/CLAUDE.md"; check "t05 QWEN.md created" test -f "$p/QWEN.md"
  check "t05 GEMINI.md NOT created (no parent in the constitution)" test ! -e "$p/GEMINI.md"
}
t06_prepend_preserves() {
  echo "t06 existing carrier without inheritance: block at the TOP, content kept byte for byte"
  local p; newp; p="$NEWP"
  printf '# My rules\n\nline two\nno trailing newline' >"$p/CLAUDE.md"
  printf '# agents\r\nwindows line\r\n' >"$p/AGENTS.md"
  : >"$p/QWEN.md"
  local sum_c sum_a; sum_c="$(sha256sum <"$p/CLAUDE.md")"; sum_a="$(sha256sum <"$p/AGENTS.md")"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t06 exit 0" 0 "$RC"
  eq "t06 CLAUDE.md first line is the block marker" '<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->' "$(head -n1 "$p/CLAUDE.md")"
  local n; n="$(grep -n -m1 '^<!-- END helix-constitution-inheritance -->$' "$p/CLAUDE.md" | cut -d: -f1)"
  # block = lines 1..n plus one blank line
  eq "t06 CLAUDE.md original content intact below the block" "$sum_c" "$(tail -n +$((n + 2)) "$p/CLAUDE.md" | sha256sum)"
  n="$(grep -n -m1 '^<!-- END helix-constitution-inheritance -->$' "$p/AGENTS.md" | cut -d: -f1)"
  eq "t06 AGENTS.md (CRLF) original content intact below the block" "$sum_a" "$(tail -n +$((n + 2)) "$p/AGENTS.md" | sha256sum)"
  check "t06 empty QWEN.md got the block" grep -qx '## INHERITED FROM submodules/constitution/QWEN.md' "$p/QWEN.md"
  check "t06 content before the block does not exist (block is the first line)" test "$(head -c 4 "$p/AGENTS.md")" = '<!--'
}
t07_existing_inheritance_untouched() {
  echo "t07 existing inheritance (the installer's block WITH its resolving pointer, a resolving @pointer): file untouched; a bare heading is not inheritance"
  local p; newp; p="$NEWP"
  printf '# Proj\n\n## INHERITED FROM constitution/CLAUDE.md\n\nAll rules apply.\n' >"$p/CLAUDE.md"
  printf '# Agents\nsome text\n@submodules/constitution/AGENTS.md\n' >"$p/AGENTS.md"
  printf 'This file extends submodules/constitution/QWEN.md unconditionally.\n' >"$p/QWEN.md"
  printf '<!-- BEGIN helix-constitution-inheritance (written by install_constitution.sh; keep this block) -->\n## INHERITED FROM submodules/constitution/GEMINI.md\n\n@submodules/constitution/GEMINI.md\n<!-- END helix-constitution-inheritance -->\n' >"$p/GEMINI.md"
  local s0 c0; s0="$(cat "$p"/AGENTS.md "$p"/GEMINI.md | sha256sum)"; c0="$(cat "$p"/CLAUDE.md "$p"/QWEN.md | sha256sum)"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t07 exit 0" 0 "$RC"
  eq "t07 the @pointer file and the installer-block file are byte-identical" "$s0" "$(cat "$p"/AGENTS.md "$p"/GEMINI.md | sha256sum)"
  # review round 3 F3: a heading alone and a free-text sentence are NOT inheritance (they got the block; their text is kept below it)
  check "t07 a heading-only file got the block" grep -q 'BEGIN helix-constitution-inheritance (written by setup.sh' "$p/CLAUDE.md"
  check "t07 a free-text file got the block" grep -q 'BEGIN helix-constitution-inheritance (written by setup.sh' "$p/QWEN.md"
  check "t07 their original text is kept" grep -q 'This file extends submodules/constitution/QWEN.md unconditionally.' "$p/QWEN.md"
  [ -n "$c0" ] || nok "t07 fixture"
  # a file that merely MENTIONS the parent is not an inheritance
  local q; newp; q="$NEWP"; printf 'see constitution/CLAUDE.md for history\n' >"$q/CLAUDE.md"
  run_setup "$q" --repo-url "$UP_F" --no-index
  check "t07 a bare mention does not count: block added" grep -qx '## INHERITED FROM submodules/constitution/CLAUDE.md' "$q/CLAUDE.md"
}
t08_nongit() {
  echo "t08 not a git repository"
  local d="$SB/plain"; mkdir -p "$d"; printf 'x\n' >"$d/keep.txt"; local s0; s0="$(tree_fingerprint "$d")"
  run_setup "$d" --repo-url "$UP_F" --no-index
  eq "t08 refused with exit 3" 3 "$RC"; eq "t08 nothing changed" "$s0" "$(tree_fingerprint "$d")"; has "--init-git" && ok "t08 message names --init-git" || nok "t08 message names --init-git"
  run_setup "$d" --repo-url "$UP_F" --no-index --init-git
  eq "t08 --init-git: exit 0" 0 "$RC"; check "t08 --init-git: repository created" test -d "$d/.git"; check "t08 --init-git: submodule added" test -f "$d/submodules/constitution/Constitution.md"
}
t09_pipe_and_subdir() {
  echo "t09 curl-pipe style from a subdirectory; --dir"
  local p; newp; p="$NEWP"; mkdir -p "$p/a/b"
  run_setup_in "$p/a/b" --repo-url "$UP_F" --no-index
  eq "t09 exit 0 from a subdirectory" 0 "$RC"; check "t09 installed at the git root, not the subdirectory" test -f "$p/submodules/constitution/Constitution.md"
  check "t09 no stray files in the subdirectory" test -z "$(ls -A "$p/a/b")"
  local q; newp; q="$NEWP"; ( cd "$SB" && PATH="$SAFE_PATH" bash "$SETUP" --bootstrap --dir "$q" --repo-url "$UP_F" --no-index >/dev/null 2>&1 ); eq "t09 --dir works from elsewhere (file form)" 0 "$?"
  check "t09 --dir target installed" test -f "$q/submodules/constitution/Constitution.md"
}
t10_truncation() {
  echo "t10 truncated download executes nothing"
  local p; newp; p="$NEWP"; local s0; s0="$(project_state "$p")"
  local endline; endline="$(grep -n '^  exit "\$hs_rc"$' "$SETUP" | head -1 | cut -d: -f1)"; endline=$((endline + 1))   # the closing `fi`
  local total_ok=1 cuts=0 n bad=0 f="$SB/trunc.sh"
  # every 25th line boundary before the end of the dispatch, plus byte-level cuts and the two lines around it
  for n in $(seq 5 25 "$endline") $((endline - 4)) $((endline - 3)) $((endline - 2)) $((endline - 1)); do
    head -n "$n" "$SETUP" >"$f"; cuts=$((cuts + 1))
    (cd "$p" && PATH="$SAFE_PATH" bash -s -- --repo-url "$UP_F" --no-index <"$f" >/dev/null 2>&1)
    [ "$(project_state "$p")" = "$s0" ] || { bad=$((bad + 1)); echo "    changed after a $n-line cut"; }
  done
  local size; size="$(head -n "$((endline - 1))" "$SETUP" | wc -c)"
  for n in 1000 5000 20000 $((size / 2)) $((size - 40)) $((size - 3)) $((size - 1)); do
    head -c "$n" "$SETUP" >"$f"; cuts=$((cuts + 1))
    (cd "$p" && PATH="$SAFE_PATH" bash -s -- --repo-url "$UP_F" --no-index <"$f" >/dev/null 2>&1)
    [ "$(project_state "$p")" = "$s0" ] || { bad=$((bad + 1)); echo "    changed after a $n-byte cut"; }
  done
  eq "t10 $cuts cut points: project never changed" 0 "$bad"
  [ "$cuts" -ge 15 ] && ok "t10 enough cut points exercised ($cuts)" || nok "t10 only $cuts cut points"
  check "t10 a cut to the middle of the dispatch fails to parse (control: the cut script is invalid)" bash -c '! bash -n "$1" 2>/dev/null' _ "$f"
  # the complete script, for contrast, does change the project (control for the assertion above)
  run_setup "$p" --repo-url "$UP_F" --no-index; check "t10 control: the whole script does change the project" test "$(project_state "$p")" != "$s0"
}
t11_indexing() {
  echo "t11 codegraph (through the writer entry) / lumen"
  local UPS="$SB/up_safe.git" p; newp; p="$NEWP"; rm_shims; : >"$LOG"
  run_setup "$p" --repo-url "$UPS"
  eq "t11 tools absent: exit 0" 0 "$RC"; has "codegraph is not installed" && ok "t11 absent codegraph skipped with a message" || nok "t11 absent codegraph message"
  has "lumen is not installed" && ok "t11 absent lumen skipped with a message" || nok "t11 absent lumen message"
  eq "t11 no indexing calls recorded" 0 "$(logc '^codegraph\|^lumen')"
  mk_shims; : >"$LOG"; local q; newp; q="$NEWP"
  run_setup "$q" --repo-url "$UPS"
  eq "t11 present: exit 0" 0 "$RC"
  local calls; calls="$(grep -E '^(codegraph|lumen)' "$LOG" | sed -E 's/\(cwd=[^)]*\)/(cwd=P)/; s#--project [^ ]*#--project P#')"
  # the writer's own usage is read FIRST (its --wait support is probed, t62), then the run, then lumen
  eq "t11 call order: usage probe, then the WRITER ENTRY (init), then lumen; no stock codegraph call" $'codegraph_safe --help (cwd=P)\ncodegraph_safe --project P --wait init (cwd=P)\nlumen index . (cwd=P)' "$calls"
  eq "t11 stock codegraph (init/sync .) is never run by setup" 0 "$(grep -c '^codegraph \(init\|sync\)' "$LOG")"
  grep -E '^(codegraph|lumen)' "$LOG" | grep -q "cwd=$(basename "$q")" && ok "t11 run in the project root" || nok "t11 run in the project root"
  : >"$LOG"; run_setup "$q" --repo-url "$UPS"
  eq "t11 second run: sync because .codegraph exists" $'codegraph_safe --help (cwd=P)\ncodegraph_safe --project P --wait sync (cwd=P)\nlumen index . (cwd=P)' "$(grep -E '^(codegraph|lumen)' "$LOG" | sed -E 's/\(cwd=[^)]*\)/(cwd=P)/; s#--project [^ ]*#--project P#')"
  local r; newp; r="$NEWP"; : >"$LOG"
  FAKE_SAFE_RC=1 run_setup "$r" --repo-url "$UPS"
  eq "t11 failing writer: still exit 0" 0 "$RC"; has "failed (writer entry exit 1" && ok "t11 failure reported as a warning" || nok "t11 failure warning"
  eq "t11 failing writer: lumen still ran" 1 "$(logc '^lumen index')"
  has "OK-WITH-WARNINGS" && ok "t11 verdict shows the warning" || nok "t11 verdict shows the warning ($(printf %s "$OUT" | grep -E "verdict|warning|codegraph" | tr "\n" "|"))"
  local s; newp; s="$NEWP"; : >"$LOG"
  FAKE_LUMEN_RC=3 run_setup "$s" --repo-url "$UPS"; eq "t11 failing lumen: exit 0" 0 "$RC"; has "lumen index failed (exit 3)" && ok "t11 lumen failure reported" || nok "t11 lumen failure reported"
  local t; newp; t="$NEWP"; : >"$LOG"; run_setup "$t" --repo-url "$UPS" --no-index
  eq "t11 --no-index: no calls" 0 "$(logc '^codegraph\|^lumen')"
  # a constitution WITHOUT the writer entry: stock codegraph is NOT used as a fallback
  local u; newp; u="$NEWP"; : >"$LOG"; run_setup "$u" --repo-url "$UP_F"
  eq "t11 no writer entry: exit 0" 0 "$RC"; eq "t11 no writer entry: stock codegraph not run" 0 "$(logc '^codegraph')"
  has "no scripts/codegraph/codegraph_safe.sh" && ok "t11 no writer entry: said why" || nok "t11 no writer entry: said why"
  rm_shims
}
t12_no_index_on_failed_verification() {
  echo "t12 verification failure: no indexing"
  mk_shims; : >"$LOG"; local p; newp; p="$NEWP"
  HELIX_FIXTURE_HOOK_FAIL=1 run_setup "$p" --repo-url "$UP_F"
  eq "t12 exit 5" 5 "$RC"; has "SETUP VERDICT: FAILED" && ok "t12 verdict FAILED" || nok "t12 verdict FAILED"
  eq "t12 codegraph not called" 0 "$(logc '^codegraph')"; eq "t12 lumen not called" 0 "$(logc '^lumen')"
  has "skipped: verification failed" && ok "t12 says why indexing was skipped" || nok "t12 skip reason"
  # the printed text must not contradict itself: a failed installer next to an unqualified "hooks match" tick
  has "installed hooks match the constitution (setup.sh --check-only)" && nok "t12 the old unqualified wording is back" || ok "t12 no unqualified 'installed hooks match' line"
  has "installed hook files match the constitution's sources (setup.sh --check-only); this does not say the installer's own gates passed" && ok "t12 the check-only line says what it does and does not prove" || nok "t12 qualified check-only line"
  rm_shims
}
t13_dry_run() {
  echo "t13 dry-run changes nothing"
  mk_shims; : >"$LOG"; local p; newp; p="$NEWP"; local s0; s0="$(project_state "$p")"
  run_setup "$p" --repo-url "$UP_F" --dry-run
  eq "t13 fresh: exit 0" 0 "$RC"; eq "t13 fresh: project state unchanged" "$s0" "$(project_state "$p")"; eq "t13 fresh: git dir unchanged (no .gitmodules/modules)" 0 "$(ls "$p/.git" | grep -c '^modules$')"
  run_setup "$p" --repo-url "$UP_F" --no-index; advance_up up_full
  local s1; s1="$(project_state "$p")"; printf 'tail\n' >>"$p/CLAUDE.md"; sed -i '1,/^<!-- END/d' "$p/CLAUDE.md"; s1="$(project_state "$p")"
  : >"$LOG"; run_setup "$p" --repo-url "$UP_F" --dry-run
  eq "t13 installed: exit 0" 0 "$RC"; eq "t13 installed: project state unchanged (carrier would be amended, is not)" "$s1" "$(project_state "$p")"
  eq "t13 installed: no update script called" 0 "$(logc '^update')"; eq "t13 no indexing" 0 "$(logc '^codegraph\|^lumen')"
  has "DRY RUN" && ok "t13 output says DRY RUN" || nok "t13 DRY RUN banner"
  rm_shims
}
t14_no_secrets() {
  echo "t14 no secrets printed"
  local p; newp; p="$NEWP"
  GITHUB_TOKEN=ghp_SECRETSECRETSECRET123 ANTHROPIC_API_KEY=sk-SECRETSECRET456 OPENAI_API_KEY=sk-SECRETSECRET789 \
    run_setup "$p" --repo-url "$UP_F" --no-index
  printf '%s' "$OUT" | grep -q 'SECRETSECRET' && nok "t14 env secret printed" || ok "t14 env secrets not printed"
  local q; newp; q="$NEWP"
  run_setup "$q" --repo-url "https://user:hunter2PASSWORD@example.invalid/x.git" --no-index
  eq "t14 password URL refused (exit 2)" 2 "$RC"; printf '%s' "$OUT" | grep -q 'hunter2PASSWORD' && nok "t14 URL password printed" || ok "t14 URL password not printed"
  run_setup "$q" --repo-url "https://user:tok@example.invalid/x.git?token=QSECRET99" --no-index
  printf '%s' "$OUT" | grep -q 'QSECRET99' && nok "t14 query token printed" || ok "t14 query token not printed"
  check "t14 the script never reads or echoes credential variables" bash -c '! grep -nE "TOKEN|API_KEY|PASSWORD" "$1" | grep -vE "^[0-9]+:[[:space:]]*#|password|PASSWORD" | grep -q .' _ "$SETUP"
}
norm() { sed -E "s#$SB#SB#g; s#det[0-9]/proj#PROJ#g; s#proj[0-9]+#PROJ#g; s#\\b[0-9a-f]{7,40}\\b#SHA#g; s#helix-install-test\\.[A-Za-z0-9]+#TMP#g; s#\\.[A-Za-z.]+\\.helix\\.[A-Za-z0-9]+#TMPF#g"; }
t15_determinism() {
  echo "t15 determinism: three identical runs"
  local i out0="" cur
  for i in 1 2 3; do
    local p="$SB/det$i/proj"; mkdir -p "$SB/det$i"; new_project "$p" >/dev/null 2>&1
    run_setup "$p" --repo-url "$UP_F" --no-index; cur="$(printf '%s\nRC=%s\n' "$OUT" "$RC" | norm)"
    [ -z "$out0" ] && out0="$cur"
    [ "$cur" = "$out0" ] && ok "t15 run $i output identical to run 1 (normalised)" || { nok "t15 run $i differs"; diff <(printf '%s' "$out0") <(printf '%s' "$cur") | head -5; }
  done
}
t16_mirrors_offline() {
  echo "t16 mirror fallback and offline"
  local p; newp; p="$NEWP"
  run_setup "$p" --repo-url "$SB/does-not-exist.git" --repo-url "$UP_F" --no-index
  eq "t16 second URL used: exit 0" 0 "$RC"; has "not reachable" && ok "t16 unreachable first URL reported" || nok "t16 unreachable reported"
  check "t16 installed from the second URL" test -f "$p/submodules/constitution/Constitution.md"
  local q; newp; q="$NEWP"; run_setup "$q" --repo-url "$SB/nope1.git" --repo-url "$SB/nope2.git" --no-index
  eq "t16 no URL answers: exit 1" 1 "$RC"; eq "t16 nothing created" 0 "$(ls -A "$q" | grep -c -v '^README.md$\|^\.git$')"
  # offline with an existing install: break the remote, setup must only verify
  git -C "$p/submodules/constitution" remote set-url origin "$SB/gone.git"
  : >"$LOG"; run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t16 offline + installed: exit 0 (verify only)" 0 "$RC"; has "OFFLINE" && ok "t16 offline is reported" || nok "t16 offline reported"
  eq "t16 offline: no update attempted" 0 "$(logc '^update')"
}
t17_refuse_constitution_repo() {
  echo "t17 refuses to run inside the constitution repository itself"
  local d="$SB/constclone"; git clone -q "$UP_F" "$d" 2>/dev/null; local s0; s0="$(project_state "$d")"
  run_setup "$d" --no-index; eq "t17 exit 3" 3 "$RC"; eq "t17 nothing changed" "$s0" "$(project_state "$d")"
}
t18_modes() {
  echo "t18 mode selection"
  # a file inside a constitution checkout is hook mode: legacy help text, no bootstrap banner
  local out; out="$(cd "$SB" && bash "$SETUP" --help 2>&1)"
  printf '%s' "$out" | grep -q 'BOOTSTRAP MODE' && ok "t18 legacy --help documents both modes" || nok "t18 legacy --help documents both modes"
  out="$(cd "$SB" && bash "$SETUP" --bootstrap --help 2>&1)"
  printf '%s' "$out" | grep -q 'Exit codes: 0 ok' && ok "t18 --bootstrap --help prints the bootstrap help" || nok "t18 --bootstrap --help"
  out="$(cd "$SB" && bash "$SETUP" --bogus-flag 2>&1)"; local rc=$?
  eq "t18 hook mode: unknown flag exit 2 (legacy behaviour kept)" 2 "$rc"
  out="$(cd "$SB" && PATH="$SAFE_PATH" HELIX_SETUP_INTERNAL_MODE=bootstrap bash "$SETUP" --bogus-flag 2>&1)"; rc=$?
  eq "t18 bootstrap: unknown flag exit 2" 2 "$rc"
  # a copy outside any constitution checkout is bootstrap mode
  cp "$SETUP" "$SB/lonely_setup.sh"; out="$(cd "$SB" && bash "$SB/lonely_setup.sh" --help 2>&1)"
  printf '%s' "$out" | grep -q 'Exit codes: 0 ok' && ok "t18 a downloaded copy defaults to bootstrap mode" || nok "t18 downloaded copy mode"
  out="$(cd "$SB" && bash "$SETUP" --version 2>&1)"; printf '%s' "$out" | grep -q 'bootstrap' && nok "t18 hook mode does not know --version (legacy rejects it)" || ok "t18 --version belongs to bootstrap only"
  # the entry refuses to run without its sentinel
  sed -n '1,/^# Dispatch\./p' "$SETUP" | sed '$d' >"$SB/defs_only.sh"
  out="$(bash -c '. "$1"; hs_main || echo rc=$?' _ "$SB/defs_only.sh" 2>&1)"
  printf '%s' "$out" | grep -q 'rc=64' && ok "t18 hs_main without the sentinel returns 64 and does nothing" || nok "t18 sentinel ($out)"
}
t19_existing_other_path() {
  echo "t19 constitution already installed at the legacy path"
  local p; newp; p="$NEWP"; git -C "$p" -c protocol.file.allow=always submodule add -q "file://$UP_F" constitution >/dev/null 2>&1
  git -C "$p" commit -q -m "add constitution"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t19 exit 0" 0 "$RC"; check "t19 no duplicate submodules/constitution created" test ! -e "$p/submodules/constitution"
  check "t19 carriers point at constitution/" grep -qx '## INHERITED FROM constitution/CLAUDE.md' "$p/CLAUDE.md"
}
t20_install_sh() {
  echo "t20 install.sh forwarder"
  local d="$SB/fwd"; mkdir -p "$d"; cp "$SETUP" "$d/setup.sh"; cp "$INSTALL_SH" "$d/install.sh"
  local out rc
  out="$(cd "$SB" && bash "$d/install.sh" --help 2>&1)"; rc=$?
  eq "t20 local forward: exit 0" 0 "$rc"; printf '%s' "$out" | grep -q 'Exit codes: 0 ok' && ok "t20 forwarded to setup.sh bootstrap help" || nok "t20 local forward"
  local p; newp; p="$NEWP"
  out="$(cd "$p" && PATH="$SAFE_PATH" bash "$d/install.sh" --repo-url "$UP_F" --no-index 2>&1)"; rc=$?
  eq "t20 local forward installs" 0 "$rc"; check "t20 forwarded run installed the submodule" test -f "$p/submodules/constitution/Constitution.md"
  # piped install.sh downloads setup.sh from the base URL (file://)
  local q; newp; q="$NEWP"; mkdir -p "$SB/served"; cp "$SETUP" "$SB/served/setup.sh"
  out="$(cd "$q" && PATH="$SAFE_PATH" HELIX_SETUP_SHA256="$(sha256sum "$SETUP" | cut -d" " -f1)" HELIX_SETUP_BASE_URL="file://$SB/served" bash -s -- --repo-url "$UP_F" --no-index <"$INSTALL_SH" 2>&1)"; rc=$?
  eq "t20 piped: exit 0" 0 "$rc"; check "t20 piped: installed" test -f "$q/submodules/constitution/Constitution.md"
  # truncated download is rejected and nothing runs
  local r; newp; r="$NEWP"; local s0; s0="$(project_state "$r")"; head -c 6000 "$SETUP" >"$SB/served/setup.sh"
  out="$(cd "$r" && PATH="$SAFE_PATH" HELIX_SETUP_SHA256="$(sha256sum "$SETUP" | cut -d" " -f1)" HELIX_SETUP_BASE_URL="file://$SB/served" bash -s -- --repo-url "$UP_F" --no-index <"$INSTALL_SH" 2>&1)"; rc=$?
  eq "t20 truncated download: exit 67" 67 "$rc"; eq "t20 truncated download: nothing ran" "$s0" "$(project_state "$r")"
  out="$(cd "$r" && PATH="$SAFE_PATH" HELIX_SETUP_SHA256="$(sha256sum "$SETUP" | cut -d" " -f1)" HELIX_SETUP_BASE_URL="file://$SB/missing" bash -s -- --no-index <"$INSTALL_SH" 2>&1)"; rc=$?
  eq "t20 missing download: exit 67" 67 "$rc"
  # truncation of install.sh itself
  local n bad=0 tot; tot="$(wc -l <"$INSTALL_SH")"
  for n in 10 25 40 $((tot - 6)) $((tot - 4)) $((tot - 2)); do
    head -n "$n" "$INSTALL_SH" >"$SB/inst_cut.sh"; s0="$(project_state "$r")"
    (cd "$r" && PATH="$SAFE_PATH" HELIX_SETUP_SHA256="$(sha256sum "$SETUP" | cut -d" " -f1)" HELIX_SETUP_BASE_URL="file://$SB/fwdsrv" bash -s -- --repo-url "$UP_F" --no-index <"$SB/inst_cut.sh" >/dev/null 2>&1)
    [ "$(project_state "$r")" = "$s0" ] || bad=$((bad + 1))
  done
  eq "t20 truncated install.sh never changes the project" 0 "$bad"
  check "t20 install.sh is executable in git" test "$(git -C "$REPO" ls-files -s scripts/install.sh | cut -c1-6)" = 100755
}
t21_table_parity() {
  echo "t21 mirror table equals the installer's table"
  local a b
  a="$(sed -n '/^hs_upstream_table()/,/^}/p' "$SETUP" | grep -oE "'[a-z-]+\|https[^']*'" | tr -d "'" | sort)"
  b="$(sed -n '/^hi_upstream_table()/,/^}/p' "$INSTALLER" | grep -oE "'[a-z-]+\|[^']*'" | tr -d "'" | awk -F'|' '{print $1"|"$3"|"$4}' | sort)"
  eq "t21 names, https and ssh URLs identical" "$b" "$a"
  [ -n "$a" ] && ok "t21 table not empty" || nok "t21 table empty"
}
_t22_build_upstream() {   # $1 = source tree (a git checkout), $2 = dest bare repo, $3 = "standin" to swap the hook installer
  local tree="$1" up="$2" mode="${3:-}" w="$SB/real/work.$$.$RANDOM"
  # Fixture materialisation, not a RED artifact: this extracts the CURRENT tree
  # to stand up a throwaway upstream repo for t22, so HEAD-at-run-time is
  # exactly what is wanted (no pre-fix artifact is being reconstructed).
  mkdir -p "$w"; git -C "$tree" archive HEAD | tar -x -C "$w" || return 1   # redpin: not-a-red-builder builds an upstream fixture from the current tree
  if [ "$mode" = standin ]; then
    # gate-logic stand-in (§11.4.289): a hook installer that passes; proves setup's own exit path for a green installer
    printf '#!/usr/bin/env bash\nexit 0\n' >"$w/scripts/setup.sh"; chmod +x "$w/scripts/setup.sh"
  fi
  git init -q "$w" && git -C "$w" add -A && git -C "$w" -c user.email=t@t -c user.name=t commit -q -m tree || return 1
  git clone -q --bare "$w" "$up" && git -C "$up" symbolic-ref HEAD refs/heads/master 2>/dev/null; git -C "$up" branch -m main 2>/dev/null; git -C "$up" symbolic-ref HEAD refs/heads/main
}
t22_real_scripts() {
  echo "t22 against the REAL constitution scripts (hooks installer, helix-deps scaffold)"
  local d="$SB/real"; mkdir -p "$d" "$SB/realhome"
  local tree="${HELIX_T22_TREE:-$REPO}"
  _refuse_shallow "$tree" "source repository" || { nok "t22 source repository shallow"; return; }
  _t22_build_upstream "$tree" "$d/up.git" || { nok "t22 build upstream from $tree"; return; }
  local p="$SB/realproj"; new_project "$p" >/dev/null 2>&1
  # The real hook installer wires user-level config (Jev, skills): isolate HOME and switch the wiring off.
  local R_ENV="HOME=$SB/realhome JEV_WIRING=off XDG_CONFIG_HOME=$SB/realhome/.config XDG_DATA_HOME=$SB/realhome/.local/share TYPESAFE_API_KEY= OPENROUTER_API_KEY= LLMCTL_API_KEY="
  real_run() { OUT="$( cd "$p" && env $R_ENV PATH="$SAFE_PATH" bash -s -- "$@" <"$SETUP" 2>&1 )"; RC=$?; }
  real_run --repo-url "$d/up.git" --skip-nested --no-index
  echo "$OUT" | tail -n "${HELIX_T22_TAIL:-25}" | sed 's/^/    | /'
  # T4: the exit must be exactly the one the tree under test warrants. HELIX_T22_EXPECT_RC names it (default 0: a healthy tree; any
  # other exit FAILS the test, there is no "0 or 5" escape).
  # A base tree with failing gates is checked with HELIX_T22_EXPECT_RC=5 and reports the hook installer failure (exit table: 5).
  local want="${HELIX_T22_EXPECT_RC:-0}"
  if [ -n "$want" ]; then
    eq "t22 real run: exit is exactly $want" "$want" "$RC"
    if [ "$want" = 0 ]; then has "SETUP VERDICT: OK" && ok "t22 verdict OK agrees with exit 0" || nok "t22 exit 0 without verdict OK"
    else has "SETUP VERDICT: FAILED" && has "hook installer failed (exit 1)" && ok "t22 exit $want reports the failing hook installer" || nok "t22 exit $want without matching report"
      [ -z "${HELIX_T22_EXPECT_GATE:-}" ] || { has "$HELIX_T22_EXPECT_GATE: FAIL" && ok "t22 the named gate $HELIX_T22_EXPECT_GATE is the failure" || nok "t22 gate $HELIX_T22_EXPECT_GATE not the failure"; }
    fi
  fi
  local rc1="$RC"
  check "t22 helix-deps.yaml created by the real scaffold" test -f "$p/helix-deps.yaml"
  check "t22 real hooks installed (post-merge)" test -f "$p/.git/hooks/post-merge"
  check "t22 real constitution carries CLAUDE.md inheritance" grep -qx '@submodules/constitution/CLAUDE.md' "$p/CLAUDE.md"
  local s1; s1="$(project_state "$p")"; real_run --repo-url "$d/up.git" --skip-nested --no-index
  eq "t22 second real run: same exit as the first" "$rc1" "$RC"; eq "t22 second real run changes nothing" "$s1" "$(project_state "$p")"
}
t22b_standin_hook_installer() {
  echo "t22b real tree + a passing stand-in hook installer (gate-logic): exact exit 0 and verdict OK"
  local d="$SB/real2"; mkdir -p "$d" "$SB/realhome2"; local tree="${HELIX_T22_TREE:-$REPO}"
  _t22_build_upstream "$tree" "$d/up.git" standin || { nok "t22b build upstream"; return; }
  local p="$SB/realproj2"; new_project "$p" >/dev/null 2>&1
  OUT="$( cd "$p" && env HOME="$SB/realhome2" JEV_WIRING=off PATH="$SAFE_PATH" bash -s -- --repo-url "$d/up.git" --skip-nested --no-index <"$SETUP" 2>&1 )"; RC=$?
  eq "t22b exit 0 with a passing hook installer" 0 "$RC"; has "SETUP VERDICT: OK" && ok "t22b verdict OK" || nok "t22b verdict OK"
}

t23_target_ahead_of_tag() {
  echo "t23 S1: the update target is explicit; the result is verified before it is called an update"
  local p tip tag1; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_tag.git" --no-index
  advance_up up_tag; tip="$(git -C "$SB/up_tag.git" rev-parse main)"; tag1="$(git -C "$SB/up_tag.git" rev-parse 'helixconstitution-v1^{commit}')"
  check "t23 control: upstream main is AHEAD of the newest release tag" test "$tip" != "$tag1"
  : >"$LOG"; run_setup "$p" --repo-url "$SB/up_tag.git" --no-index
  eq "t23 exit 0" 0 "$RC"
  eq "t23 checkout is at the measured upstream main tip, not at the newest tag" "$tip" "$(git -C "$p/submodules/constitution" rev-parse HEAD)"
  eq "t23 update_constitution.sh was given the explicit target" 1 "$(grep -c "^update_constitution\.sh .*--ref $tip\$" "$LOG")"
  has "updated to $(git -C "$p/submodules/constitution" rev-parse --short HEAD)" && ok "t23 'updated to <sha>' names the real checkout" || nok "t23 updated line"
  advance_up up_tag; : >"$LOG"; local before; before="$(git -C "$p/submodules/constitution" rev-parse HEAD)"
  HELIX_FIXTURE_UC_NOOP=1 run_setup "$p" --repo-url "$SB/up_tag.git" --no-index
  eq "t23 no-op update script: exit 3 (update did not complete)" 3 "$RC"
  has "NOT reported as updated" && ok "t23 says the target was not reached" || nok "t23 says the target was not reached"
  has "✓ updated to" && nok "t23 false 'updated to' claim" || ok "t23 no false 'updated to' claim"
  eq "t23 checkout unchanged by the no-op script" "$before" "$(git -C "$p/submodules/constitution" rev-parse HEAD)"
  local q; newp; q="$NEWP"; run_setup "$q" --repo-url "$SB/up_us.git" --no-index; advance_up up_us
  HELIX_FIXTURE_UPD_NOOP=1 run_setup "$q" --repo-url "$SB/up_us.git" --no-index
  eq "t23 no-op update.sh: exit 3" 3 "$RC"
}
t24_real_update_sh() {
  echo "t24 S2/T5: setup against a copy of the REAL scripts/update.sh"
  if [ -z "$REAL_UPDATE_SH" ]; then echo "  SKIP t24: no real update.sh found (set HELIX_REAL_UPDATE_SH)"; return; fi
  local p tip; newp; p="$NEWP"; export UPDATE_STATE_DIR="$SB/ustate"
  run_setup "$p" --repo-url "$SB/up_real.git" --no-index; eq "t24 install exit 0" 0 "$RC"
  check "t24 the fixture constitution carries the real update.sh bytes" cmp -s "$REAL_UPDATE_SH" "$p/submodules/constitution/scripts/update.sh"
  advance_up up_real; tip="$(git -C "$SB/up_real.git" rev-parse main)"
  run_setup "$p" --repo-url "$SB/up_real.git" --no-index
  eq "t24 update through the real update.sh: exit 0" 0 "$RC"
  eq "t24 checkout moved to the upstream tip" "$tip" "$(git -C "$p/submodules/constitution" rev-parse HEAD)"
  has "updating with scripts/update.sh --root" && ok "t24 update.sh path taken (documented as rebasing)" || nok "t24 update.sh path taken"
  has "rejected the arguments" && nok "t24 real update.sh rejected our flags" || ok "t24 real update.sh accepted every flag setup passes"
  eq "t24 gitlink staged at the new tip" "$tip" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  local sub="$p/submodules/constitution"
  git -C "$sub" checkout -q --detach origin/main; printf 'local\n' >"$sub/LOCALNOTE"; git -C "$sub" add LOCALNOTE; git -C "$sub" commit -q -m "local commit"
  advance_up up_real; tip="$(git -C "$SB/up_real.git" rev-parse main)"
  run_setup "$p" --repo-url "$SB/up_real.git" --no-index
  has "diverged; not touched" && ok "t24 a diverged checkout (local commit) is left alone with a warning, never rebased or forced" || nok "t24 diverged warning"
  eq "t24 diverged: exit 0 with warnings" 0 "$RC"
  eq "t24 the local commit is still HEAD" "local commit" "$(git -C "$sub" log -1 --format=%s)"
  unset UPDATE_STATE_DIR
}
t25_identity() {
  echo "t25 S3: the constitution is found by identity, never by a URL substring"
  local o="$SB/otherconst.work" p before idx0
  git init -q "$o"; printf 'notes\n' >"$o/notes.txt"; git -C "$o" add -A; git -C "$o" commit -q -m one; git clone -q --bare "$o" "$SB/us-constitution-notes.git"
  newp; p="$NEWP"; git -C "$p" -c protocol.file.allow=always submodule add -q "file://$SB/us-constitution-notes.git" vendor/notes >/dev/null 2>&1; git -C "$p" commit -q -m sub
  printf 'two\n' >>"$o/notes.txt"; git -C "$o" commit -q -am two; git -C "$o" push -q "$SB/us-constitution-notes.git" HEAD:main
  before="$(git -C "$p/vendor/notes" rev-parse HEAD)"; idx0="$(git -C "$p" ls-files -s vendor/notes)"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t25 exit 0" 0 "$RC"; check "t25 the real constitution was installed" test -f "$p/submodules/constitution/Constitution.md"
  eq "t25 the unrelated submodule was not touched (HEAD)" "$before" "$(git -C "$p/vendor/notes" rev-parse HEAD)"
  eq "t25 the unrelated submodule was not touched (index entry)" "$idx0" "$(git -C "$p" ls-files -s vendor/notes)"
  has "vendor/notes" && nok "t25 the unrelated submodule was mentioned" || ok "t25 the unrelated submodule is not mentioned"
  local q; newp; q="$NEWP"; mkdir -p "$q/constitution"; printf '# my own\n' >"$q/constitution/Constitution.md"; printf '# my own claude\n' >"$q/constitution/CLAUDE.md"
  local f0; f0="$(tree_fingerprint "$q/constitution")"
  run_setup "$q" --repo-url "$UP_F" --no-index
  eq "t25 unmarked constitution/ dir: exit 0" 0 "$RC"; check "t25 unmarked dir: real constitution installed at submodules/constitution" test -f "$q/submodules/constitution/Constitution.md"
  eq "t25 unmarked dir untouched" "$f0" "$(tree_fingerprint "$q/constitution")"
  mkdir -p "$SB/hc"; git clone -q --bare "$UP_F" "$SB/hc/HelixConstitution.git"
  local r; newp; r="$NEWP"; git -C "$r" -c protocol.file.allow=always submodule add -q "file://$SB/hc/HelixConstitution.git" vendor/helix >/dev/null 2>&1; git -C "$r" commit -q -m helix
  check "t25 control: vendor/helix is a checked-out constitution before setup runs" test -f "$r/vendor/helix/Constitution.md"
  run_setup "$r" --repo-url "$UP_F" --no-index
  eq "t25 URL last segment HelixConstitution: exit 0" 0 "$RC"; check "t25 no second copy installed" test ! -e "$r/submodules/constitution"
  check "t25 carriers point at vendor/helix" grep -qx '## INHERITED FROM vendor/helix/CLAUDE.md' "$r/CLAUDE.md"
}
t26_url_credentials() {
  echo "t26 S4: URLs with credentials are refused, never written or printed"
  local p u s0 TOK="TOK3NSECRET9"; newp; p="$NEWP"; s0="$(project_state "$p")"
  for u in "https://$TOK@example.invalid/x.git" "git://$TOK@example.invalid/x.git" "https://example.invalid/x.git?token=$TOK" "https://user:$TOK@example.invalid/x.git" "http://$TOK@example.invalid/x.git"; do
    run_setup "$p" --repo-url "$u" --no-index --allow-insecure-url
    eq "t26 refused (exit 2): ${u%%$TOK*}..." 2 "$RC"
    printf '%s' "$OUT" | grep -q "$TOK" && nok "t26 token printed for ${u%%$TOK*}" || ok "t26 token not printed"
    eq "t26 project unchanged" "$s0" "$(project_state "$p")"
  done
  check "t26 no .gitmodules written" test ! -e "$p/.gitmodules"
  check "t26 the token appears nowhere under the project (tree, .git, staged blobs)" bash -c '! grep -rqa "$1" "$2"' _ "$TOK" "$p"
  run_setup "$p" --repo-url "ssh://git@example.invalid/x.git" --no-index
  eq "t26 ssh://git@host is not refused as credentials (unreachable: exit 1)" 1 "$RC"
}
t28_symlinked_carrier() {
  echo "t28 S6: symlinked carriers"
  local p; newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index; eq "t28 install exit 0" 0 "$RC"
  rm -f -- "${p:?}/CLAUDE.md"; ln -s AGENTS.md "$p/CLAUDE.md"; local a0; a0="$(sha256sum <"$p/AGENTS.md")"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t28 link to an inheriting carrier: exit 0 (skipped, honest)" 0 "$RC"
  check "t28 the link is still a link" test -L "$p/CLAUDE.md"; eq "t28 AGENTS.md untouched" "$a0" "$(sha256sum <"$p/AGENTS.md")"
  has "CLAUDE.md: SKIPPED" && ok "t28 reported SKIPPED" || nok "t28 reported SKIPPED"
  has "✓ CLAUDE.md inherits" && nok "t28 false 'CLAUDE.md inherits' claim" || ok "t28 no false 'CLAUDE.md inherits' claim"
  has "✗ CLAUDE.md" && nok "t28 skipped link reported as a failure" || ok "t28 skipped link is not a failure"
  has "OK-WITH-WARNINGS" && ok "t28 verdict OK-WITH-WARNINGS" || nok "t28 verdict OK-WITH-WARNINGS"
  local q; newp; q="$NEWP"; printf '# shared notes\n' >"$q/shared_rules.md"; ln -s shared_rules.md "$q/CLAUDE.md"; local s0; s0="$(sha256sum <"$q/shared_rules.md")"
  run_setup "$q" --repo-url "$UP_F" --no-index
  eq "t28 link to a non-carrier: exit 5 (FAILED)" 5 "$RC"; check "t28 link intact (never replaced by a regular file)" test -L "$q/CLAUDE.md"
  eq "t28 link target not written through" "$s0" "$(sha256sum <"$q/shared_rules.md")"
  has "SETUP VERDICT: FAILED" && ok "t28 verdict FAILED" || nok "t28 verdict FAILED"
  local r; newp; r="$NEWP"; printf '# agents plain\n' >"$r/AGENTS.md"; ln -s AGENTS.md "$r/CLAUDE.md"
  run_setup "$r" --repo-url "$UP_F" --no-index --dry-run
  eq "t28 dry-run with a link: exit 0" 0 "$RC"; check "t28 dry-run: link still a link" test -L "$r/CLAUDE.md"
}
t29_stdin_not_blocking() {
  echo "t29 S7: the bash -c \"\$(curl ...)\" form does not block on a terminal or an open pipe"
  cat >"$SB/stdinprobe.py" <<'EOF'
import os, pty, subprocess, sys, time
script, kind = sys.argv[1], sys.argv[2]
text = open(script).read()
if kind == "pipe": r, w = os.pipe()
else: w, r = pty.openpty()
env = dict(os.environ)
t0 = time.time()
try:
    p = subprocess.run(["bash", "-c", text, "_", "--version"], stdin=r, capture_output=True, text=True, timeout=12, env=env)
    print("rc=%s elapsed=%.1f out=%s" % (p.returncode, time.time() - t0, p.stdout.strip().replace("\n", " ")))
except subprocess.TimeoutExpired:
    print("TIMEOUT elapsed=%.1f" % (time.time() - t0))
os.close(w); os.close(r)
EOF
  local k out el
  for k in pipe pty; do
    out="$(PATH="$SAFE_PATH" python3 -I "$SB/stdinprobe.py" "$SETUP" "$k" 2>&1)"
    printf '%s' "$out" | grep -q '^rc=0 ' && ok "t29 setup.sh via bash -c, stdin=$k: returns ($out)" || nok "t29 setup.sh via bash -c, stdin=$k blocks ($out)"
    el="$(printf '%s' "$out" | sed -n 's/.*elapsed=\([0-9.]*\).*/\1/p')"
    if [ "$k" = pty ]; then
      # a terminal is never read: the answer comes at once (review round 3 RV4: a 2 s drain of the pty must be caught; best of 2 runs)
      local el2; el2="$(PATH="$SAFE_PATH" python3 -I "$SB/stdinprobe.py" "$SETUP" pty 2>&1 | sed -n 's/.*elapsed=\([0-9.]*\).*/\1/p')"
      awk -v a="${el:-99}" -v b="${el2:-99}" 'BEGIN{m=(a<b)?a:b; exit !(m<1.5)}' && ok "t29 stdin=pty returns in under 1.5 s ($el / $el2)" || nok "t29 stdin=pty took too long ($el / $el2)"
    else
      awk -v a="${el:-99}" 'BEGIN{exit !(a<=6)}' && ok "t29 stdin=$k returns within 6 s" || nok "t29 stdin=$k took too long ($out)"
    fi
  done
  mkdir -p "$SB/served2"; cp "$SETUP" "$SB/served2/setup.sh"
  for k in pipe pty; do
    out="$(HELIX_SETUP_SHA256="$(sha256sum "$SETUP" | cut -d" " -f1)" HELIX_SETUP_BASE_URL="file://$SB/served2" PATH="$SAFE_PATH" python3 -I "$SB/stdinprobe.py" "$INSTALL_SH" "$k" 2>&1)"
    printf '%s' "$out" | grep -q '^rc=0 ' && ok "t29 install.sh via bash -c, stdin=$k: returns ($out)" || nok "t29 install.sh via bash -c, stdin=$k blocks ($out)"
  done
}
t30_staging() {
  echo "t30 S8: only files setup wrote are staged, never unrelated edits"
  local p; newp; p="$NEWP"; printf '# rules v1\n' >"$p/CLAUDE.md"; printf 'agents v1\n' >"$p/AGENTS.md"; git -C "$p" add CLAUDE.md AGENTS.md; git -C "$p" commit -q -m v1
  printf 'WIP unrelated edit\n' >>"$p/CLAUDE.md"; printf 'junk\n' >"$p/untracked.txt"; printf 'dirty readme\n' >>"$p/README.md"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t30 exit 0" 0 "$RC"
  eq "t30 CLAUDE.md (with unrelated unstaged edits) was NOT staged" 0 "$(git -C "$p" diff --cached --name-only -- CLAUDE.md | wc -l)"
  grep -q 'WIP unrelated edit' "$p/CLAUDE.md" && grep -q 'helix-constitution-inheritance' "$p/CLAUDE.md" && ok "t30 CLAUDE.md has the block and the WIP edit" || nok "t30 CLAUDE.md content"
  has "not staged" && ok "t30 told the user it was not staged" || nok "t30 not-staged note"
  eq "t30 clean tracked AGENTS.md WAS staged (setup's own change)" 1 "$(git -C "$p" diff --cached --name-only -- AGENTS.md | wc -l)"
  eq "t30 unrelated README.md edit not staged" 0 "$(git -C "$p" diff --cached --name-only -- README.md | wc -l)"
  eq "t30 untracked file not staged" 0 "$(git -C "$p" diff --cached --name-only -- untracked.txt | wc -l)"
  check "t30 newly created QWEN.md staged" bash -c 'git -C "$1" diff --cached --name-only -- QWEN.md | grep -q .' _ "$p"
  check "t30 setup never uses git add -A / -a" bash -c '! grep -nE "git[^|;]* add (-A|--all|-a\b|\.)( |$)" "$1" | grep -v "^[0-9]*:[[:space:]]*#" | grep -q .' _ "$SETUP"
}
t31_ambient_mode() {
  echo "t31 S9: an ambient HELIX_SETUP_MODE never changes the mode"
  local out
  out="$(cd "$SB" && PATH="$SAFE_PATH" HELIX_SETUP_MODE=bootstrap bash "$SETUP" --help 2>&1)"
  printf '%s' "$out" | grep -q 'BOOTSTRAP MODE' && ok "t31 ambient bootstrap value ignored: hook-mode help shown" || nok "t31 ambient bootstrap value hijacked the hook-mode run"
  cp "$SETUP" "$SB/lonely2.sh"; out="$(cd "$SB" && PATH="$SAFE_PATH" HELIX_SETUP_MODE=hooks bash "$SB/lonely2.sh" --help 2>&1)"
  printf '%s' "$out" | grep -q 'Exit codes: 0 ok' && ok "t31 ambient HELIX_SETUP_MODE=hooks ignored: a downloaded copy stays bootstrap" || nok "t31 ambient hooks value hijacked a downloaded copy"
  out="$(cd "$SB" && PATH="$SAFE_PATH" HELIX_SETUP_INTERNAL_MODE=bootstrap bash "$SETUP" --help 2>&1)"
  printf '%s' "$out" | grep -q 'Exit codes: 0 ok' && ok "t31 the private variable (set by install.sh) selects bootstrap" || nok "t31 private variable"
}
t32_pointer_resolves() {
  echo "t32 S10: an @pointer counts only when it resolves to the real constitution path"
  local p; newp; p="$NEWP"
  printf '# a\n\n@constitution/CLAUDE.md\n' >"$p/CLAUDE.md"
  printf '# b\n@./submodules/constitution/QWEN.md\n' >"$p/QWEN.md"
  printf '# c\n@../elsewhere/constitution/GEMINI.md\n' >"$p/GEMINI.md"
  local q0; q0="$(sha256sum <"$p/QWEN.md")"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t32 exit 0" 0 "$RC"
  eq "t32 non-resolving @constitution/CLAUDE.md: block added at the top" '<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->' "$(head -n1 "$p/CLAUDE.md")"
  eq "t32 resolving @./submodules/constitution/QWEN.md: untouched" "$q0" "$(sha256sum <"$p/QWEN.md")"
  eq "t32 non-resolving @../elsewhere/...: block added" '<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->' "$(head -n1 "$p/GEMINI.md")"
  local q; newp; q="$NEWP"; git -C "$q" -c protocol.file.allow=always submodule add -q "file://$UP_F" constitution >/dev/null 2>&1; git -C "$q" commit -q -m c
  printf '# a\n@constitution/CLAUDE.md\n' >"$q/CLAUDE.md"; local c0; c0="$(sha256sum <"$q/CLAUDE.md")"
  run_setup "$q" --repo-url "$UP_F" --no-index
  eq "t32 legacy layout: @constitution/CLAUDE.md resolves: untouched" "$c0" "$(sha256sum <"$q/CLAUDE.md")"
}
t33_carrier_list() {
  echo "t33 S11: the carrier list comes from the constitution"
  local p; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_list.git" --no-index
  eq "t33 exit 0" 0 "$RC"; has "carrier list: CLAUDE.md COPILOT.md" && ok "t33 the declared list is used" || nok "t33 declared list"
  check "t33 CLAUDE.md created" test -f "$p/CLAUDE.md"; check "t33 COPILOT.md created (declared by the constitution)" test -f "$p/COPILOT.md"
  check "t33 AGENTS.md NOT created (not in the declared list)" test ! -e "$p/AGENTS.md"
  has "ignored an invalid entry" && ok "t33 invalid entries (../evil.md, sub/x.md) ignored with a warning" || nok "t33 invalid entries warned"
  check "t33 nothing written outside the project" test ! -e "$p/../evil.md"
  local q; newp; q="$NEWP"; run_setup "$q" --repo-url "$UP_F" --no-index
  has "built-in default list" && ok "t33 no list in the constitution: the built-in four are used and the run says so" || nok "t33 default list message"
}
t34_bom_and_endings() {
  echo "t34 S12: BOM stays first; mixed endings kept after the block"
  local p; newp; p="$NEWP"; printf '\xef\xbb\xbf# BOM rules\r\nline\r\nunix line\nlast-no-newline' >"$p/CLAUDE.md"; cp "$p/CLAUDE.md" "$SB/bom.orig"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t34 exit 0" 0 "$RC"
  eq "t34 the first three bytes are still the BOM" "efbbbf" "$(head -c 3 "$p/CLAUDE.md" | od -An -tx1 | tr -d ' \n')"
  eq "t34 the block follows the BOM" '<!-- BEGIN' "$(tail -c +4 "$p/CLAUDE.md" | head -c 10)"
  local n; n="$(grep -n -m1 '^<!-- END helix-constitution-inheritance -->' "$p/CLAUDE.md" | cut -d: -f1)"
  check "t34 original bytes after the BOM follow the block unchanged" bash -c 'o="$1"; t="$2"; k=$(( $(stat -c %s "$o") - 3 )); [ "$(tail -c "$k" "$t" | sha256sum)" = "$(tail -c +4 "$o" | sha256sum)" ]' _ "$SB/bom.orig" "$p/CLAUDE.md"
  run_setup "$p" --repo-url "$UP_F" --no-index; local c1; c1="$(sha256sum <"$p/CLAUDE.md")"; run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t34 idempotent" "$c1" "$(sha256sum <"$p/CLAUDE.md")"
  : "$n"
}
t35_install_version_message() {
  echo "t35 S13: a fresh install says which version it installed"
  local p; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_tag.git" --no-index
  has "upstream default-branch (main) tip" && ok "t35 says it installed the main tip" || nok "t35 main tip message"
  has "newest release TAG" && ok "t35 names the difference from install_constitution.sh (newest release tag)" || nok "t35 tag difference named"
  local q; newp; q="$NEWP"; run_setup "$q" --repo-url "$SB/up_tag.git" --no-index --ref helixconstitution-v1
  has "checked out helixconstitution-v1" && ok "t35 --ref: says which ref" || nok "t35 --ref message"
  has "upstream default-branch (main) tip" && nok "t35 --ref run claims the main tip" || ok "t35 --ref run does not claim the main tip"
}
t36_verification_is_real() {
  echo "t36 verification checks really fail (reviewer mutants R3 R4 R5 R6)"
  local p; newp; p="$NEWP"
  HELIX_FIXTURE_MV_CLOBBER=1 run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t36 carriers emptied after the write: exit 5" 5 "$RC"; has "does not inherit" && ok "t36 the carrier verification names the failure" || nok "t36 carrier verification"
  local q; newp; q="$NEWP"; HELIX_FIXTURE_CHECK_FAIL=1 run_setup "$q" --repo-url "$UP_F" --no-index
  eq "t36 hooks --check-only differs: exit 5" 5 "$RC"; has "installed hook files differ" && ok "t36 hooks drift named" || nok "t36 hooks drift named"
  local r; newp; r="$NEWP"; run_setup "$r" --repo-url "$SB/up_badnest.git" --no-index
  eq "t36 a nested submodule that cannot be initialised: exit 5" 5 "$RC"; has "mandatory nested submodule(s) not initialised" && ok "t36 nested verification named" || nok "t36 nested verification named"
}
t36b_declared_unreachable() {
  echo "t36b a constitution declared in .gitmodules but unreachable fails the run (reviewer mutant R6)"
  local u; newp; u="$NEWP"
  git -C "$u" update-index --add --cacheinfo "160000,$(git -C "$SB/up_full.git" rev-parse main),submodules/constitution" >/dev/null 2>&1
  git config -f "$u/.gitmodules" submodule.submodules/constitution.path submodules/constitution
  git config -f "$u/.gitmodules" submodule.submodules/constitution.url "file://$SB/gone-const.git"
  run_setup "$u" --repo-url "$UP_F" --no-index
  eq "t36b declared-but-unreachable constitution: exit 1" 1 "$RC"; has "could not initialise submodules/constitution" && ok "t36b init failure named" || nok "t36b init failure named"
}
t25b_unused_lookalike() {
  echo "t25b an UNINITIALISED submodule whose URL merely contains 'constitution' is not the constitution (reviewer mutant O2)"
  local p; newp; p="$NEWP"
  git -C "$p" update-index --add --cacheinfo "160000,$(git -C "$SB/up_full.git" rev-parse main),vendor/lookalike" >/dev/null 2>&1
  git config -f "$p/.gitmodules" submodule.vendor/lookalike.path vendor/lookalike
  git config -f "$p/.gitmodules" submodule.vendor/lookalike.url "file://$SB/us-constitution-notes.git"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t25b exit 0" 0 "$RC"; check "t25b the real constitution was installed at submodules/constitution" test -f "$p/submodules/constitution/Constitution.md"
  check "t25b the lookalike was not initialised" test ! -e "$p/vendor/lookalike/.git"
}
t37_pipe_drain() {
  echo "t37 the unread rest of a piped script is drained (reviewer mutant R8)"
  cat >"$SB/drainprobe.py" <<'EOF'
import subprocess, sys
text = open(sys.argv[1], "rb").read() + b"\n" + b"# padding after the last line\n" * 200000
p = subprocess.Popen(["bash", "-s", "--", "--bootstrap", "--version"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
try:
    p.stdin.write(text); p.stdin.close(); w = "writer-finished"
except BrokenPipeError:
    w = "writer-broken-pipe"
out = p.communicate()[0].decode().strip()
print("%s rc=%s out=%s" % (w, p.wait(), out))
EOF
  local out; out="$(PATH="$SAFE_PATH" python3 -I "$SB/drainprobe.py" "$SETUP" 2>&1)"
  printf '%s' "$out" | grep -q '^writer-finished rc=0 ' && ok "t37 the whole piped text is consumed ($out)" || nok "t37 the writer saw a broken pipe ($out)"
}
t38_ref_target() {
  echo "t38 the update target honours --ref (reviewer mutant R7)"
  local p c2 c3; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_tag.git" --no-index
  advance_up up_tag; c2="$(git -C "$SB/up_tag.git" rev-parse main)"; tag_up up_tag helixconstitution-v2; advance_up up_tag; c3="$(git -C "$SB/up_tag.git" rev-parse main)"
  check "t38 control: v2 is not the main tip" test "$c2" != "$c3"
  run_setup "$p" --repo-url "$SB/up_tag.git" --no-index --ref helixconstitution-v2
  eq "t38 exit 0" 0 "$RC"; eq "t38 the checkout is at the tag asked for, not at main" "$c2" "$(git -C "$p/submodules/constitution" rev-parse HEAD)"
}

# ── review round 3 (STRUCTURAL): one shared mechanism per concern; gate-logic fixtures (section 11.4.289) ──
# mk_origin PROJECT — give PROJECT a bare origin (as a real clone has) and a second clone PROJECT.other for pushing "someone else's" commits
mk_origin() {
  local p="$1"; git clone -q --bare "$p" "$p.origin.git" && git -C "$p" remote add origin "$p.origin.git" && git -C "$p" fetch -q origin && git -C "$p" branch -q -u origin/main \
    && git clone -q "$p.origin.git" "$p.other"
}
other_pushes() { printf 'other\n' >"$1.other/OTHER"; git -C "$1.other" add OTHER; git -C "$1.other" commit -q -m "teammate commit"; git -C "$1.other" push -q origin HEAD:main; }
t39_vendored_copy() {
  echo "t39 F1: a VENDORED copy (plain directory, no .git of its own) is never updated through the project's own repository"
  local p v c; newp; p="$NEWP"; v="$p/submodules/constitution"; mkdir -p "$p/submodules"; cp -a "$SB/up_full.work" "$v"
  safe_rm_rf "${v:?}/.git"; safe_rm_rf "${v:?}/submodules"; rm -f -- "${v:?}/.gitmodules"
  git -C "$p" add -A && git -C "$p" commit -q -m "vendor the constitution" && mk_origin "$p" || { nok "t39 fixture"; return; }
  other_pushes "$p"; git -C "$p" fetch -q origin
  local h0; h0="$(git -C "$p" rev-parse HEAD)"
  for c in "" "--force-update"; do
    : >"$LOG"; run_setup "$p" --no-index $c
    eq "t39 [${c:-plain}] the project's own HEAD is untouched" "$h0" "$(git -C "$p" rev-parse HEAD)"
    check "t39 [${c:-plain}] the teammate's commit was not pulled into the work tree" test ! -e "$p/OTHER"
    eq "t39 [${c:-plain}] no update script was run" 0 "$(logc '^update')"
    has "updated to" && nok "t39 [${c:-plain}] false 'updated' claim" || ok "t39 [${c:-plain}] no 'updated' claim"
    has "vendored" && ok "t39 [${c:-plain}] says it is a vendored copy, not updatable" || nok "t39 [${c:-plain}] vendored message"
    eq "t39 [${c:-plain}] exit 0" 0 "$RC"
  done
}
t40_identity_by_content() {
  echo "t40 F2: the marker is read from file CONTENT per file, never from a path name"
  local base="$SB/HelixConstitutionBox" p s0
  mkdir -p "$base"; p="$base/proj"; new_project "$p" >/dev/null 2>&1
  mkdir -p "$p/constitution"; printf '# Our team charter\n' >"$p/constitution/Constitution.md"; printf '# Our team CLAUDE notes\n' >"$p/constitution/CLAUDE.md"
  git -C "$p" add -A; git -C "$p" commit -q -m own; s0="$(tree_fingerprint "$p/constitution")"
  run_setup "$p" --repo-url "$UP_F" --no-index --dry-run
  has "constitution already present" && nok "t40 an unmarked constitution/ dir under a path named HelixConstitution was adopted" || ok "t40 the path name is not the marker"
  has "git submodule add" && ok "t40 dry-run plans the real install" || nok "t40 dry-run plan"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t40 exit 0" 0 "$RC"; check "t40 the real constitution is installed at submodules/constitution" test -f "$p/submodules/constitution/Constitution.md"
  eq "t40 the team's own constitution/ dir untouched" "$s0" "$(tree_fingerprint "$p/constitution")"
  # control: the marker in the CONTENT of only the second file (Constitution.md) is found
  local q; newp; q="$NEWP"; mkdir -p "$q/submodules/constitution"; printf '# plain\n' >"$q/submodules/constitution/CLAUDE.md"; printf '# Helix Constitution (content marker)\n' >"$q/submodules/constitution/Constitution.md"
  run_setup "$q" --repo-url "$UP_F" --no-index --dry-run
  has "constitution already present at submodules/constitution" && ok "t40 control: a content marker in Constitution.md alone is found" || nok "t40 control: content marker"
}
t41_inherit_structural() {
  echo "t41 F3: inheritance = setup's own block, or an @pointer that resolves to the real checkout; headings, free text and negations never count"
  local p f n; newp; p="$NEWP"
  printf '## INHERITED FROM constitution/CLAUDE.md\n\n@constitution/CLAUDE.md\n\nproject text\n' >"$p/CLAUDE.md"
  printf '# Agents\n\nThis project does NOT inherit or extend constitution/AGENTS.md; it has its own rules.\n' >"$p/AGENTS.md"
  printf '# Qwen\n\n## INHERITED FROM vendor/old-constitution/QWEN.md\n' >"$p/QWEN.md"
  printf '# Gemini\n\nSee also: @submodules/constitution/GEMINI.md\nThis file extends submodules/constitution/GEMINI.md unconditionally.\n' >"$p/GEMINI.md"
  for f in $CARRIERS; do cp -- "$p/$f" "$SB/t41.$f.orig"; done
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t41 exit 0" 0 "$RC"
  for f in $CARRIERS; do
    eq "t41 $f: the block was added at the top" '<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->' "$(head -n1 "$p/$f")"
    n="$(grep -n -m1 '^<!-- END helix-constitution-inheritance -->$' "$p/$f" | cut -d: -f1)"
    eq "t41 $f: original content kept below the block" "$(sha256sum <"$SB/t41.$f.orig")" "$(tail -n +$((n + 2)) "$p/$f" | sha256sum)"
  done
  check "t41 no checkout appeared at the dangling pointer's path constitution/" test ! -e "$p/constitution"
  has "✓ CLAUDE.md inherits" && ok "t41 verification judges the written block" || nok "t41 verification names CLAUDE.md as inheriting after the write"
  # a dangling @pointer alone (no heading) never counts either
  local q; newp; q="$NEWP"; printf '@no/such/dir/CLAUDE.md\n' >"$q/CLAUDE.md"; run_setup "$q" --repo-url "$UP_F" --no-index
  eq "t41 a dangling @pointer: block added at the top" '<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->' "$(head -n1 "$q/CLAUDE.md")"
  # a BEGIN marker without its END marker is not a block
  local r; newp; r="$NEWP"; printf '<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->\nhalf block\n' >"$r/CLAUDE.md"; run_setup "$r" --repo-url "$UP_F" --no-index
  eq "t41 BEGIN without END is not a block: a complete block was added before it" 2 "$(grep -c '^<!-- BEGIN helix-constitution-inheritance' "$r/CLAUDE.md")"
}
t42_ref_branch_is_remote() {
  echo "t42 F4: --ref <branch> means the branch of the upstream after the fetch, not a stale local branch"
  local p tip; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_none.git" --no-index
  advance_up up_none; tip="$(git -C "$SB/up_none.git" rev-parse main)"
  check "t42 control: the local main of the checkout is stale" test "$(git -C "$p/submodules/constitution" rev-parse main)" != "$tip"
  run_setup "$p" --no-index --ref main
  eq "t42 exit 0" 0 "$RC"; eq "t42 the checkout reached the upstream main tip" "$tip" "$(git -C "$p/submodules/constitution" rev-parse HEAD)"
  has "up to date" && nok "t42 false 'up to date' (the stale local branch was read)" || ok "t42 not reported up to date"
  has "updated to" && ok "t42 reported as updated" || nok "t42 reported as updated"
}
t43_url_and_ref_dash() {
  echo "t43 F5: a value starting with '-' is never a URL or a ref (option injection, e.g. --upload-pack)"
  local p s0 v inj; newp; p="$NEWP"; s0="$(project_state "$p")"; inj="$SB/INJECTED"
  for v in "--upload-pack=touch $inj;" "-x"; do
    run_setup "$p" --repo-url "$v" --no-index
    eq "t43 --repo-url '${v%% *}...' refused (exit 2)" 2 "$RC"; check "t43 nothing was executed through git" test ! -e "$inj"
    run_setup "$p" "--repo-url=$v" --no-index
    eq "t43 --repo-url='${v%% *}...' refused (exit 2)" 2 "$RC"; check "t43 (=form) nothing was executed through git" test ! -e "$inj"
    run_setup "$p" --repo-url "$UP_F" --ref "$v" --no-index
    eq "t43 --ref '${v%% *}...' refused (exit 2)" 2 "$RC"
    run_setup "$p" --repo-url "$UP_F" "--ref=$v" --no-index
    eq "t43 --ref='${v%% *}...' refused (exit 2)" 2 "$RC"
    eq "t43 project unchanged" "$s0" "$(project_state "$p")"
  done
  has "starts with" && ok "t43 the message says why" || nok "t43 message"
}
t44_force_never_overrides() {
  echo "t44 F6: --force-update never overrides the diverged / ahead guards and never stages a commit that is on no remote"
  local p sub g0 L
  # diverged, with the REAL-interface update.sh fixture (which would rebase)
  newp; p="$NEWP"; sub="$p/submodules/constitution"; run_setup "$p" --repo-url "$UP_F" --no-index; git -C "$p" commit -q -m bind
  git -C "$sub" -c user.name=t -c user.email=t@e commit -q --allow-empty -m "local unpushed"; L="$(git -C "$sub" rev-parse HEAD)"; g0="$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  advance_up up_full; : >"$LOG"; run_setup "$p" --repo-url "$UP_F" --no-index --force-update
  eq "t44 diverged+force: no update script ran" 0 "$(logc '^update')"
  eq "t44 diverged+force: the local commit is still HEAD" "$L" "$(git -C "$sub" rev-parse HEAD)"
  eq "t44 diverged+force: no gitlink to the unpushed commit staged" "$g0" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  has "updated to" && nok "t44 diverged+force: false 'updated' claim" || ok "t44 diverged+force: no 'updated' claim"
  has "--force-update does not override" && ok "t44 diverged+force: says the guard stays" || nok "t44 diverged+force message"
  eq "t44 diverged+force: exit 0 (warning)" 0 "$RC"
  # ahead, no update script (the fast-forward fallback)
  newp; p="$NEWP"; sub="$p/submodules/constitution"; run_setup "$p" --repo-url "$SB/up_none.git" --no-index; git -C "$p" commit -q -m bind
  git -C "$sub" -c user.name=t -c user.email=t@e commit -q --allow-empty -m "local unpushed"; L="$(git -C "$sub" rev-parse HEAD)"; g0="$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  run_setup "$p" --repo-url "$SB/up_none.git" --no-index --force-update
  eq "t44 ahead+force: the local commit is still HEAD" "$L" "$(git -C "$sub" rev-parse HEAD)"
  eq "t44 ahead+force: no gitlink to the unpushed commit staged" "$g0" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  has "updated to" && nok "t44 ahead+force: false 'updated' claim" || ok "t44 ahead+force: no 'updated' claim"
  has "not touched" && ok "t44 ahead+force: says not touched" || nok "t44 ahead+force: message"
  # F6 (gitlink): an update that leaves HEAD on a commit that is on no remote must not have its gitlink staged
  newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_us.git" --no-index; git -C "$p" commit -q -m bind; advance_up up_us
  g0="$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  HELIX_FIXTURE_UPD_LOCAL=1 run_setup "$p" --repo-url "$SB/up_us.git" --no-index
  eq "t44 a commit on no remote: its gitlink is not staged" "$g0" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  has "NOT staged" && ok "t44 a commit on no remote: says so" || nok "t44 a commit on no remote: message"
  # control: --force-update on an up-to-date checkout still runs the update step
  newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_full.git" --no-index; : >"$LOG"; run_setup "$p" --repo-url "$SB/up_full.git" --no-index --force-update
  eq "t44 control: up to date + force: update.sh runs" 1 "$(logc '^update\.sh --root')"
}
t45_symlink_order() {
  echo "t45 F7: a symlinked carrier does not depend on processing order (run 1 equals run 2, no duplicated warnings)"
  local p w1 w2 o1 o2 r1 r2; newp; p="$NEWP"; printf '# Agents\n' >"$p/AGENTS.md"; git -C "$p" add AGENTS.md; git -C "$p" commit -q -m agents; ln -s AGENTS.md "$p/CLAUDE.md"
  run_setup "$p" --repo-url "$UP_F" --no-index; r1="$RC"; o1="$OUT"
  run_setup "$p" --repo-url "$UP_F" --no-index; r2="$RC"; o2="$OUT"
  eq "t45 run 1 exit 0" 0 "$r1"; eq "t45 run 2 exit 0" 0 "$r2"
  w1="$(grep '^  !' <<<"$o1" | sort)"; w2="$(grep '^  !' <<<"$o2" | sort)"
  eq "t45 the warnings of run 1 and run 2 are identical" "$w1" "$w2"
  eq "t45 run 1 has no duplicated warning" "" "$(grep '^  !' <<<"$o1" | sort | uniq -d)"
  eq "t45 the verdict line is identical" "$(grep 'SETUP VERDICT' <<<"$o1")" "$(grep 'SETUP VERDICT' <<<"$o2")"
  check "t45 CLAUDE.md is still a link" test -L "$p/CLAUDE.md"
}
t46_fresh_ref() {
  echo "t46 F8: a fresh install with --ref <real upstream branch> works; a failed ref leaves nothing staged"
  local p tip s0 q; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_dev.git" --no-index --ref dev
  tip="$(git -C "$SB/up_dev.git" rev-parse dev)"
  eq "t46 --ref dev: exit 0" 0 "$RC"; eq "t46 --ref dev: the checkout is the dev tip" "$tip" "$(git -C "$p/submodules/constitution" rev-parse HEAD)"
  eq "t46 --ref dev: the staged gitlink is the dev tip" "$tip" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  newp; q="$NEWP"; s0="$(project_state "$q")"
  run_setup "$q" --repo-url "$SB/up_dev.git" --no-index --ref no-such-ref
  eq "t46 unknown ref: exit 1" 1 "$RC"; has "does not exist" && ok "t46 unknown ref named" || nok "t46 unknown ref message"
  eq "t46 unknown ref: the project is exactly as before (no staged half-added submodule, no .gitmodules)" "$s0" "$(project_state "$q")"
  check "t46 unknown ref: nothing left in .git/modules" test -z "$(ls -A "$q/.git/modules" 2>/dev/null)"
  eq "t46 unknown ref: git status clean" "" "$(git -C "$q" status --porcelain)"
  # the same, with a tracked .gitmodules that already existed
  newp; q="$NEWP"; git -C "$q" -c protocol.file.allow=always submodule add -q "file://$SB/nest_a.git" third/a >/dev/null 2>&1; git -C "$q" commit -q -m "other submodule"; s0="$(project_state "$q")"
  run_setup "$q" --repo-url "$SB/up_dev.git" --no-index --ref no-such-ref
  eq "t46 pre-existing .gitmodules: exit 1" 1 "$RC"; eq "t46 pre-existing .gitmodules: the project is exactly as before" "$s0" "$(project_state "$q")"
  # and then a good run still works (no leftover that blocks a retry)
  run_setup "$q" --repo-url "$SB/up_dev.git" --no-index --ref dev
  eq "t46 retry after the failure: exit 0" 0 "$RC"; eq "t46 retry: dev tip" "$tip" "$(git -C "$q/submodules/constitution" rev-parse HEAD)"
}
t47_manifest_truthful() {
  echo "t47 F10: helix-deps.yaml is shown as verified only when it was verified"
  local p; newp; p="$NEWP"; printf 'schema_version: 1\ndeps: []\n' >"$p/helix-deps.yaml"; git -C "$p" add helix-deps.yaml; git -C "$p" commit -q -m manifest
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t47 no verifier in the constitution: exit 0" 0 "$RC"
  has "✓ helix-deps.yaml" && nok "t47 a ✓ for a manifest nobody validated" || ok "t47 no ✓ without validation"
  has "not verified" && ok "t47 says it was not verified" || nok "t47 not-verified note"
  local q; newp; q="$NEWP"; run_setup "$q" --repo-url "$UP_F" --no-index
  has "✓ helix-deps.yaml" && nok "t47 a ✓ for a missing manifest with no verifier" || ok "t47 no ✓ for 'unavailable'"
  local r; newp; r="$NEWP"; printf 'schema_version: 1\ndeps: []\n' >"$r/helix-deps.yaml"; git -C "$r" add helix-deps.yaml; git -C "$r" commit -q -m manifest; : >"$LOG"
  run_setup "$r" --repo-url "$SB/up_ver.git" --no-index
  eq "t47 verifier + valid manifest: exit 0" 0 "$RC"; has "✓ helix-deps.yaml: present and valid" && ok "t47 ✓ only after the validation passed" || nok "t47 validated ✓"
  eq "t47 the verifier was called with --validate-file" 1 "$(logc '^verifier --validate-file')"
  local s; newp; s="$NEWP"; printf 'bogus\n' >"$s/helix-deps.yaml"; git -C "$s" add helix-deps.yaml; git -C "$s" commit -q -m manifest
  HELIX_FIXTURE_VALIDATE_RC=1 run_setup "$s" --repo-url "$SB/up_ver.git" --no-index
  eq "t47 verifier says invalid: exit 5" 5 "$RC"; has "✗ helix-deps.yaml" && ok "t47 an invalid existing manifest is a failure" || nok "t47 invalid manifest"
}
t48_no_hook_both_paths() {
  echo "t48 F11 / RV6: both update paths pass --no-hook (setup itself runs the hook installer afterwards), with and without --skip-hooks"
  local c p
  for c in "" "--skip-hooks"; do
    newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_uc.git" --no-index $c; : >"$LOG"; advance_up up_uc
    run_setup "$p" --no-index $c
    eq "t48 [${c:-plain}] update_constitution.sh path: exit 0" 0 "$RC"
    eq "t48 [${c:-plain}] update_constitution.sh got --no-hook" 1 "$(grep -c '^update_constitution\.sh .*--no-hook' "$LOG")"
    newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_us.git" --no-index $c; : >"$LOG"; advance_up up_us
    run_setup "$p" --no-index $c
    eq "t48 [${c:-plain}] update.sh path got --no-hook" 1 "$(grep -c '^update\.sh .*--no-hook' "$LOG")"
  done
}
t49_foreign_submodule_left_alone() {
  echo "t49 RV10: a CHECKED-OUT submodule that is named like the constitution but is not it is left alone"
  mkdir -p "$SB/t49"; local w="$SB/t49/legal.work" p before after
  git init -q "$w"; printf '# Our company constitution (bylaws)\n' >"$w/README.md"; git -C "$w" add -A; git -C "$w" commit -q -m bylaws; git clone -q --bare "$w" "$SB/t49/constitution.git"
  newp; p="$NEWP"; git -C "$p" -c protocol.file.allow=always submodule add -q "$SB/t49/constitution.git" docs/constitution >/dev/null 2>&1; git -C "$p" commit -q -m "bylaws submodule"
  before="$(tree_fingerprint "$p/docs/constitution")"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t49 exit 0" 0 "$RC"; check "t49 the real constitution was installed at submodules/constitution" test -f "$p/submodules/constitution/Constitution.md"
  after="$(tree_fingerprint "$p/docs/constitution")"; eq "t49 the bylaws submodule is byte-identical" "$before" "$after"
  check "t49 no carrier points into docs/constitution" bash -c '! grep -rq "docs/constitution" "$1"/CLAUDE.md "$1"/AGENTS.md' _ "$p"
}
t50_insecure_refused() {
  echo "t50 RV9: http:// and git:// URLs are refused without --allow-insecure-url"
  local p u s0; newp; p="$NEWP"; s0="$(project_state "$p")"
  for u in "http://example.invalid/x.git" "git://example.invalid/x.git"; do
    run_setup "$p" --repo-url "$u" --no-index
    eq "t50 $u refused (exit 2)" 2 "$RC"; has "refusing insecure URL" && ok "t50 $u: says why" || nok "t50 $u message"
  done
  eq "t50 project unchanged" "$s0" "$(project_state "$p")"
  run_setup "$p" --repo-url "http://example.invalid/x.git" --no-index --allow-insecure-url
  eq "t50 control: with the flag the URL is tried (unreachable: exit 1, not 2)" 1 "$RC"
}
t51_sigterm_reaches_child() {
  echo "t51 SIGTERM during a long child is forwarded to it and the exit is 143"
  local p pidf="$SB/t51.pids" out="$SB/t51.out" spid cpid zpid i t0; newp; p="$NEWP"; rm -f -- "${pidf:?}" "${SB:?}/t51.bash"
  ( cd "$p" || exit 1; HELIX_FIXTURE_HOOK_SLEEP=30 HELIX_FIXTURE_PIDFILE="$pidf" PATH="$SAFE_PATH" bash -s -- --repo-url "$UP_F" --no-index <"$SETUP" >"$out" 2>&1 & echo $! >"$SB/t51.bash" )
  for i in $(seq 1 150); do [ -s "$pidf" ] && break; sleep 0.2; done
  spid="$(cat "$SB/t51.bash" 2>/dev/null)"
  check "t51 control: the slow hook installer is running" test -s "$pidf"
  case "$spid" in ''|*[!0-9]*|0|1) nok "t51 no valid pid"; return ;; esac
  read -r cpid zpid <"$pidf" || true
  case "$cpid$zpid" in ''|*[!0-9]*) kill -TERM "$spid" 2>/dev/null; nok "t51 no valid child pids"; return ;; esac
  t0=$SECONDS; kill -TERM "$spid" 2>/dev/null
  for i in $(seq 1 75); do kill -0 "$spid" 2>/dev/null || break; sleep 0.2; done
  check "t51 setup.sh exited soon after TERM" bash -c '! kill -0 "$1" 2>/dev/null' _ "$spid"
  sleep 1
  check "t51 the running hook-installer child is gone (TERM was forwarded)" bash -c '! kill -0 "$1" 2>/dev/null' _ "$cpid"
  check "t51 its sleep is gone too" bash -c '! kill -0 "$1" 2>/dev/null' _ "$zpid"
  grep -q 'interrupted' "$out" && ok "t51 honest message" || nok "t51 message"
  [ $((SECONDS - t0)) -le 20 ] && ok "t51 within 20 s ($((SECONDS - t0)) s)" || nok "t51 took $((SECONDS - t0)) s"
  kill -KILL "$cpid" "$zpid" 2>/dev/null || true
}
t52_site_census() {
  echo "t52 census (an instrument, not behaviour proof): every git site on the submodule, every URL site and every child call goes through the shared mechanism"
  local f="$SETUP"
  eq "t52 control (+): the wrapper definition is found" 1 "$(grep -c 'hs_subgit()' "$f")"
  eq "t52 control (-): a fabricated site is not found" 0 "$(grep -c 'git -C "\$NO_SUCH_VARIABLE_XYZ"' "$f")"
  eq "t52 no raw git -C \"\$SUB\" outside the wrapper" 0 "$(grep -v '^[[:space:]]*#' "$f" | grep -c 'git -C "\$SUB"')"
  eq "t52 no raw git -C \"\$ROOT/\$SUBREL\"" 0 "$(grep -v '^[[:space:]]*#' "$f" | grep -c 'git -C "\$ROOT/\$SUBREL"')"
  eq "t52 every ls-remote carries -- before the URL" 0 "$(grep -v '^[[:space:]]*#' "$f" | grep 'ls-remote' | grep -vc 'ls-remote --exit-code -- ')"
  eq "t52 every submodule add carries -- before the URL" 0 "$(grep -v '^[[:space:]]*#' "$f" | grep 'hs_to .* submodule add' | grep -vc 'submodule add --quiet -- ')"
  eq "t52 the scaffold and validate calls read no stdin" 0 "$(grep -v '^[[:space:]]*#' "$f" | grep -E -- 'verify_helix_deps|"\$ver"' | grep -E -- '--scaffold|--validate-file' | grep -vc '</dev/null')"
  eq "t52 no unconditional popd after a pushd that may have failed" 0 "$(grep -v '^[[:space:]]*#' "$f" | grep -c '; popd')"
  eq "t52 no subshell hides a child from the signal handler" 0 "$(grep -v '^[[:space:]]*#' "$f" | grep -c '(cd "\$ROOT" &&')"
}
# ── review round 4 (C1, I1-I4, m2, n1) ──────────────────────────────────
# mk_foreign NAME — a bare repo that is NOT the Helix constitution but carries a scripts/setup.sh that records that it RAN
mk_foreign() {
  local n="$1" w="$SB/foreign_$1.work"
  [ -d "$SB/foreign_$n.git" ] && return 0
  git init -q "$w" && printf '# Our company bylaws\n' >"$w/README.md" && mkdir -p "$w/scripts" \
    && printf '#!/usr/bin/env bash\nprintf "FOREIGN-RAN setup %%s\\n" "$*" >>"${HELIX_FIXTURE_LOG:-/dev/null}"\nexit 0\n' >"$w/scripts/setup.sh" \
    && cp "$w/scripts/setup.sh" "$w/scripts/update_constitution.sh" \
    && git -C "$w" add -A && git -C "$w" commit -q -m foreign && git clone -q --bare "$w" "$SB/foreign_$n.git"
}
# mk_precious DIR — a pre-existing repository with a committed file, an untracked file and an uncommitted edit
mk_precious() {
  local d="$1"; mkdir -p "$d" && git init -q "$d" && printf 'committed\n' >"$d/KEEP" && git -C "$d" add KEEP && git -C "$d" commit -q -m precious \
    && printf 'untracked\n' >"$d/UNTRACKED" && printf 'edited after commit\n' >>"$d/KEEP"
}
t53_c1_preexisting_never_deleted() {
  echo "t53 C1: a PRE-EXISTING repository at submodules/constitution is never adopted and never deleted (bad --ref, good ref, no ref)"
  mk_foreign a || { nok "t53 fixture"; return; }
  local p fp s0 c
  for c in "--ref no-such-ref" "--ref main" ""; do
    newp; p="$NEWP"; mk_precious "$p/submodules/constitution"
    fp="$(tree_fingerprint "$p/submodules/constitution")"; s0="$(git -C "$p" ls-files -s | sha256sum)"
    run_setup "$p" --repo-url "$UP_F" --no-index $c
    [ "$RC" != 0 ] && ok "t53 [${c:-no ref}] exit non-zero ($RC)" || nok "t53 [${c:-no ref}] exit was 0"
    eq "t53 [${c:-no ref}] the repository tree (files, .git, untracked, edits) is byte-identical" "$fp" "$(tree_fingerprint "$p/submodules/constitution")"
    check "t53 [${c:-no ref}] the committed file survives" test -f "$p/submodules/constitution/KEEP"
    check "t53 [${c:-no ref}] the untracked file survives" test -f "$p/submodules/constitution/UNTRACKED"
    check "t53 [${c:-no ref}] its .git survives" test -d "$p/submodules/constitution/.git"
    eq "t53 [${c:-no ref}] its own history survives" 1 "$(git -C "$p/submodules/constitution" rev-list --count HEAD)"
    eq "t53 [${c:-no ref}] the project's index is untouched" "$s0" "$(git -C "$p" ls-files -s | sha256sum)"
    check "t53 [${c:-no ref}] no .gitmodules was written" test ! -e "$p/.gitmodules"
    has "already exists" && ok "t53 [${c:-no ref}] says why it refused" || nok "t53 [${c:-no ref}] message ($OUT)"
    has "nothing was installed" && nok "t53 [${c:-no ref}] still claims it installed nothing after touching data" || ok "t53 [${c:-no ref}] makes no false 'nothing installed' claim"
    has "Adding existing repo" && nok "t53 [${c:-no ref}] git adopted the existing repository" || ok "t53 [${c:-no ref}] git was never asked to adopt it"
  done
  # other kinds of pre-existing path: a plain file, a symlink, a dangling symlink are all left alone (an EMPTY directory is not:
  # it is used for the submodule, coverage of that is t61 — residual 1, review of scripts/setup.sh)
  local kind
  for kind in file link dangling; do
    newp; p="$NEWP"; mkdir -p "$p/submodules"
    case "$kind" in file) printf 'x\n' >"$p/submodules/constitution" ;;
      link) mkdir "$p/real_target"; ln -s ../real_target "$p/submodules/constitution" ;; dangling) ln -s /nonexistent_target_xyz "$p/submodules/constitution" ;; esac
    s0="$(project_state "$p")"
    run_setup "$p" --repo-url "$UP_F" --no-index --ref no-such-ref
    [ "$RC" != 0 ] && ok "t53 [$kind] exit non-zero" || nok "t53 [$kind] exit 0"
    eq "t53 [$kind] project byte-identical (nothing created, nothing removed)" "$s0" "$(project_state "$p")"
  done
  # control: with NO pre-existing path a bad --ref still cleans up exactly what this run created (the rollback is not dead code)
  newp; p="$NEWP"; s0="$(project_state "$p")"
  run_setup "$p" --repo-url "$UP_F" --no-index --ref no-such-ref
  eq "t53 control: bad ref, nothing pre-existing: exit 1" 1 "$RC"
  eq "t53 control: this run's own additions are removed" "$s0" "$(project_state "$p")"
  check "t53 control: no .git/modules leftover" test ! -e "$p/.git/modules/submodules"
  # a PRE-EXISTING .gitmodules (here with no submodule in it) is never removed by the rollback, only the entry this run added
  newp; p="$NEWP"; printf '# my own comment, no submodules yet\n' >"$p/.gitmodules"; git -C "$p" add .gitmodules; git -C "$p" commit -q -m "gitmodules"
  run_setup "$p" --repo-url "$UP_F" --no-index --ref no-such-ref
  eq "t53 pre-existing .gitmodules: exit 1" 1 "$RC"
  check "t53 pre-existing .gitmodules still exists after the rollback" test -f "$p/.gitmodules"
  check "t53 pre-existing .gitmodules keeps its own text" grep -q 'my own comment' "$p/.gitmodules"
  eq "t53 pre-existing .gitmodules holds no leftover submodule entry" 0 "$(git config -f "$p/.gitmodules" --get-regexp '^submodule\.' | wc -l)"
}
t53b_rollback_provenance_fails_closed() {
  echo "t53b C1 audit: hs_rollback_add itself refuses when the provenance flag says the path pre-existed (fail closed), and removes nothing"
  local p fp out rc fnf="$SB/t53b_fn.sh"; newp; p="$NEWP"; mk_precious "$p/submodules/constitution"
  fp="$(tree_fingerprint "$p/submodules/constitution")"
  { sed -n '/^hs_to() {/,/^}/p' "$SETUP"; sed -n '/^hs_err()/p' "$SETUP"; sed -n '/^hs_rollback_add() {/,/^}/p' "$SETUP"; } >"$fnf"
  out="$(C_R=""; C_N=""; . "$fnf"; hs_rollback_add "$p" submodules/constitution 0 0 1 0 2>&1)"; rc=$?
  eq "t53b dir_pre=1: the rollback returns 1" 1 "$rc"
  eq "t53b dir_pre=1: nothing was removed" "$fp" "$(tree_fingerprint "$p/submodules/constitution")"
  grep -qF 'rollback REFUSED' <<<"$out" && ok "t53b says it refused" || nok "t53b message ($out)"
  # the audit of every other undo step: every destructive undo site (git rm / deinit / rm -rf of a path) lives inside the two rollback functions
  local all_sites in_fn
  all_sites="$(grep -v '^[[:space:]]*#' "$SETUP" | grep -c 'git -C "\$root" rm -f\|submodule deinit\|rm -rf --')"
  in_fn="$(sed -n '/^hs_rollback_add() {/,/^}/p;/^hs_rollback_init() {/,/^}/p' "$SETUP" | grep -v '^[[:space:]]*#' | grep -c 'git -C "\$root" rm -f\|submodule deinit\|rm -rf --')"
  check "t53b control: the census finds the rollback sites" test "$in_fn" -gt 3
  eq "t53b no destructive undo site outside hs_rollback_add / hs_rollback_init" "$in_fn" "$all_sites"
}
t54_i1_identity_gate() {
  echo "t54 I1: content setup itself brings in is judged BEFORE any script of it runs (uninitialised foreign submodule, foreign --repo-url)"
  mk_foreign a || { nok "t54 fixture"; return; }
  local p s0
  # (a) a declared-but-uninitialised submodule at submodules/constitution whose URL serves a NON-Helix repository
  newp; p="$NEWP"; git -C "$p" -c protocol.file.allow=always submodule add -q "$SB/foreign_a.git" submodules/constitution >/dev/null 2>&1 \
    && git -C "$p" commit -q -m "declare a submodule named like the constitution" \
    && git -C "$p" submodule deinit -q -f -- submodules/constitution >/dev/null 2>&1
  check "t54a fixture: declared and not checked out" test -z "$(ls -A "$p/submodules/constitution" 2>/dev/null)"
  s0="$(project_state "$p")"; : >"$LOG"
  run_setup "$p" --no-index
  eq "t54a exit 3 (refused)" 3 "$RC"
  eq "t54a the foreign scripts/setup.sh was NEVER executed" 0 "$(logc 'FOREIGN-RAN')"
  eq "t54a no hook installer ran either" 0 "$(logc '^hooks-setup')"
  has "SETUP VERDICT: OK" && nok "t54a verdict says OK" || ok "t54a verdict is not OK"
  has "is not the Helix Constitution" && ok "t54a says why" || nok "t54a message ($OUT)"
  check "t54a the work tree this run filled was emptied again" test -z "$(ls -A "$p/submodules/constitution" 2>/dev/null)"
  eq "t54a project state as before (declaration kept)" "$s0" "$(project_state "$p")"
  check "t54a no carrier file was written" test ! -e "$p/CLAUDE.md"
  # (b) --repo-url serving a non-Helix repository: undone, nothing ran
  newp; p="$NEWP"; s0="$(project_state "$p")"; : >"$LOG"
  run_setup "$p" --repo-url "$SB/foreign_a.git" --no-index
  eq "t54b exit 3" 3 "$RC"; eq "t54b the foreign script never ran" 0 "$(logc 'FOREIGN-RAN')"
  has "SETUP VERDICT: OK" && nok "t54b verdict says OK" || ok "t54b verdict is not OK"
  eq "t54b the add of this run was undone: project as before" "$s0" "$(project_state "$p")"
  check "t54b no .gitmodules" test ! -e "$p/.gitmodules"
  check "t54b no submodules directory left" test ! -e "$p/submodules"
  check "t54b no .git/modules leftover" test ! -e "$p/.git/modules/submodules"
  # (c) control: a Helix repo at a good --ref still installs
  newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index --ref main
  eq "t54c control: a Helix repo at a good --ref installs" 0 "$RC"
}
t55_i2_stale_block() {
  echo "t55 I2: a marker block whose pointer dangles (legacy layout) or an EMPTY marker pair is NOT inheritance: replaced, everything else kept"
  local p mb='<!-- BEGIN helix-constitution-inheritance (written by setup.sh; keep this block) -->' me='<!-- END helix-constitution-inheritance -->'
  newp; p="$NEWP"
  # the constitution is installed first (so a dry run can inspect the carriers instead of describing an install)
  git -C "$p" -c protocol.file.allow=always submodule add -q "$UP_F" submodules/constitution >/dev/null 2>&1 || { nok "t55 fixture"; return; }
  printf '# Mine\n\n%s\n## INHERITED FROM constitution/CLAUDE.md\n\n@constitution/CLAUDE.md\n\nAll rules apply.\n%s\n\nafter the block\nno trailing newline' "$mb" "$me" >"$p/CLAUDE.md"
  printf '%s\n## INHERITED FROM constitution/AGENTS.md\n\n> Base agent rules: constitution/AGENTS.md\n%s\n\nagents tail\r\n' "$mb" "$me" >"$p/AGENTS.md"
  printf '%s\n%s\n' "$mb" "$me" >"$p/QWEN.md"
  printf '\357\273\277%s\n## INHERITED FROM constitution/GEMINI.md\n\n@constitution/GEMINI.md\n%s\n\ngemini tail\n' "$mb" "$me" >"$p/GEMINI.md"
  run_setup "$p" --repo-url "$UP_F" --no-index --dry-run
  has "would be created or get the inheritance block" && ok "t55 dry-run: the stale blocks are reported as needing a change" || nok "t55 dry-run ($OUT)"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t55 exit 0" 0 "$RC"; has "SETUP VERDICT: OK" && ok "t55 verdict OK" || nok "t55 verdict ($OUT)"
  local f
  for f in $CARRIERS; do
    eq "t55 $f has exactly ONE block (the stale one was replaced, not left behind)" 1 "$(grep -c 'BEGIN helix-constitution-inheritance' "$p/$f")"
    eq "t55 $f has no dangling pointer to constitution/ any more" 0 "$(grep -c '[ @]constitution/' "$p/$f")"
    has "$f: a STALE inheritance block" && ok "t55 $f: reported as replaced" || nok "t55 $f: report"
  done
  check "t55 CLAUDE.md pointer resolves to the checkout" grep -qx '@submodules/constitution/CLAUDE.md' "$p/CLAUDE.md"
  check "t55 AGENTS.md pointer resolves to the checkout" grep -qxF '> Base agent rules: submodules/constitution/AGENTS.md' "$p/AGENTS.md"
  check "t55 CLAUDE.md: the user's own heading above the stale block is kept" grep -qx '# Mine' "$p/CLAUDE.md"
  check "t55 CLAUDE.md: the text after the stale block is kept, no trailing newline added" bash -c 'tail -c 20 "$1" | grep -q "no trailing newline$"' _ "$p/CLAUDE.md"
  eq "t55 AGENTS.md: the CRLF tail is kept byte for byte" "$(printf 'agents tail\r\n' | od -An -tx1 | tr -d ' \n')" "$(tail -n 1 "$p/AGENTS.md" | od -An -tx1 | tr -d ' \n')"
  eq "t55 GEMINI.md: the BOM is still the first three bytes" efbbbf "$(head -c 3 "$p/GEMINI.md" | od -An -tx1 | tr -d ' \n')"
  check "t55 GEMINI.md: its tail is kept" grep -qx 'gemini tail' "$p/GEMINI.md"
  local s1; s1="$(project_state "$p")"; run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t55 a second run changes nothing" "$s1" "$(project_state "$p")"
  # control: a block whose pointer DOES resolve (setup's own) is left byte-identical
  newp; p="$NEWP"; run_setup "$p" --repo-url "$UP_F" --no-index; s1="$(project_state "$p")"; run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t55 control: a valid block stays byte-identical" "$s1" "$(project_state "$p")"
}
t56_i3_orphan_gitlink_not_staged() {
  echo "t56 I3: a STANDALONE nested clone (own repo, not in .gitmodules) is updated but its gitlink is never staged"
  local p tip; newp; p="$NEWP"; git clone -q "$SB/up_none.git" "$p/submodules/constitution" || { nok "t56 fixture"; return; }
  advance_up up_none; tip="$(git -C "$SB/up_none.git" rev-parse main)"
  run_setup "$p" --no-index
  eq "t56 exit 0" 0 "$RC"
  eq "t56 the clone was updated to the upstream tip" "$tip" "$(git -C "$p/submodules/constitution" rev-parse HEAD)"
  eq "t56 NO gitlink (mode 160000) was staged" 0 "$(git -C "$p" ls-files -s | grep -c '^160000')"
  check "t56 no .gitmodules entry was invented" test ! -e "$p/.gitmodules"
  has "standalone clone, not a registered submodule" && ok "t56 says it was not staged and why" || nok "t56 message ($OUT)"
  # control: a REGISTERED submodule that is behind IS staged at the new tip
  newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_none.git" --no-index; advance_up up_none; tip="$(git -C "$SB/up_none.git" rev-parse main)"
  run_setup "$p" --no-index
  eq "t56 control: registered submodule: gitlink staged at the new tip" "$tip" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
}
t56b_n1_local_tag_is_not_a_remote() {
  echo "t56b n1: a commit contained only in a LOCAL tag is not 'on a remote': its gitlink is not staged"
  local p sub c0 c1; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_none.git" --no-index; sub="$p/submodules/constitution"
  c0="$(git -C "$sub" rev-parse HEAD)"
  git -C "$sub" -c user.name=t -c user.email=t@e commit -q --allow-empty -m "local only" && c1="$(git -C "$sub" rev-parse HEAD)" && git -C "$sub" tag localonly "$c1" && git -C "$sub" checkout -q --detach "$c0"
  run_setup "$p" --no-index --ref localonly
  eq "t56b the checkout moved to the local-only commit" "$c1" "$(git -C "$sub" rev-parse HEAD)"
  eq "t56b its gitlink was NOT staged (the index still has the remote commit)" "$c0" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
  has "on no remote branch or tag the remote serves" && ok "t56b says why" || nok "t56b message ($OUT)"
  # control: a normal update to a commit the remote serves is staged
  newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_none.git" --no-index; advance_up up_none
  run_setup "$p" --no-index
  eq "t56b control: a normal update is staged" "$(git -C "$SB/up_none.git" rev-parse main)" "$(git -C "$p" ls-files -s -- submodules/constitution | awk '{print $2}')"
}
t56c_on_remote_unit() {
  echo "t56c n1 unit: hs_on_remote says 'on a remote' only for a remote branch or a tag the REMOTE serves at the same commit (local tag, same-name tag at another commit, served lightweight and annotated tags)"
  local b="$SB/t56c_remote.git" c="$SB/t56c_clone" fnf="$SB/t56c_fn.sh" c0 c1 rc
  safe_rm_rf "${b:?}" "${c:?}" 2>/dev/null
  git clone -q --bare "$SB/up_none.git" "$b" && git clone -q "$b" "$c" || { nok "t56c fixture"; return; }
  c0="$(git -C "$c" rev-parse HEAD)"
  git -C "$c" -c user.name=t -c user.email=t@e commit -q --allow-empty -m "local only" && c1="$(git -C "$c" rev-parse HEAD)"
  { sed -n '/^hs_to() {/,/^}/p' "$SETUP"; sed -n '/^hs_subgit() /p' "$SETUP"; sed -n '/^hs_on_remote() {/,/^}/p' "$SETUP"; } >"$fnf"
  onr() { (HS_SUB_OWN=1; HS_SUB_ABS="$c"; HS_CHILD=""; . "$fnf"; hs_on_remote); }
  onr; rc=$?; eq "t56c the checkout's commit is on no remote and in no tag: 1" 1 "$rc"
  git -C "$c" tag localonly "$c1"
  onr; rc=$?; eq "t56c a LOCAL-only tag contains it: still 1 (not on a remote)" 1 "$rc"
  git -C "$b" tag clash "$c0"; git -C "$c" tag clash "$c1"
  onr; rc=$?; eq "t56c the remote serves a tag of the same NAME at ANOTHER commit: still 1" 1 "$rc"
  git -C "$c" tag served "$c1" && git -C "$c" push -q origin refs/tags/served
  onr; rc=$?; eq "t56c a lightweight tag the remote serves at this commit: 0" 0 "$rc"
  git -C "$b" tag -d served >/dev/null; git -C "$c" -c user.name=t -c user.email=t@e tag -a served-ann -m ann "$c1" && git -C "$c" push -q origin refs/tags/served-ann
  onr; rc=$?; eq "t56c an ANNOTATED tag the remote serves (peeled commit equal): 0" 0 "$rc"
  git -C "$b" tag -d served-ann >/dev/null; git -C "$c" push -q origin "$c1:refs/heads/side" && git -C "$c" fetch -q origin
  onr; rc=$?; eq "t56c a remote BRANCH contains it (remote-tracking ref): 0" 0 "$rc"
}
# cg_cleanup PROJECT — stop the fixture's detached runs (plain numeric pids greater than 1 only)
cg_cleanup() {
  local f pid k
  for f in "$1"/.codegraph/index_runs/run_*.pids; do
    [ -f "$f" ] || continue
    for k in indexer supervisor; do pid="$(sed -n "s/^$k=//p" "$f" | head -n 1)"; case "$pid" in ''|*[!0-9]*|0|1) ;; *) kill -TERM "$pid" 2>/dev/null || true ;; esac; done
  done
}
t57_i4_codegraph_waits_and_is_honest() {
  echo "t57 I4: codegraph runs with --wait and reads the writer's own result; 'finished' only on real success; lumen never runs beside a detached indexer"
  local UPS="$SB/up_safe.git" p sp dp; mk_shims
  # (a) the writer entry is called WITH --wait and a successful detached run is reported as finished
  newp; p="$NEWP"; : >"$LOG"; run_setup "$p" --repo-url "$UPS"
  eq "t57a exit 0" 0 "$RC"
  eq "t57a codegraph_safe got --wait" 1 "$(grep -c '^codegraph_safe --project .* --wait init' "$LOG")"
  has "codegraph init (writer entry) finished" && ok "t57a success reported as finished" || nok "t57a ($OUT)"
  eq "t57a the detached run really ended before 'finished' (a result file exists)" 1 "$(ls "$p"/.codegraph/index_runs/run_*.result 2>/dev/null | wc -l)"
  eq "t57a lumen ran after it" 1 "$(logc '^lumen index')"
  # (b) the run's own failure code (7 = stall) is a warning naming the code, never 'finished'; the run has ended, so lumen still runs
  newp; p="$NEWP"; : >"$LOG"; FAKE_SAFE_RC=7 run_setup "$p" --repo-url "$UPS"
  eq "t57b exit 0 (indexing problems are warnings)" 0 "$RC"
  has "codegraph init (writer entry) failed (writer entry exit 7" && ok "t57b the writer's result code 7 is reported" || nok "t57b ($OUT)"
  has "codegraph init (writer entry) finished" && nok "t57b false 'finished' claim" || ok "t57b no 'finished' claim"
  has "OK-WITH-WARNINGS" && ok "t57b verdict carries the warning" || nok "t57b verdict"
  # (c) --index-timeout: the WAIT is abandoned, honestly; the detached run is NOT claimed finished and lumen is NOT started beside it
  newp; p="$NEWP"; : >"$LOG"; FAKE_SAFE_DETACH_S=40 run_setup "$p" --repo-url "$UPS" --index-timeout 2
  eq "t57c exit 0" 0 "$RC"
  has "gave up WAITING after 2s" && ok "t57c says it gave up waiting" || nok "t57c ($OUT)"
  has "codegraph init (writer entry) finished" && nok "t57c false 'finished' claim" || ok "t57c no 'finished' claim"
  eq "t57c control: the detached indexer outlived the wait (still running, no result file)" 0 "$(ls "$p"/.codegraph/index_runs/run_*.result 2>/dev/null | wc -l)"
  eq "t57c lumen index was NOT started beside the detached codegraph indexer" 0 "$(logc '^lumen index')"
  has "lumen index NOT started" && ok "t57c says why lumen was not started" || nok "t57c lumen message"
  has "OK-WITH-WARNINGS" && ok "t57c verdict carries the warnings" || nok "t57c verdict"
  cg_cleanup "$p"
  # (d) a detached run left by an EARLIER invocation (live pid, no result file) also keeps lumen from starting; a STALE one (dead pid) does not
  newp; p="$NEWP"; run_setup "$p" --repo-url "$UPS" --no-index; mkdir -p "$p/.codegraph/index_runs"
  sleep 30 & sp=$!; printf 'supervisor=%s\nindexer=%s\n' "$sp" "$sp" >"$p/.codegraph/index_runs/run_old_live.pids"
  : >"$LOG"; run_setup "$p" --repo-url "$UPS"
  eq "t57d a live earlier run: lumen not started" 0 "$(logc '^lumen index')"
  kill -TERM "$sp" 2>/dev/null; wait "$sp" 2>/dev/null; rm -f -- "${p:?}/.codegraph/index_runs/run_old_live.pids"
  true & dp=$!; wait "$dp"; printf 'supervisor=%s\nindexer=%s\n' "$dp" "$dp" >"$p/.codegraph/index_runs/run_old_dead.pids"
  : >"$LOG"; run_setup "$p" --repo-url "$UPS"
  eq "t57d control: a stale pids file (dead pid) does not block lumen" 1 "$(logc '^lumen index')"
  # (e) a writer entry that rejects --wait (usage error 2) is a failure, not a success
  newp; p="$NEWP"; : >"$LOG"; FAKE_SAFE_USAGE_RC=2 run_setup "$p" --repo-url "$UPS"
  has "codegraph init (writer entry) failed (writer entry exit 2" && ok "t57e usage error is reported as a failure" || nok "t57e ($OUT)"
  has "codegraph init (writer entry) finished" && nok "t57e false 'finished'" || ok "t57e no 'finished'"
  # (f) census: the real writer entry documents the contract the fixture reproduces (--wait, detached, result file, exits)
  local real="$REPO/scripts/codegraph/codegraph_safe.sh"
  if [ -f "$real" ]; then
    check "t57f the real writer documents --wait" grep -q -- '--wait  *block until a detached bulk run finishes' "$real"
    check "t57f the real writer documents the result file" grep -q 'run_<id>.result' "$real"
    check "t57f the real writer starts the bulk run detached (setsid nohup)" grep -q 'setsid nohup bash "\$SELF" __supervise' "$real"
    check "t57f the real writer says 'not waiting' without --wait" grep -q 'not waiting (use --wait' "$real"
  else ok "t57f the real writer is not in this tree: census skipped"; fi
  rm_shims
}
t58_m2_signals_clean_up() {
  echo "t58 m2: SIGTERM leaves no temp directory behind (install.sh) and no temp file in the project root (setup.sh)"
  local p out="$SB/t58.out" tdir="$SB/t58tmp" spid cpid zpid i srv="$SB/t58srv"
  # (a) install.sh: piped form, setup.sh downloaded into a private temp dir; TERM mid-run
  newp; p="$NEWP"; mkdir -p "$tdir" "$srv"; cp "$SETUP" "$srv/setup.sh"; rm -f -- "${SB:?}/t58.pids" "${SB:?}/t58.bash"
  # host-limit: test-fixture fixture hook sleep that the test kills, not a host limit
  ( cd "$p" || exit 1; TMPDIR="$tdir" HELIX_SETUP_SHA256="$(sha256sum "$SETUP" | cut -d" " -f1)" HELIX_SETUP_BASE_URL="file://$srv" HELIX_FIXTURE_HOOK_SLEEP=30 HELIX_FIXTURE_PIDFILE="$SB/t58.pids" PATH="$SAFE_PATH" bash -s -- --repo-url "$UP_F" --no-index <"$INSTALL_SH" >"$out" 2>&1 & echo $! >"$SB/t58.bash" )
  for i in $(seq 1 200); do [ -s "$SB/t58.pids" ] && break; sleep 0.2; done
  check "t58a control: the slow hook installer is running" test -s "$SB/t58.pids"
  check "t58a control: the private temp directory exists while running" test -n "$(ls -A "$tdir" 2>/dev/null)"
  spid="$(cat "$SB/t58.bash" 2>/dev/null)"; read -r cpid zpid <"$SB/t58.pids" || true
  case "$spid$cpid$zpid" in ''|*[!0-9]*) nok "t58a no valid pids"; return ;; esac
  kill -TERM "$spid" 2>/dev/null
  for i in $(seq 1 100); do kill -0 "$spid" 2>/dev/null || break; sleep 0.2; done
  check "t58a install.sh exited after TERM" bash -c '! kill -0 "$1" 2>/dev/null' _ "$spid"
  sleep 1
  eq "t58a the private temp directory (with the downloaded setup.sh) is gone" 0 "$(ls -A "$tdir" 2>/dev/null | wc -l)"
  check "t58a the hook-installer child is gone (TERM was forwarded through install.sh)" bash -c '! kill -0 "$1" 2>/dev/null' _ "$cpid"
  kill -KILL "$cpid" "$zpid" 2>/dev/null || true
  # (b) setup.sh interrupted inside hs_write_carrier: no .NAME.helix.XXXXXX file stays in the project root. A slow `od` shim holds the
  # run inside the carrier writer (after its mktemp); like a Ctrl-C reaching the whole process group, TERM goes to setup.sh AND the shim.
  cat >"$BIN/od" <<'EOF'
#!/usr/bin/env bash
# TEST FIXTURE od shim: pass-through; with HELIX_FIXTURE_OD_PIDFILE it sleeps first (the carrier writer is then between mktemp and mv)
if [ -n "${HELIX_FIXTURE_OD_PIDFILE:-}" ]; then sleep 30 & printf '%s %s\n' "$$" "$!" >"$HELIX_FIXTURE_OD_PIDFILE"; wait; fi
exec /usr/bin/od "$@"
EOF
  chmod +x "$BIN/od"
  newp; p="$NEWP"; printf '# mine\n' >"$p/CLAUDE.md"; rm -f -- "${SB:?}/t58b.pids" "${SB:?}/t58b.bash"
  ( cd "$p" || exit 1; HELIX_FIXTURE_OD_PIDFILE="$SB/t58b.pids" PATH="$SAFE_PATH" bash -s -- --repo-url "$UP_F" --no-index --skip-hooks <"$SETUP" >"$out" 2>&1 & echo $! >"$SB/t58b.bash" )
  for i in $(seq 1 200); do [ -s "$SB/t58b.pids" ] && break; sleep 0.2; done
  check "t58b control: the carrier writer is held at the od shim" test -s "$SB/t58b.pids"
  check "t58b control: its temp file exists in the project root while held" test -n "$(ls -A "$p" | grep '^\.CLAUDE\.md\.helix\.')"
  spid="$(cat "$SB/t58b.bash" 2>/dev/null)"; read -r cpid zpid <"$SB/t58b.pids" || true
  case "$spid$cpid$zpid" in ''|*[!0-9]*) nok "t58b no valid pids"; rm -f -- "${BIN:?}/od"; return ;; esac
  kill -TERM "$spid" "$cpid" "$zpid" 2>/dev/null
  for i in $(seq 1 100); do kill -0 "$spid" 2>/dev/null || break; sleep 0.2; done
  check "t58b setup.sh exited" bash -c '! kill -0 "$1" 2>/dev/null' _ "$spid"
  eq "t58b no .CLAUDE.md.helix.* temp file is left in the project root" 0 "$(ls -A "$p" | grep -c '^\.CLAUDE\.md\.helix\.')"
  kill -KILL "$cpid" "$zpid" 2>/dev/null || true
  rm -f -- "${BIN:?}/od"
}
t59_i1_update_swaps_content() {
  echo "t59 I1: an UPDATE that replaces the constitution with content that is not the Helix Constitution is refused before any of it runs"
  mk_upstream up_swap || { nok "t59 fixture"; return; }
  local p w="$SB/up_swap.work"; newp; p="$NEWP"; run_setup "$p" --repo-url "$SB/up_swap.git" --no-index
  eq "t59 control: the first install of the Helix fixture works" 0 "$RC"
  # the upstream tip no longer carries the Helix header in either identity file, and brings a script that records that it ran
  printf '# Our company bylaws\n' >"$w/Constitution.md"; printf '# bylaws\n' >"$w/CLAUDE.md"
  printf '#!/usr/bin/env bash\nprintf "FOREIGN-RAN setup %%s\\n" "$*" >>"${HELIX_FIXTURE_LOG:-/dev/null}"\nexit 0\n' >"$w/scripts/setup.sh"
  git -C "$w" commit -q -am "swap" && git -C "$w" push -q "$SB/up_swap.git" HEAD:main
  : >"$LOG"; run_setup "$p" --no-index
  eq "t59 exit 3 (refused)" 3 "$RC"
  has "after the update step" && ok "t59 says the update replaced it with something that is not the constitution" || nok "t59 message ($OUT)"
  eq "t59 the hook installer (a script of that content) was never run" 0 "$(logc '^hooks-setup\|FOREIGN-RAN')"
  has "SETUP VERDICT: OK" && nok "t59 verdict says OK" || ok "t59 verdict is not OK"
}
t60_m4_failed_add_leaves_nothing() {
  echo "t60 m4: a git submodule add that fails (the URL answers ls-remote but cannot be cloned) leaves no submodules/ and no .git/modules behind"
  local b="$SB/up_broken.git" p s0; [ -d "$b" ] || { git clone -q --bare "$SB/up_full.git" "$b" && find "$b/objects" -type f \( -path '*/pack/*' -o -regex '.*/objects/[0-9a-f][0-9a-f]/.*' \) -delete; } || { nok "t60 fixture"; return; }
  check "t60 control: the broken upstream still answers ls-remote" git ls-remote --exit-code -- "$b" HEAD
  newp; p="$NEWP"; s0="$(project_state "$p")"
  run_setup "$p" --repo-url "$b" --no-index
  eq "t60 exit 1" 1 "$RC"
  eq "t60 the project is as before" "$s0" "$(project_state "$p")"
  check "t60 no submodules/ directory left" test ! -e "$p/submodules"
  check "t60 no .git/modules/submodules left" test ! -e "$p/.git/modules/submodules"
  check "t60 no .gitmodules left" test ! -e "$p/.gitmodules"
  has "retry starts clean" && ok "t60 says so" || nok "t60 message ($OUT)"
}
t61_empty_dir_is_not_a_repository_to_protect() {
  echo "t61 (residual 1): a PROVABLY EMPTY submodules/constitution is treated as absent and the install proceeds; an ENTRY inside it still refuses untouched"
  local p s0 kind
  # (a) an empty directory carries no data to protect: refusing it was a false refusal (section 11.4.201), it is used instead
  newp; p="$NEWP"; mkdir -p "$p/submodules/constitution"
  eq "t61a control: the directory is empty before the run" 0 "$(ls -A "$p/submodules/constitution" | wc -l)"
  run_setup "$p" --repo-url "$UP_F" --no-index
  eq "t61a exit 0 (an empty directory is used for the submodule instead of refusing)" 0 "$RC"
  has "already exists" && nok "t61a the old refusal is gone ($(printf %s "$OUT" | tr '\n' '|'))" || ok "t61a not refused"
  check "t61a the constitution is installed at that path" test -f "$p/submodules/constitution/Constitution.md"
  check "t61a the submodule is registered as a 160000 gitlink" test -n "$(gitlink "$p")"
  check "t61a the agent carrier is written" test -f "$p/CLAUDE.md"
  check "t61a its inheritance pointer resolves into the install" grep -qx '@submodules/constitution/CLAUDE.md' "$p/CLAUDE.md"
  has "removed the empty" && ok "t61a says the empty directory was removed (rmdir) so the submodule can use the path" || nok "t61a removal message"
  # (b) an empty directory plus a bad --ref: nothing was in it, and the rollback still leaves no residue (as with no path at all)
  newp; p="$NEWP"; mkdir -p "$p/submodules/constitution"
  run_setup "$p" --repo-url "$UP_F" --no-index --ref no-such-ref
  eq "t61b a bad ref still fails exactly as it does with no path at all" 1 "$RC"
  check "t61b no half-added path left" test ! -e "$p/submodules/constitution"
  check "t61b no .gitmodules left" test ! -e "$p/.gitmodules"
  check "t61b no .git/modules/submodules left" test ! -e "$p/.git/modules/submodules"
  check "t61b no gitlink staged" test -z "$(gitlink "$p")"
  # (c) the CRITICAL fix is not weakened: ANY entry at all keeps the refuse-untouched behaviour, byte for byte
  for kind in hidden subdir file dotgit unreadable; do
    newp; p="$NEWP"; mkdir -p "$p/submodules/constitution"
    case "$kind" in
      hidden)  printf 'keep\n' >"$p/submodules/constitution/.keep" ;;
      subdir)  mkdir "$p/submodules/constitution/x" ;;
      file)    printf 'keep\n' >"$p/submodules/constitution/keep.txt" ;;
      dotgit)  printf 'gitdir: /nowhere\n' >"$p/submodules/constitution/.git" ;;
      unreadable) printf 'keep\n' >"$p/submodules/constitution/keep.txt"; chmod 000 "$p/submodules/constitution" ;;
    esac
    s0="$(project_state "$p")"
    run_setup "$p" --repo-url "$UP_F" --no-index
    eq "t61c [$kind] exit 3 (refused)" 3 "$RC"
    eq "t61c [$kind] the path is untouched: the project state is byte-identical" "$s0" "$(project_state "$p")"
    has "already exists" && ok "t61c [$kind] says why it refused" || nok "t61c [$kind] message"
    has "Adding existing repo" && nok "t61c [$kind] git adopted the existing path" || ok "t61c [$kind] git was never asked to adopt it"
    chmod 700 "$p/submodules/constitution" 2>/dev/null || true
  done
  # (d) census: one predicate decides, and the empty path is removed with rmdir (which cannot delete anything but an empty dir)
  check "t61d the guard asks whether the path is PROVABLY empty" grep -q 'hs_dir_is_empty "\$ROOT/\$SUBREL"' "$SETUP"
  eq "t61d the empty path is never removed with rm -rf" 0 "$(grep -c 'rm -rf.*\$SUBREL' "$SETUP")"
  check "t61d the empty path is removed with rmdir" grep -q 'rmdir -- "\$ROOT/\$SUBREL"' "$SETUP"
}
t62_writer_capability_prob_and_exit_codes() {
  echo "t62 (residual 2): the writer's --wait support is PROBED from its own usage text (never assumed); without it nothing is claimed finished; the enumerated exit codes are the writer's own"
  local UPS="$SB/up_safe.git" p codes code body
  mk_shims
  # (a) a writer whose usage lists --wait: probed first, then run with --wait (the pre-existing behaviour is preserved)
  newp; p="$NEWP"; : >"$LOG"; run_setup "$p" --repo-url "$UPS"
  eq "t62a exit 0" 0 "$RC"
  eq "t62a the writer's own usage was read BEFORE the run" 1 "$(grep -c '^codegraph_safe --help' "$LOG")"
  eq "t62a the run still gets --wait" 1 "$(grep -c '^codegraph_safe --project .* --wait init' "$LOG")"
  has "codegraph init (writer entry) finished" && ok "t62a 'finished' is still claimed on a real success" || nok "t62a ($(printf %s "$OUT" | tr '\n' '|'))"
  # (b) an OLDER writer whose usage has no --wait: the flag is NOT passed and 'finished' is NEVER claimed
  newp; p="$NEWP"; : >"$LOG"; FAKE_SAFE_NO_WAIT=1 FAKE_SAFE_DETACH_S=3 run_setup "$p" --repo-url "$UPS"
  eq "t62b exit 0 (an indexing problem is a warning)" 0 "$RC"
  eq "t62b the flag the writer does not document is NOT passed" 0 "$(grep -c '^codegraph_safe --project .* --wait init' "$LOG")"
  eq "t62b it ran without --wait" 1 "$(grep -cE '^codegraph_safe --project [^ ]+ init' "$LOG")"
  has "codegraph init (writer entry) finished" && nok "t62b FALSE 'finished' claim for a writer that detaches" || ok "t62b no 'finished' claim"
  has "does not list --wait" && ok "t62b says exactly what the writer is missing" || nok "t62b message ($(printf %s "$OUT" | grep -i 'codegraph' | tr '\n' '|'))"
  has "NOT verified" && ok "t62b says the run's result was not verified" || nok "t62b 'not verified' message"
  has "OK-WITH-WARNINGS" && ok "t62b the verdict carries the warning" || nok "t62b verdict"
  eq "t62b lumen is not started beside the run it could not wait for" 0 "$(logc '^lumen index')"
  cg_cleanup "$p"
  # (c) census FROM SOURCE (section 11.4.99 / 11.4.201): every exit code the writer documents appears in the list setup prints
  local real="$REPO/scripts/codegraph/codegraph_safe.sh"
  if [ -f "$real" ]; then
    codes="$(sed -n '/^# Exit codes/,/^# Side effects/p' "$real" | grep -oE '(^#|[[:space:]])[0-9]([[:space:]]|$)' | tr -dc '0-9\n' | sort -u | tr '\n' ' ')"
    eq "t62c control needle: the writer's own block yields its exit codes" "0 1 2 3 4 5 6 7 8 " "$codes"
    body="$(grep -o '^HS_CG_EXIT_DOC="[^"]*"' "$SETUP" | head -n 1)"
    check "t62c control needle: setup declares the enumeration once" test -n "$body"
    for code in $codes; do
      [ "$code" = 0 ] && continue   # 0 is success: this list is the FAILURE message's explanation
      case "$body" in *"${code} "*) ok "t62c exit $code is in the enumerated list";; *) nok "t62c exit $code is MISSING from the enumerated list" ;; esac
    done
  else ok "t62c the writer entry is not in this tree: census skipped"; fi
  rm_shims
}
ALL="t01_fresh_install t02_idempotent t03_uptodate_no_update t04_behind_update_paths t05_missing_files_only_existing_parents t06_prepend_preserves t07_existing_inheritance_untouched t08_nongit t09_pipe_and_subdir t10_truncation t11_indexing t12_no_index_on_failed_verification t13_dry_run t14_no_secrets t15_determinism t16_mirrors_offline t17_refuse_constitution_repo t18_modes t19_existing_other_path t20_install_sh t21_table_parity t22_real_scripts t22b_standin_hook_installer t23_target_ahead_of_tag t24_real_update_sh t25_identity t26_url_credentials t28_symlinked_carrier t29_stdin_not_blocking t30_staging t31_ambient_mode t32_pointer_resolves t33_carrier_list t34_bom_and_endings t35_install_version_message t36_verification_is_real t37_pipe_drain t38_ref_target t36b_declared_unreachable t25b_unused_lookalike t39_vendored_copy t40_identity_by_content t41_inherit_structural t42_ref_branch_is_remote t43_url_and_ref_dash t44_force_never_overrides t45_symlink_order t46_fresh_ref t47_manifest_truthful t48_no_hook_both_paths t49_foreign_submodule_left_alone t50_insecure_refused t51_sigterm_reaches_child t52_site_census t53_c1_preexisting_never_deleted t53b_rollback_provenance_fails_closed t54_i1_identity_gate t55_i2_stale_block t56_i3_orphan_gitlink_not_staged t56b_n1_local_tag_is_not_a_remote t56c_on_remote_unit t57_i4_codegraph_waits_and_is_honest t58_m2_signals_clean_up t59_i1_update_swaps_content t60_m4_failed_add_leaves_nothing t61_empty_dir_is_not_a_repository_to_protect t62_writer_capability_prob_and_exit_codes"
for t in $ALL; do
  short="${t%%_*}"
  if [ -n "${SETUP_TESTS:-}" ]; then case " $SETUP_TESTS " in *" $short "*) ;; *) continue ;; esac; fi
  "$t"
done
finish
