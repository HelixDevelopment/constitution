#!/usr/bin/env bash
# scripts/sync/verify_unmerged_have_prs.sh -- §11.4.302(E) read-only proof that no change sits outside `main` without a pull request.
#
# PURPOSE  §11.4.302 says every change reaches `main` through a pull request, in the project root and in every own-org
#   submodule. A change that was pushed to a branch and then forgotten (no pull request, never merged) is exactly the
#   "left behind" state the anchor forbids. This script reads the LIVE branch heads of one remote of one repository with
#   `git ls-remote --heads`, and classifies every branch other than the base branch:
#     MERGED   its tip is contained in the remote base tip (nothing outside main; the branch is only stale)
#     OPEN-PR  its tip is not in main and an OPEN pull request has exactly this branch as its head
#     EXEMPT   its tip is not in main and a row of --exempt matches it (glob) with a non-empty reason
#     NO-PR    its tip is not in main, no open pull request, no exemption  -> a §11.4.302 finding
#     UNKNOWN  its tip object is not in the local object store, so containment cannot be decided (fetch first)
#   It never fetches, pushes, commits, creates or edits a pull request, or changes any ref.
#
# USAGE  verify_unmerged_have_prs.sh [--repo DIR] [--remote NAME] [--branch main]
#          (--prs-file FILE | --gh OWNER/NAME) [--exempt FILE] [--timeout SEC] [--quiet] [-h|--help]
#   --repo DIR      the local repository whose object store decides containment (default: the current directory)
#   --remote NAME   the remote whose live heads are read (default: origin)
#   --branch B      the base branch (default: main); its live tip must be in the local object store
#   --prs-file F    the open pull requests as DATA: one head branch name per line ('#' comments and blank lines ignored),
#                   e.g. the output of `gh pr list -R OWNER/NAME --state open --limit 1000 --json headRefName --jq '.[].headRefName'`
#   --gh OWNER/NAME read the open pull requests live with that gh command (a gh failure is exit 2, never "no PRs")
#   --exempt FILE   TSV `<branch glob>\t<reason>` (a recorded disposition: a preserved wip ref, a branch closed with a
#                   reason); a row with an empty reason or no TAB makes the run exit 2 and the row is ignored
#   --timeout SEC   bound of the ls-remote and gh calls (default 25)
#   --quiet         print only the non-clean rows and the RESULT line
# EXIT  0 every branch MERGED, OPEN-PR or EXEMPT · 1 at least one NO-PR · 2 could not determine (an unreachable remote,
#   no base branch on the remote, a base or branch tip missing locally, a bad exemption row, a missing PR list, a gh
#   failure, a usage error) -- 2 is NEVER a pass; precedence: 1 outranks 2 outranks 0.
# SAFETY  read-only: only `git ls-remote`, `git cat-file -e`, `git merge-base --is-ancestor`, `git rev-parse`, and with
#   --gh one `gh pr list` (GET). Output never carries a credential: userinfo is stripped from every printed URL.
# PAIRED TEST  scripts/gates/cm_unmerged_have_prs_mutation_test.sh (§1.1).
# Classification: universal (§11.4.17) -- no project, account or host literal.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE; do unset "$_ge_v"; done
set -u

REPO="."; REMOTE=origin; BASE=main; PRS_FILE=""; GH_REPO=""; EXEMPT=""; TIMEOUT=25; QUIET=0
need() { [ "$1" -ge 2 ] || { echo "verify_unmerged_have_prs: option needs a value" >&2; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) need $#; REPO="$2"; shift 2 ;;
    --remote) need $#; REMOTE="$2"; shift 2 ;;
    --branch) need $#; BASE="$2"; shift 2 ;;
    --prs-file) need $#; PRS_FILE="$2"; shift 2 ;;
    --gh) need $#; GH_REPO="$2"; shift 2 ;;
    --exempt) need $#; EXEMPT="$2"; shift 2 ;;
    --timeout) need $#; TIMEOUT="$2"; case "$TIMEOUT" in ''|*[!0-9]*|0) echo "verify_unmerged_have_prs: --timeout must be a positive integer" >&2; exit 2;; esac; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    -h|--help) sed -n '2,36p' "$0"; exit 0 ;;
    *) echo "verify_unmerged_have_prs: unknown argument: $1" >&2; exit 2 ;;
  esac
done
if [ -n "$PRS_FILE" ] && [ -n "$GH_REPO" ]; then echo "verify_unmerged_have_prs: --prs-file and --gh are exclusive" >&2; exit 2; fi
if [ -z "$PRS_FILE" ] && [ -z "$GH_REPO" ]; then echo "verify_unmerged_have_prs: one of --prs-file or --gh is required (no PR list is never 'no PRs')" >&2; exit 2; fi
git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 || { echo "verify_unmerged_have_prs: not a git repository: $REPO" >&2; exit 2; }

F1=0; F2=0
strip_userinfo() { sed -E 's#(://)[^/@]*@#\1#'; }
say() { # say <verdict> <branch> <text>
  case "$1" in MERGED|OPEN-PR|EXEMPT) [ "$QUIET" = 1 ] && return 0 ;; esac
  printf '%-8s %s %s\n' "$1" "$2" "$3"
}

# ---- the open pull requests -------------------------------------------------------------------------------------
PRS=$(mktemp) || exit 2; trap 'rm -f "$PRS"' EXIT
if [ -n "$GH_REPO" ]; then
  if ! timeout "$TIMEOUT" gh pr list -R "$GH_REPO" --state open --limit 1000 --json headRefName --jq '.[].headRefName' > "$PRS" 2>/dev/null; then
    echo "UNKNOWN  (pull requests) gh pr list -R $GH_REPO failed: the open pull requests cannot be read"; F2=$((F2+1)); : > "$PRS"
  fi
else
  if [ ! -r "$PRS_FILE" ]; then echo "UNKNOWN  (pull requests) PR list not readable: $PRS_FILE"; F2=$((F2+1)); : > "$PRS"
  else grep -v -E '^[[:space:]]*(#|$)' "$PRS_FILE" | sed -E 's/[[:space:]]+$//' > "$PRS"; fi
fi

# ---- exemptions ---------------------------------------------------------------------------------------------------
EX_GLOBS=(); EX_REASONS=()
if [ -n "$EXEMPT" ]; then
  if [ ! -r "$EXEMPT" ]; then echo "UNKNOWN  (exemptions) not readable: $EXEMPT"; F2=$((F2+1))
  else
    n=0
    while IFS= read -r line || [ -n "$line" ]; do
      n=$((n+1))
      case "$line" in ''|'#'*) continue ;; esac
      case "$line" in *"$(printf '\t')"*) ;; *) echo "UNKNOWN  (exemptions) line $n has no TAB: ignored"; F2=$((F2+1)); continue ;; esac
      g=${line%%"$(printf '\t')"*}; r=${line#*"$(printf '\t')"}
      if [ -z "$g" ] || [ -z "$(printf '%s' "$r" | tr -d '[:space:]')" ]; then echo "UNKNOWN  (exemptions) line $n has an empty glob or reason: ignored"; F2=$((F2+1)); continue; fi
      EX_GLOBS+=("$g"); EX_REASONS+=("$r")
    done < "$EXEMPT"
  fi
fi

# ---- live heads of the remote ------------------------------------------------------------------------------------
URL=$(git -C "$REPO" remote get-url "$REMOTE" 2>/dev/null | strip_userinfo)
HEADS=$(timeout "$TIMEOUT" git -C "$REPO" ls-remote --heads "$REMOTE" 2>/dev/null); rc=$?
if [ "$rc" -ne 0 ]; then
  echo "UNKNOWN  (remote) $REMOTE ${URL:-} did not answer (ls-remote rc $rc)"
  echo "RESULT: CANNOT-DETERMINE no-pr=$F1 unknown=$((F2+1))"; exit 2
fi
BASE_TIP=$(printf '%s\n' "$HEADS" | awk -v r="refs/heads/$BASE" '$2==r{print $1}')
if [ -z "$BASE_TIP" ]; then
  echo "UNKNOWN  (remote) $REMOTE ${URL:-} has no branch $BASE"
  echo "RESULT: CANNOT-DETERMINE no-pr=$F1 unknown=$((F2+1))"; exit 2
fi
if ! git -C "$REPO" cat-file -e "$BASE_TIP^{commit}" 2>/dev/null; then
  echo "UNKNOWN  $BASE tip $BASE_TIP of $REMOTE is not in the local object store (fetch first)"
  echo "RESULT: CANNOT-DETERMINE no-pr=$F1 unknown=$((F2+1))"; exit 2
fi

TOTAL=0
while read -r tip ref; do
  [ -n "${ref:-}" ] || continue
  b=${ref#refs/heads/}
  [ "$b" = "$BASE" ] && continue
  TOTAL=$((TOTAL+1))
  if ! git -C "$REPO" cat-file -e "$tip^{commit}" 2>/dev/null; then
    say UNKNOWN "$b" "tip $tip not in the local object store: containment cannot be decided (fetch first)"; F2=$((F2+1)); continue
  fi
  if git -C "$REPO" merge-base --is-ancestor "$tip" "$BASE_TIP" 2>/dev/null; then
    say MERGED "$b" "tip $tip is contained in $BASE"; continue
  fi
  if grep -Fxq -- "$b" "$PRS"; then say OPEN-PR "$b" "tip $tip not in $BASE; an open pull request has this head"; continue; fi
  ex=""
  i=0
  while [ "$i" -lt "${#EX_GLOBS[@]}" ]; do
    # shellcheck disable=SC2053 # the glob is DATA and is meant to match as a pattern
    if [[ "$b" == ${EX_GLOBS[$i]} ]]; then ex="${EX_REASONS[$i]}"; break; fi
    i=$((i+1))
  done
  if [ -n "$ex" ]; then say EXEMPT "$b" "tip $tip not in $BASE; exempt: $ex"; continue; fi
  say NO-PR "$b" "tip $tip not in $BASE and no open pull request and no recorded exemption (§11.4.302 finding)"; F1=$((F1+1))
done <<EOF
$HEADS
EOF

if [ "$F1" -gt 0 ]; then echo "RESULT: FINDINGS remote=$REMOTE ${URL:-} branches=$TOTAL no-pr=$F1 unknown=$F2"; exit 1; fi
if [ "$F2" -gt 0 ]; then echo "RESULT: CANNOT-DETERMINE remote=$REMOTE ${URL:-} branches=$TOTAL no-pr=0 unknown=$F2"; exit 2; fi
echo "RESULT: CLEAN remote=$REMOTE ${URL:-} branches=$TOTAL no-pr=0 unknown=0"; exit 0
