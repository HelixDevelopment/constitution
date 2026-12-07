#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_unmerged_have_prs_mutation_test.sh -- §1.1 paired mutation test for scripts/sync/verify_unmerged_have_prs.sh (§11.4.302(E)).
#
# PURPOSE  Proves the verifier is a genuine instrument: a branch whose changes are outside `main` with no open pull request
#   and no recorded exemption MUST give exit 1; an undecidable state (unreachable remote, missing base, a tip that is not
#   in the local object store, a bad exemption row, a missing PR list) MUST give exit 2, never 0; and the clean states
#   (only main, a merged branch, a branch with an open pull request, an exempt branch) MUST give exit 0.
#   Builds throwaway local repositories (a bare "remote" and a work clone) under mktemp; the real repository is never
#   touched. The tool's own logic is under test here; the live proof is the run against the real remotes the anchor asks for.
# USAGE  cm_unmerged_have_prs_mutation_test.sh
# EXIT   0 every case as expected · 1 a case differed · 2 environment failure.
# SIDE-EFFECTS  creates and removes a temp dir (trap-cleaned). No network.
# DEPENDENCIES  bash, git, the sibling tool ../sync/verify_unmerged_have_prs.sh.
# Cross-references: §1.1, §11.4.302, §11.4.297, §11.4.299, §11.4.107(10).
# Classification: universal (§11.4.17).
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); V="$HERE/../sync/verify_unmerged_have_prs.sh"
[ -r "$V" ] || { echo "tool missing: $V" >&2; exit 2; }
command -v git >/dev/null 2>&1 || { echo "git missing" >&2; exit 2; }
T=$(mktemp -d) || exit 2; trap 'rm -rf "${T:?}"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
FAIL=0; PASS=0
expect() { local name="$1" want="$2" got="$3"; if [ "$want" = "$got" ]; then PASS=$((PASS+1)); echo "PASS $name (rc=$got)"; else FAIL=$((FAIL+1)); echo "FAIL $name want=$want got=$got"; fi; }
run() { bash "$V" --repo "$W" --quiet "$@" >/dev/null 2>&1; }
mk() { # fresh bare remote R and work clone W with two commits on main
  rm -rf "${T:?}/r.git" "${T:?}/w" "${T:?}/other"; git init -q --bare -b main "$T/r.git"; git init -q -b main "$T/w"; W="$T/w"
  echo 1 > "$W/f"; git -C "$W" add f; git -C "$W" commit -qm c1; echo 2 >> "$W/f"; git -C "$W" commit -qam c2
  git -C "$W" remote add origin "$T/r.git"; git -C "$W" push -q origin main; : > "$T/prs"; : > "$T/ex"; }
side() { # side <branch> [base]: a commit outside main, pushed as <branch>
  git -C "$W" checkout -q -b "$1" "${2:-main}"; echo "$1" > "$W/s_$(printf '%s' "$1" | tr '/' '_')"; git -C "$W" add -A; git -C "$W" commit -qm "$1"
  git -C "$W" push -q origin "$1"; git -C "$W" checkout -q main; }

mk; run --prs-file "$T/prs"; expect "U1 only main -> 0" 0 $?
mk; git -C "$W" branch old HEAD~1; git -C "$W" push -q origin old; run --prs-file "$T/prs"; expect "U2 branch contained in main -> 0" 0 $?
mk; side feat; run --prs-file "$T/prs"; expect "U3 branch outside main, no PR -> 1" 1 $?
echo feat > "$T/prs"; run --prs-file "$T/prs"; expect "U4 same branch with an open PR -> 0" 0 $?
: > "$T/prs"; printf 'feat\tclosed without merge, recorded decision X\n' > "$T/ex"; run --prs-file "$T/prs" --exempt "$T/ex"; expect "U5 exempt with a reason -> 0" 0 $?
printf 'feat\t \n' > "$T/ex"; run --prs-file "$T/prs" --exempt "$T/ex"; expect "U6 empty-reason exemption on a NO-PR branch -> 1 (1 outranks 2)" 1 $?
echo feat > "$T/prs"; run --prs-file "$T/prs" --exempt "$T/ex"; expect "U7 empty-reason exemption, branch has a PR -> 2" 2 $?
printf 'feat\n' > "$T/ex"; run --prs-file "$T/prs" --exempt "$T/ex"; expect "U8 exemption row without TAB -> 2" 2 $?
mk; git clone -q "$T/r.git" "$T/other"; git -C "$T/other" checkout -q -b far; echo far > "$T/other/g"; git -C "$T/other" add g; git -C "$T/other" commit -qm far; git -C "$T/other" push -q origin far
echo far > "$T/prs"; run --prs-file "$T/prs"; expect "U9 branch tip not in the local store -> 2 (never 0)" 2 $?
side feat; run --prs-file "$T/prs"; expect "U10 NO-PR branch + unknown tip -> 1" 1 $?
mk; git -C "$W" remote set-url origin "$T/nonexistent.git"; run --prs-file "$T/prs"; expect "U11 unreachable remote -> 2" 2 $?
mk; side feat; echo feat > "$T/prs"; run --prs-file "$T/missing_prs"; expect "U12 PR list missing -> 1 or 2, never 0 (NO-PR outranks)" 1 $?
mk; run --prs-file "$T/missing_prs"; expect "U13 PR list missing, only main -> 2" 2 $?
mk; side feature-x; printf 'feature\nfeature-x2\n' > "$T/prs"; run --prs-file "$T/prs"; expect "U14 PR heads 'feature' and 'feature-x2' must not cover branch 'feature-x' (exact whole-line match) -> 1" 1 $?
mk; side wip/preserve-1; printf 'wip/preserve-*\tpreserved ref, recorded decision Y\n' > "$T/ex"; run --prs-file "$T/prs" --exempt "$T/ex"; expect "U15 glob exemption -> 0" 0 $?
mk; rm -rf "${T:?}/r.git"; git init -q --bare -b trunk "$T/r.git"; git -C "$W" push -q origin main:trunk; run --prs-file "$T/prs"; expect "U16 no base branch on the remote -> 2" 2 $?
mk; side feat; run; expect "U17 no PR source given -> 2 (usage)" 2 $?
mk; side feat; run --prs-file "$T/prs" --branch trunk; expect "U18 --branch absent on remote -> 2" 2 $?
mk; side a; side b; echo a > "$T/prs"; run --prs-file "$T/prs"; expect "U19 two branches, one without PR -> 1" 1 $?
echo b >> "$T/prs"; run --prs-file "$T/prs"; expect "U20 two branches, both with PRs -> 0" 0 $?
mk; side feat; echo "# comment" > "$T/prs"; printf '\nfeat   \n' >> "$T/prs"; run --prs-file "$T/prs"; expect "U21 PR list with a comment and trailing spaces -> 0" 0 $?

echo "RESULT: pass=$PASS fail=$FAIL (expected 21)"
[ "$FAIL" -eq 0 ] && [ "$PASS" -eq 21 ] && exit 0
exit 1
