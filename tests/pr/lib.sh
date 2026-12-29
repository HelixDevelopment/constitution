# shellcheck shell=bash
# shellcheck disable=SC2034  # sourced: PT_* results are read by the test files
# tests/pr/lib.sh -- shared helpers of the pull-request delivery engine tests.
# Sourced by tests/pr/test_*.sh; never executed on its own.
#
# CLASS (section 11.4.289(C)(2)): gate-logic / unit test support. The shims in tests/pr/fixtures/bin imitate
# the `gh`, `glab` and `curl` command lines by replaying a JSON scenario (tests/pr/fixtures/prfixture.py).
# These tests prove how scripts/pr/pr_deliver.sh DECIDES on given provider answers; they never prove that a
# real forge works. Every stub run is PROVISIONAL (section 11.4.297(G)).
#
# Provides
#   pt_init                      sandbox + counters + EXIT trap
#   pt_scenario JSON             write the scenario, reset counters and the request log
#   pt_repo                      a throwaway git repository with a local bare repository as the remote
#                                (fully offline: the "provider" git side is real git over file://)
#   pt_run ARGS...               run the engine, sets PT_RC PT_OUT PT_ERR
#   pt_log                       the request log, one JSON object per line
#   pt_requests                  the request log as "tool:argv" lines
#   pt_calls TOOL                number of invocations of TOOL
#   pt_called TOOL SUBSTRING     true when TOOL was invoked with SUBSTRING
#   pt_ok/pt_no/pt_eq/pt_has/pt_lacks   assertions
#   pt_done                      summary + exit status
#   PT_UNDER_TEST                engine path override (the mutation suite uses it)

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
PT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PT_ENGINE="${PT_UNDER_TEST:-$PT_ROOT/scripts/pr/pr_deliver.sh}"
PT_FIXBIN="$PT_ROOT/tests/pr/fixtures/bin"
PT_PASS=0 PT_FAIL=0 PT_SBX="" PT_RC=0 PT_OUT="" PT_ERR=""

pt_init() {
  PT_SBX="$(mktemp -d "${TMPDIR:-/tmp}/prtest.XXXXXX")" || { echo "cannot create sandbox"; exit 3; }
  : "${PT_SBX:?}"
  mkdir -p "$PT_SBX/home" "$PT_SBX/state" "$PT_SBX/work"
  PT_WORK="$PT_SBX/work"
  PT_CFG="$PT_SBX/delivery.conf"
  PT_JOURNAL_DIR="$PT_SBX/state/pr"
  trap pt_cleanup EXIT
}

pt_cleanup() {
  # guarded delete: only the sandbox this test created (a mktemp child of TMPDIR with our prefix)
  case "${PT_SBX:-}" in
    */prtest.??????) rm -rf -- "${PT_SBX:?}" ;;
  esac
}

# pt_scenario_file NAME: install the scenario tests/pr/fixtures/scenarios/NAME.json; clears counters + log
pt_scenario_file() {
  local src="$PT_ROOT/tests/pr/fixtures/scenarios/$1.json"
  [ -r "$src" ] || { echo "missing scenario fixture: $src"; exit 3; }
  cp "$src" "$PT_SBX/scenario.json"
  rm -f -- "$PT_SBX/scenario.json.counters"
  : >"$PT_SBX/requests.log"
}

# pt_scenario JSON_TEXT: (re)write the replay scenario; clears the counters and the request log
pt_scenario() {
  printf '%s' "$1" >"$PT_SBX/scenario.json"
  rm -f -- "$PT_SBX/scenario.json.counters"
  : >"$PT_SBX/requests.log"
}

# pt_setenv NAME=VALUE ...: the extra environment for the NEXT pt_run only (kept here so a test file never
# assigns an array its own text cannot read; pt_run applies it with `env`)
pt_setenv() { PT_ENV=("$@"); }
pt_unsetenv() { unset PT_ENV; }

# pt_repo [--branch-main] : create <sbx>/work (a clone of a local bare remote) and cd nowhere
#   <sbx>/remote.git is the bare "provider" repository carrying branch `main`
pt_repo() {
  local bare="$PT_SBX/remote.git" seed="$PT_SBX/seed"
  git init -q --bare -b main "$bare" >/dev/null 2>&1 || { echo "git init --bare failed"; exit 3; }
  mkdir -p "$seed"
  git -C "$seed" init -q -b main >/dev/null 2>&1
  git -C "$seed" config user.email pr@example.invalid
  git -C "$seed" config user.name pr-test
  printf 'seed\n' >"$seed/README.md"
  git -C "$seed" add README.md >/dev/null 2>&1
  git -C "$seed" commit -q -m "seed" >/dev/null 2>&1
  git -C "$seed" remote add pr_remote "$bare"
  git -C "$seed" push -q pr_remote main >/dev/null 2>&1
  git clone -q "$bare" "$PT_SBX/work" >/dev/null 2>&1
  git -C "$PT_SBX/work" config user.email pr@example.invalid
  git -C "$PT_SBX/work" config user.name pr-test
  # The "provider" is a LOCAL bare repository, but the engine derives the provider from the remote URL. The
  # tests therefore give the remote a real forge URL and let git rewrite it to the local path at transport
  # time (`url.<base>.insteadOf`). Both halves stay honest: the engine sees the URL a consumer would configure,
  # and nothing leaves the sandbox -- no socket, no network, no account.
  _pt_forge_rewrites "$PT_SBX/work" "$bare"
  git -C "$PT_SBX/work" remote add pr_remote "https://github.com/owner/repo.git"
  PT_WORK="$PT_SBX/work"
  PT_BARE="$bare"
}

# _pt_forge_rewrites REPO BARE: point every forge host this suite uses at the local bare repository
_pt_forge_rewrites() {
  local repo="$1" bare="$2" u
  for u in https://github.com/owner/repo.git \
           https://gitlab.com/owner/repo.git \
           https://codeberg.org/owner/repo.git \
           https://git.example.invalid/owner/repo.git; do
    git -C "$repo" config --add "url.${bare}.insteadOf" "$u"
  done
}

# pt_set_remote_url URL: change the pr_remote URL (the rewrite keeps it local)
pt_set_remote_url() { git -C "${PT_WORK:-$PT_SBX/work}" remote set-url pr_remote "$1" >/dev/null 2>&1; }

# pt_base_conf: write a minimal valid delivery.conf pointing at the sandbox remote
pt_base_conf() {
  cat >"$PT_CFG" <<EOF
decision_id=OPD-TEST-PR
decision_date=2026-11-16
mode=pr
base=main
pr_remote=pr_remote
pr_repository=owner/repo
branch_prefix=task
pr_reviewers=reviewer-one
pr_assignees=author-agent
landing_form=merge-commit
merger=author-agent
protected_branches=main
author_only_reviewer_policy=report-and-merge
direct_push_guard=off
evidence_dir=docs/qa
merge_window_hours=24
go_record_location=pr-comment
review_fanout_min=2
approval_mode=review-comment
review_substrate=opus-xhigh
precheck_required=off
EOF
}

# pt_run ARGS...: run the engine hermetically (fixture bin first on PATH, empty environment)
#   extra environment words: PT_ENV=(NAME=value ...) ; PT_CWD overrides the working directory
pt_run() {
  local envw=()
  [ "${#PT_ENV[@]}" -gt 0 ] 2>/dev/null && envw=("${PT_ENV[@]}")
  local eng="${PT_UNDER_TEST:-$PT_ENGINE}"
  ( cd "${PT_CWD:-$PT_WORK}" && exec env -i \
      PATH="${PT_BINDIR:-$PT_FIXBIN}:/usr/local/bin:/usr/bin:/bin" \
      HOME="$PT_SBX/home" TMPDIR="$PT_SBX" \
      PR_FIXTURE_SCENARIO="$PT_SBX/scenario.json" \
      PR_FIXTURE_LOG="$PT_SBX/requests.log" \
      PR_FIXTURE_COUNTERS="$PT_SBX/scenario.json.counters" \
      PR_DELIVERY_CONF="${PT_CONF_OVERRIDE:-$PT_CFG}" \
      PR_JOURNAL_DIR="$PT_JOURNAL_DIR" \
      GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/bin/true GCM_INTERACTIVE=never \
      SSH_ASKPASS=/bin/true GIT_SSH_COMMAND=/bin/false \
      "${envw[@]}" \
      bash "$eng" "$@" ) >"$PT_SBX/out" 2>"$PT_SBX/err" </dev/null
  PT_RC=$?
  PT_OUT="$(cat "$PT_SBX/out")"
  PT_ERR="$(cat "$PT_SBX/err")"
}

# pt_journal_seed TASK STATE [k=v ...]: write a journal the engine can resume from, as an interrupted run would
pt_journal_seed() {
  local task="$1" state="$2" d
  shift 2 || true
  d="$PT_JOURNAL_DIR"
  mkdir -p "$d"
  local line at kv
  at="2026-12-04T00:00:00Z"
  line="{\"at\":\"$at\",\"state\":\"$state\""
  for kv in "$@"; do line="$line,\"${kv%%=*}\":\"${kv#*=}\""; done
  line="$line}"
  printf '%s\n' "$line" >>"$d/$task.jsonl"
  printf '%s\n' "$line" >"$d/$task.state"
}

# pt_lock_dir KEY: the lock path the engine computes for the sandbox journal
pt_lock_dir() { printf '%s/.locks/%s.lock' "$PT_JOURNAL_DIR" "$1"; }

pt_requests() { sed -e 's/^{"argv": //' -e 's/, "joined".*//' -e 's/^"tool": "//' "$PT_SBX/requests.log" 2>/dev/null | sed 's/", "/ /g; s/"//g'; }

pt_calls() { # pt_calls TOOL
  local n=0 l
  while IFS= read -r l; do case "$l" in *"\"tool\": \"$1\""*) n=$((n + 1)) ;; esac; done <"$PT_SBX/requests.log"
  printf '%s' "$n"
}

pt_called() { # pt_called TOOL SUBSTRING (the substring is matched against the argv with its separators flattened)
  local l norm
  while IFS= read -r l; do
    case "$l" in *"\"tool\": \"$1\""*) : ;; *) continue ;; esac
    # the log holds the argv as JSON (`["pr", "create", ...]`), so a substring with a space in it can never match
    # the raw line. Flattening the separators is what makes `pr create` findable at all -- without it every
    # assertion about a multi-word command silently reported "never called".
    norm="$(printf '%s' "$l" | sed -e 's/", "/ /g' -e 's/"//g')"
    case "$norm" in *"$2"*) return 0 ;; esac
  done <"$PT_SBX/requests.log"
  return 1
}

pt_journal() { # pt_journal [TASK] -> the journal file of the sandbox
  find "$PT_JOURNAL_DIR" -name '*.jsonl' 2>/dev/null | head -1
}

pt_journal_states() { # the ordered list of state= values in the journal
  local f
  f="$(pt_journal)"
  [ -n "$f" ] || return 0
  sed -n 's/.*"state":"\([a-z_]*\)".*/\1/p' "$f"
}

# ---- assertions ----------------------------------------------------------------------------------------
pt_ok() { # pt_ok LABEL ACTUAL EXPECTED
  if [ "$2" = "$3" ]; then PT_PASS=$((PT_PASS + 1)); else
    PT_FAIL=$((PT_FAIL + 1)); printf 'FAIL %s: expected [%s] got [%s]\n' "$1" "$3" "$2"
    printf '     stdout: %s\n     stderr: %s\n' "$(printf '%s' "$PT_OUT" | tr '\n' '|' | cut -c1-400)" "$(printf '%s' "$PT_ERR" | tr '\n' '|' | cut -c1-400)"
  fi
}
pt_no() { pt_ok "$1" "$2" 0; }
pt_has() { case "$2" in *"$3"*) PT_PASS=$((PT_PASS + 1)) ;; *) PT_FAIL=$((PT_FAIL + 1)); printf 'FAIL %s: output lacks [%s]\n     got: %s\n' "$1" "$3" "$(printf '%s' "$2" | tr '\n' '|' | cut -c1-600)" ;; esac; }
pt_lacks() { case "$2" in *"$3"*) PT_FAIL=$((PT_FAIL + 1)); printf 'FAIL %s: output must not carry [%s]\n' "$1" "$3" ;; *) PT_PASS=$((PT_PASS + 1)) ;; esac; }
pt_eq() { pt_ok "$1" "$2" "$3"; }

# pt_done NAME — print the tally; non-zero iff any assertion failed. T_MIN_ASSERTIONS (opt-in per suite,
# default 0 = off) is an assertion floor: a suite that runs FEWER assertions than it declares has lost
# coverage and must FAIL, never print a green tally. A non-numeric value is a config error and fails loudly.
pt_done() { # pt_done NAME
  local _min="${T_MIN_ASSERTIONS:-0}" _ran=$((PT_PASS + PT_FAIL))
  case "$_min" in
    ''|*[!0-9]*) printf 'FAIL T_MIN_ASSERTIONS is not a non-negative integer: [%s]\n' "$_min"; PT_FAIL=$((PT_FAIL + 1)) ;;
    *) if [ "$_min" -gt 0 ] && [ "$_ran" -lt "$_min" ]; then
         printf 'FAIL assertion floor: %d assertion(s) ran, %d required (T_MIN_ASSERTIONS)\n' "$_ran" "$_min"
         PT_FAIL=$((PT_FAIL + 1))
       fi ;;
  esac
  printf '%s: %d passed, %d failed\n' "${1:-suite}" "$PT_PASS" "$PT_FAIL"
  [ "$PT_FAIL" -eq 0 ] || return 1
  return 0
}
