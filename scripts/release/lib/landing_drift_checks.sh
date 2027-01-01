#!/usr/bin/env bash
# scripts/release/lib/landing_drift_checks.sh - the ONE list and runner of the derived-file drift
# checks that every landing path onto main must run (CON-144 recurrence, audit 2026-11-16 F5/F6;
# CON-443). Sourced, never run:
#   scripts/release/land_vehicle.sh        publish step 6b (vehicle bundles, fast-forward or merge)
#   scripts/release/pr_landing_check.sh    the pull-request landing path (section 11.4.297 merges)
# Both call ldc_run, so both run the same checks with the same rules; a new check is added here once.
#
# ldc_run <root> <base> <head> <evidence dir>
#   <root>  a clean working tree whose checked-out commit (refs/heads/main for the lander, a detached
#           HEAD for the PR check) is the landing candidate; the checks run there with --root <root>
#   <base>  the commit main had before the landing; <head> the landing candidate commit
#   A check is REQUIRED when its script is in the tree of <base> or of <head>. A required script that
#   is missing from <head> or from the working tree, a non-zero exit (2 = BLIND included) or a timeout
#   (DRIFT_TIMEOUT seconds) is a FAIL. After the checks the working tree must be clean and the
#   candidate ref must still point at <head>. Results go to <evidence dir>/drift_checks.tsv
#   (check, script, required, rc, result) and each check's output to drift_<check>.log.
#   Returns 0 when every required check passed, 1 otherwise.
# CON-446 round 3 (structural, section 11.4.276(C)): the verdict is produced by the BASE's code, in a child process.
#   ldc_run extracts scripts/ of <base> to a scratch directory and runs <base>'s own scripts/release/lib/ldc_judge.sh from it
#   with a cleared environment; that judge sources <base>'s copy of this library (the check list) and <base>'s
#   scripts/lib/safe_rm.sh and runs <base>'s check scripts. Nothing from the candidate's tree is loaded after the child
#   starts, so a candidate that edits this library, ldc_judge.sh, safe_rm.sh, protected_paths.list or a check script cannot
#   change the verdict (rounds 1 and 2 of CON-446 each found one more member of that class and patched it in place).
#   What stays in-band is the caller and this trampoline: they run from wherever the merging agent or lander started them.
#   The only complete defence there is the capability the process model gives: START pr_landing_check.sh / land_vehicle.sh
#   FROM A CHECKOUT OF main (the trusted base), with --head naming the candidate. ldc_runner_trusted below is a TRIPWIRE for
#   honest drift (a stale or edited running copy), not a defence against a hostile candidate: it compares the running files of
#   LDC_TRUSTED_FILES (this library, the judge, safe_rm.sh, protected_paths.list and the caller) with the base's copies.
#   A path that <base> does not hold is new and is not compared; a base without the judge is the landing that introduces it
#   (the running tree's judge runs, and the log says so). The caller declares itself:
#   LDC_CALLER_FILE  the running calling script;  LDC_CALLER_PATH  its repository-relative path (both required)
# A check script that the candidate CHANGED is judged by the base's copy; when that fails and the candidate's own copy passes,
# the row is FAIL-check-changed (R1B-3); LDC_ACCEPT_CHECK_CHANGES=<check names> accepts a reviewed change (PASS-candidate-check).
# Callbacks the caller must define before calling ldc_run:
#   LDC_GIT   name of a function or command that runs git on <root> (the caller's hardened wrapper)
#   LDC_LOG   name of a function that prints one progress line
#   LDC_REF   the ref that must still equal <head> afterwards (refs/heads/main or HEAD)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

# DRIFT_CHECKS: name|repository-relative script|arguments|closure. The closure is the comma list of repository paths (files or
# directories) the check reads or runs; the judge digests the closure of the base and of the candidate from git objects to decide
# "changed" without executing anything, and stages the closure for the sandboxed run. A path the check needs that is not listed
# is absent from the sandbox, so the check fails (it never reads the candidate working tree). UNCONFIRMED: the two closures below
# are the measured dependencies of today's checks; the staged-mode tests of tests/release/test_con446_structural.sh run them.
DRIFT_CHECKS=(
  "badges|scripts/badges/compute_badges.sh|--check|scripts/badges/,scripts/formats_export_lib.sh"
  "gate-env-allowlist|scripts/gates/cm_gate_env_reads_allowlisted.sh||scripts/gates/cm_gate_env_reads_allowlisted.sh,scripts/gates/lib/gate_env_census.py,scripts/gates/fixtures/gate_env_census/"
)
# acceptance of a changed check is by argument only (NAME@<full id>); the old environment channel is ignored, visibly
if [ -n "${LDC_ACCEPT_CHECK_CHANGES:-}" ]; then
  printf 'WARNING: LDC_ACCEPT_CHECK_CHANGES is ignored; use --accept-check-change NAME@<full id of the reviewed head commit or tree>\n' >&2
fi
unset LDC_ACCEPT_CHECK_CHANGES
DRIFT_TIMEOUT="${DRIFT_TIMEOUT:-900}"   # the operator or a test may shorten it
LDC_SELF="${BASH_SOURCE[0]}"             # the running copy of this library (compared with the base's, ldc_runner_trusted)
LDC_SELF_PATH=scripts/release/lib/landing_drift_checks.sh
# every repository-relative file the runner loads (the files the tripwire compares); a test enumerates the sourced files of the
# runner with a control-needled instrument and asserts each one is in this list (tests/release/test_con446_516_517.sh L22)
LDC_TRUSTED_FILES=(
  scripts/release/lib/landing_drift_checks.sh
  scripts/release/lib/ldc_judge.sh
  scripts/release/lib/ldc_sandbox.sh
  scripts/lib/safe_rm.sh
  scripts/lib/protected_paths.list
)

# CON-446 (producer/verifier, section 11.4.240): a check script runs from the TRUSTED BASE, never from the landing
# candidate (see the header). The extraction uses `git archive`: an export-ignore line in the base's .gitattributes would
# leave that path out, and the check then runs from the candidate only if the base does not hold the path; a base path that
# failed to extract is FAIL-script-missing, never a pass. An unreadable base fails the whole run closed.
ldc_cleanup() { # ldc_cleanup <scratch root>: restore write permission (the trusted tree is read-only) and remove the scratch tree in a SUBSHELL that loads safe_rm.sh from the trusted copy (CON-446 R1B-1); a refusal is said
  local d=${1:?} lib="" f
  chmod -R u+w -- "$d" 2>/dev/null
  if [ -n "${LDC_KEEP_LOGS:-}" ]; then "$LDC_LOG" "scratch kept for inspection (never published): $d"; return 0; fi
  for f in "$d/t/scripts/lib/safe_rm.sh" "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../lib" 2>/dev/null && pwd)/safe_rm.sh"; do
    [ -f "$f" ] && { lib=$f; break; }
  done
  [ -n "$lib" ] || { "$LDC_LOG" "WARNING: no safe_rm.sh to load; the scratch directory $d was left behind"; return 0; }
  # shellcheck disable=SC1090 # the trusted copy, chosen at run time
  ( . "$lib" 2>/dev/null && safe_rm_rf "$d" 2>/dev/null ) \
    || "$LDC_LOG" "WARNING: safe_rm_rf could not remove the scratch directory $d (cannot load safe_rm.sh or it refused); it was left behind (remove it by hand)"
  return 0
}
ldc_runner_trusted() { # ldc_runner_trusted <base>: every running file of LDC_TRUSTED_FILES and the caller equal the base's copies; prints the reason on failure
  local base=$1 spec f p want have libdir lt
  "$LDC_GIT" cat-file -e "$base^{commit}" 2>/dev/null || return 0   # an unreadable base is refused by ldc_trusted_tree
  [ -n "${LDC_CALLER_FILE:-}" ] && [ -n "${LDC_CALLER_PATH:-}" ] || { printf 'the caller did not declare LDC_CALLER_FILE and LDC_CALLER_PATH'; return 1; }
  libdir="$(dirname "$LDC_SELF")"
  for spec in "$LDC_SELF|$LDC_SELF_PATH" "$libdir/ldc_judge.sh|scripts/release/lib/ldc_judge.sh" "$libdir/ldc_sandbox.sh|scripts/release/lib/ldc_sandbox.sh" "$libdir/../../lib/safe_rm.sh|scripts/lib/safe_rm.sh" \
              "$libdir/../../lib/protected_paths.list|scripts/lib/protected_paths.list" "$LDC_CALLER_FILE|$LDC_CALLER_PATH"; do
    p=${spec#*|}; f=${spec%%|*}
    lt="$("$LDC_GIT" ls-tree "$base" -- "$p" 2>/dev/null)" || { printf 'cannot read %s of the base commit' "$p"; return 1; }   # absent (empty answer) is new; unreadable is refused (R1B-11)
    [ -n "$lt" ] || continue
    want="$("$LDC_GIT" rev-parse -q --verify "$base:$p" 2>/dev/null)" || { printf 'cannot read %s of the base commit' "$p"; return 1; }
    have="$(git hash-object --no-filters -- "$f" 2>/dev/null)" || { printf 'cannot read the running %s' "$p"; return 1; }
    [ "$have" = "$want" ] || { printf 'the running %s differs from the copy in the base commit; run the scripts of the base commit (from a checkout of main)' "$p"; return 1; }
  done
  return 0
}
ldc_trusted_tree() { # ldc_trusted_tree <base> <dir>: extract <base>:scripts into <dir>; 0 on success
  local base=$1 dir=$2
  # a base commit that holds no scripts/ tree has no trusted check script; every check is then NEW (run from the candidate)
  if "$LDC_GIT" cat-file -e "$base^{commit}" 2>/dev/null && ! "$LDC_GIT" cat-file -e "$base:scripts" 2>/dev/null; then return 0; fi
  local -a ps
  "$LDC_GIT" archive "$base" scripts 2>/dev/null | tar -x -C "$dir" 2>/dev/null
  ps=("${PIPESTATUS[@]}")   # one read: the first test below would reset PIPESTATUS
  [ "${ps[0]}" -eq 0 ] && [ "${ps[1]}" -eq 0 ]
}

ldc_run() { # ldc_run <root> <base> <head> <evidence dir> [<accept list NAME@id,...>] [<reviewed head full id>]: the trampoline; the verdict comes from the base's judge in a child process; returns 0 pass, 1 fail, 2 BLIND
  local root=$1 base=$2 head=$3 evdir=$4 accept=${5:-} reviewed=${6:-$3} tsv why W="" judge where line rc=0 jlog
  tsv="$evdir/drift_checks.tsv"
  if ! why="$(ldc_runner_trusted "$base")"; then
    "$LDC_LOG" "drift checks refused: $why"
    printf 'check\tscript\trequired\trc\tresult\n' > "$tsv"
    printf 'all\t-\tyes\t-\tFAIL-runner-untrusted\n' >> "$tsv"
    return 1
  fi
  W="$(mktemp -d "${TMPDIR:-/tmp}/ldc_run.XXXXXX")" || { "$LDC_LOG" "cannot create the scratch directory for the drift checks"; return 1; }
  : "${W:?}"
  mkdir -p "$W/t" "$W/w" "$W/h" "$W/tmp" || { "$LDC_LOG" "cannot create the scratch layout"; ldc_cleanup "$W"; return 1; }
  if ! ldc_trusted_tree "$base" "$W/t"; then
    "$LDC_LOG" "cannot extract scripts/ of the base commit $base: the checks cannot be run from the trusted base"
    printf 'check\tscript\trequired\trc\tresult\n' > "$tsv"
    printf 'all\t-\tyes\t-\tFAIL-trusted-base-unreadable\n' >> "$tsv"
    ldc_cleanup "$W"; return 1
  fi
  if [ -f "$W/t/scripts/release/lib/ldc_judge.sh" ] && [ -f "$W/t/scripts/release/lib/ldc_sandbox.sh" ]; then
    judge="$W/t/scripts/release/lib/ldc_judge.sh"; where="the base commit"
  else
    judge="$(dirname "$LDC_SELF")/ldc_judge.sh"; where="the running tree (the base holds no judge or sandbox library: this landing introduces them)"
  fi
  [ -f "$judge" ] || { "$LDC_LOG" "no judge script found ($where)"; ldc_cleanup "$W"; return 1; }
  chmod -R a-w "$W/t" 2>/dev/null            # the trusted tree is read-only to everything that runs after this point
  "$LDC_LOG" "drift checks judged by the judge of $where"
  jlog="$W/judge.log"
  # a fixed, minimal environment: nothing the caller exported reaches the judge, and the judge reads no variable for any decision
  env -i PATH=/usr/bin:/bin LC_ALL=C HOME="$W/h" TMPDIR="$W/tmp" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_NO_REPLACE_OBJECTS=1 \
    bash "$judge" "$root" "$base" "$head" "$evdir" "${LDC_REF:?}" "$W/t" "${DRIFT_TIMEOUT:-900}" "$accept" "$reviewed" "$W/w" < /dev/null > "$jlog" 2>&1 9>&- || rc=$?
  while IFS= read -r line; do "$LDC_LOG" "$line"; done < "$jlog"
  ldc_cleanup "$W"
  return "$rc"
}
