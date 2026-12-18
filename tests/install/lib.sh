#!/usr/bin/env bash
# tests/install/lib.sh — shared helpers for the installer test suite (sourced, never executed).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# Sandbox creation (explicit `mktemp -d`, cleaned with safe_rm_rf restricted to the sandbox),
# git isolation (GIT_CONFIG_GLOBAL points into the sandbox, system config ignored), assertion
# counters, and make_upstream: a REAL local bare clone of this repository acting as the upstream,
# plus one test commit that carries the CURRENT working-tree installer/updater scripts and
# clearly labelled TEST FIXTURE prompt files, tagged helixconstitution-v999.0 (newest tag).
#
# ── Safety ────────────────────────────────────────────────────────────────
#   * Tests that source tests/lib/hermetic_home.sh get a sandbox HOME (hh_init); the real HOME is never written; the real repository is only read
#     (git clone --bare is a read of the source repository).
#   * Every recursive delete goes through safe_rm_rf with SAFE_RM_ALLOWED_ROOTS set to the sandbox.
#   * Jev is disabled (CONSTITUTION_JEV_HOOK=off) for everything spawned here.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
INSTALLER="$REPO/scripts/install_constitution.sh"
UPDATER="$REPO/scripts/update_constitution.sh"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"
export CONSTITUTION_JEV_HOOK=off
# F-S1-12: the post-pull hook's STEP 5e runs the full §11.4.32 rules sweep by DEFAULT (documented in scripts/post_update_hook.sh:
# CONSTITUTION_RULES_SWEEP=full|rules-only|off). The install tests do not test the sweep and the full sweep takes longer than their
# timeouts (300 s / 600 s), so they run the documented `rules-only` mode (the hook then reports PARTIAL, never PASS). The hook's own
# default is untouched; a caller may still override this variable. OWED: one dedicated test with a full-sweep budget.
export CONSTITUTION_RULES_SWEEP="${CONSTITUTION_RULES_SWEEP:-rules-only}"
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=installer-test GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=installer-test GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_TERMINAL_PROMPT=0
unset ANTHROPIC_API_KEY 2>/dev/null || true

T_PASS=0; T_FAIL=0; T_NAME="${T_NAME:-install-tests}"
ok()   { T_PASS=$((T_PASS+1)); printf '  ok   %s\n' "$*"; }
nok()  { T_FAIL=$((T_FAIL+1)); printf '  FAIL %s\n' "$*"; }
check() { # description command... — passes when the command exits 0
  local d="$1"; shift
  if "$@"; then ok "$d"; else nok "$d"; fi
}
eq() { # description expected actual
  if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2] got [$3])"; fi
}
# finish — print the tally; non-zero iff any assertion failed. T_MIN_ASSERTIONS (opt-in per suite,
# default 0 = off) is an assertion floor: a suite that runs FEWER assertions than it declares has lost
# coverage and must FAIL, never print a green tally. A non-numeric value is a config error and fails loudly.
finish() {
  local _min="${T_MIN_ASSERTIONS:-0}" _ran=$((T_PASS + T_FAIL))
  case "$_min" in
    ''|*[!0-9]*) printf '  FAIL T_MIN_ASSERTIONS is not a non-negative integer: [%s]\n' "$_min"; T_FAIL=$((T_FAIL + 1)) ;;
    *) if [ "$_min" -gt 0 ] && [ "$_ran" -lt "$_min" ]; then
         printf '  FAIL assertion floor: %d assertion(s) ran, %d required (T_MIN_ASSERTIONS)\n' "$_ran" "$_min"
         T_FAIL=$((T_FAIL + 1))
       fi ;;
  esac
  printf '%s: PASS %d FAIL %d\n' "$T_NAME" "$T_PASS" "$T_FAIL"
  [ "$T_FAIL" -eq 0 ]
}

new_sandbox() {
  SB="$(mktemp -d "${TMPDIR:-/tmp}/helix-install-test.XXXXXX")" || { echo "mktemp failed" >&2; exit 2; }
  export SAFE_RM_ALLOWED_ROOTS="$SB"
  export GIT_CONFIG_GLOBAL="$SB/gitconfig"
  printf '[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n' >"$GIT_CONFIG_GLOBAL"
  trap 'cleanup_sandbox' EXIT
  # Never let a test run the installer against the repository the suite was started from: every suite
  # works from inside the sandbox, and git may not discover a repository above it.
  export GIT_CEILING_DIRECTORIES="$(dirname "$SB")"
  cd "$SB" || exit 2
}
cleanup_sandbox() {
  [ -n "${SB:-}" ] && [ -d "$SB" ] || return 0
  chmod -R u+w "${SB:?}" 2>/dev/null || true
  safe_rm_rf "${SB:?}"
}

# make_upstream DIR — DIR/upstream.git (bare, real clone of this repo) + DIR/upwork (work clone).
# A SHALLOW source, or a PARTIAL one (any promisor remote, extensions.partialClone, or a partial-clone filter
# on any remote), is refused: a bare upstream cloned from it is incomplete too, and every blobless installer
# clone of it then lazily fetches missing objects back through the same chain, recursively, which set off a
# runaway process storm on the review host (fixer round 2, F6). Every clone is time-bounded.
_bounded_git() { timeout -k 5 "${HELIX_TEST_GIT_TIMEOUT:-300}" git "$@"; }
# _partial_refused LINES — status 0 (refuse) when the `git config --get-regexp` LINES name a partial clone:
#   extensions.partialclone (any value), remote.*.partialclonefilter (any value), remote.*.promisor that is not
#   false (false/no/off/0 or an empty value are false; a value-less key is true), or any line it cannot parse.
# Pure bash over a here-string: the old `printf | grep -Eqi` under `set -o pipefail` returned 141 when grep stopped
# reading early (a match near the top of a large config), and the `||` turned that 141 into "not partial": the guard
# accepted the very input it exists to refuse (review round 3, F4; host safety, a runaway lazy-fetch storm).
# Keys are compared case-insensitively (git prints section and variable names in lower case; the remote name keeps
# its case). A value that itself holds ".promisor" can only make the guard refuse more, never less.
_partial_refused() {
  local line lc v
  while IFS= read -r line || [ -n "$line" ]; do
    [ -n "$line" ] || continue
    lc="${line,,}"
    if [[ "$lc" =~ ^extensions\.partialclone(\ |$) ]] || [[ "$lc" =~ ^remote\..*\.partialclonefilter(\ |$) ]]; then
      return 0
    elif [[ "$lc" =~ ^remote\..*\.promisor(\ (.*))?$ ]]; then
      [ -n "${BASH_REMATCH[1]}" ] || return 0   # value-less key: a boolean true
      v="${BASH_REMATCH[2]}"
      case "$v" in false|no|off|0|"") ;; *) return 0 ;; esac
    else
      return 0                                   # a line we cannot read is never clean
    fi
  done <<<"$1"
  return 1
}
_refuse_shallow() {  # _refuse_shallow GIT_DIR_OR_WORKTREE LABEL
  local sh pc rc
  sh="$(git -C "$1" rev-parse --is-shallow-repository 2>/dev/null)" || { echo "make_upstream: cannot inspect $2 ($1)" >&2; return 1; }
  # every remote, not only origin (review round 2, m-5); config --get-regexp exits 1 when nothing matches
  pc="$(git -C "$1" config --get-regexp '^(remote\..*\.(promisor|partialclonefilter)|extensions\.partialclone)$' 2>/dev/null)"; rc=$?
  if [ "$rc" -gt 1 ]; then echo "make_upstream: cannot read the config of $2 ($1)" >&2; return 1; fi
  if [ "$sh" != false ] || _partial_refused "$pc"; then
    echo "make_upstream: refusing a shallow or partial $2 ($1): clone the repository in full first" >&2
    return 1
  fi
}
make_upstream() {
  local d="${1:?}"
  if [ -n "${HELIX_TEST_UPSTREAM_SEED:-}" ] && [ -d "$HELIX_TEST_UPSTREAM_SEED/upstream.git" ]; then
    _refuse_shallow "$HELIX_TEST_UPSTREAM_SEED/upstream.git" "seed upstream" || return 1
    _bounded_git clone -q --bare "$HELIX_TEST_UPSTREAM_SEED/upstream.git" "$d/upstream.git" || return 1
  else
    _refuse_shallow "$REPO" "source repository" || return 1
    _bounded_git clone -q --bare --no-recurse-submodules "$REPO" "$d/upstream.git" || return 1
    git -C "$d/upstream.git" remote remove origin 2>/dev/null || true
  fi
  _refuse_shallow "$d/upstream.git" "fixture upstream" || return 1
  # serve partial clones like GitHub/GitLab do (the installer clones blobless)
  git -C "$d/upstream.git" config uploadpack.allowFilter true || return 1
  # The upstream main IS the commit under test: REPO's checked-out HEAD, whatever branch REPO is on.
  # (a checkout on a vehicle branch made every `push origin main` below fail with "src refspec main does not match";
  # and keeping a pre-existing local main put main's tree, not the commit under review, under the fixture commit:
  # review F8, section 11.4.108 / 11.4.200). update-ref is unconditional; the seed path keeps its own main.
  if [ -z "${HELIX_TEST_UPSTREAM_SEED:-}" ] || [ ! -d "$HELIX_TEST_UPSTREAM_SEED/upstream.git" ]; then
    local under_test
    under_test="$(git -C "$REPO" rev-parse --verify -q 'HEAD^{commit}')" || return 1
    git -C "$d/upstream.git" cat-file -e "$under_test^{commit}" || return 1
    git -C "$d/upstream.git" update-ref refs/heads/main "$under_test" || return 1
  fi
  git -C "$d/upstream.git" symbolic-ref HEAD refs/heads/main || return 1
  _bounded_git clone -q "$d/upstream.git" "$d/upwork" || return 1
  if [ -z "${HELIX_TEST_UPSTREAM_SEED:-}" ] || [ ! -d "$HELIX_TEST_UPSTREAM_SEED/upstream.git" ]; then
    # the clone carries the REAL follow-ups; drop them so the run depends only on the labelled fixtures below
    # (real-repo state must never change the follow-up count the tests assert)
    git -C "$d/upwork" rm -rq --ignore-unmatch docs/prompts/setup/followups || return 1
    mkdir -p "$d/upwork/scripts" "$d/upwork/docs/prompts/setup/followups"
    cp "$INSTALLER" "$d/upwork/scripts/install_constitution.sh"
    cp "$UPDATER" "$d/upwork/scripts/update_constitution.sh"
    # no chmod here: cp keeps the shipped mode, and the shipped scripts MUST be 100755 (CM-INSTALLER-SCRIPT-MODES);
    # a chmod would hide a 644 regression that dirties every consumer submodule after the post-update hook
    cat >"$d/upwork/docs/prompts/setup/latest.md" <<'EOF'
# TEST FIXTURE setup prompt (written by tests/install/lib.sh; not the real prompt)

## PROMPT

```text
TEST FIXTURE PROMPT: wire this project to submodules/constitution.
```
EOF
    cat >"$d/upwork/docs/prompts/setup/followups/01_fixture_check.md" <<'EOF'
---
title: TEST FIXTURE follow-up one
requires_previous_success: true
---
TEST FIXTURE FOLLOWUP ONE
EOF
    cat >"$d/upwork/docs/prompts/setup/followups/02_fixture_second.md" <<'EOF'
---
title: TEST FIXTURE follow-up two
requires_previous_success: true
---
TEST FIXTURE FOLLOWUP TWO
EOF
    git -C "$d/upwork" add -f scripts/install_constitution.sh scripts/update_constitution.sh docs/prompts/setup || return 1
    git -C "$d/upwork" commit -q -m "test: installer under test + labelled prompt fixtures" || return 1
    git -C "$d/upwork" tag -a helixconstitution-v999.0 -m "test tag" || return 1
    git -C "$d/upwork" push -q origin main helixconstitution-v999.0 || return 1
  fi
}

# advance_upstream DIR TAG — one more commit on main, annotated tag TAG, pushed to the bare upstream.
advance_upstream() {
  local d="${1:?}" tag="${2:?}"
  git -C "$d/upwork" pull -q --ff-only origin main || return 1
  printf 'advance %s\n' "$tag" >>"$d/upwork/docs/prompts/setup/advance_marker.txt"
  git -C "$d/upwork" add -f docs/prompts/setup/advance_marker.txt
  git -C "$d/upwork" commit -q -m "test: advance $tag" || return 1
  git -C "$d/upwork" tag -a "$tag" -m "$tag" || return 1
  git -C "$d/upwork" push -q origin main "$tag" || return 1
}

# new_project DIR — a consumer git repo with one commit.
new_project() {
  local p="${1:?}"
  mkdir -p "$p" && git -C "$p" init -q && printf '# demo project\n' >"$p/README.md" \
    && git -C "$p" add README.md && git -C "$p" commit -q -m init
}

# tree_fingerprint DIR — sha256 over every path + content + mode (including .git), sorted.
tree_fingerprint() { # DIR [worktree] — "worktree" skips .git and .constitution-install-backup at top level
  python3 -I - "${1:?}" "${2:-all}" <<'PY'
import hashlib, os, stat, sys
root = sys.argv[1]; mode = sys.argv[2]; h = hashlib.sha256()
for dp, dns, fns in os.walk(root):
    if mode == "worktree" and dp == root:
        dns[:] = [d for d in dns if d not in (".git", ".constitution-install-backup")]
    dns.sort()
    for n in sorted(dns + fns):
        p = os.path.join(dp, n); rel = os.path.relpath(p, root)
        st = os.lstat(p)
        h.update(rel.encode() + b"\0" + oct(st.st_mode).encode() + b"\0")
        if stat.S_ISREG(st.st_mode):
            with open(p, "rb") as f: h.update(hashlib.sha256(f.read()).digest())
        elif stat.S_ISLNK(st.st_mode):
            h.update(os.readlink(p).encode())
print(h.hexdigest())
PY
}

# project_state DIR — logical state: worktree fingerprint + HEAD + index + porcelain status.
project_state() {
  local p="${1:?}"
  { tree_fingerprint "$p" worktree; git -C "$p" rev-parse HEAD 2>/dev/null; git -C "$p" ls-files -s 2>/dev/null;
    git -C "$p" --no-optional-locks status --porcelain 2>/dev/null; } | sha256sum | cut -c1-64
}
tagsha() { git -C "${1:?}/upstream.git" rev-parse "${2:?}^{commit}"; }
gitlink() { git -C "${1:?}" ls-files -s -- "${2:-submodules/constitution}" | awk '$1=="160000"{print $2}'; }
report_field() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); v=d
for k in sys.argv[2].split("."): v=v[k]
print(v if not isinstance(v,bool) else str(v).lower())' "${1:?}" "${2:?}"; }

# run_installer PROJECT ARGS... — real installer, non-interactive, setup + Jev off; output in $OUT, rc in $RC.
run_installer() {
  local p="${1:?}"; shift
  OUT="$(cd "$p" && bash "$INSTALLER" "$@" 2>&1)"; RC=$?
}
