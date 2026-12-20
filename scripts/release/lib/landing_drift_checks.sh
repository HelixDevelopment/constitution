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
# CON-446 round 2 (F1): the RUNNER is trusted by hash, not by where it was started. ldc_run compares the running copy of this
#   library and of the calling script with the same paths in <base>; a mismatch is FAIL-runner-untrusted (run the copy of <base>
#   instead). A path that <base> does not hold is new and is not compared. The caller declares itself:
#   LDC_CALLER_FILE  the running calling script;  LDC_CALLER_PATH  its repository-relative path (both required)
# Callbacks the caller must define before calling ldc_run:
#   LDC_GIT   name of a function or command that runs git on <root> (the caller's hardened wrapper)
#   LDC_LOG   name of a function that prints one progress line
#   LDC_REF   the ref that must still equal <head> afterwards (refs/heads/main or HEAD)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

# DRIFT_CHECKS: name|repository-relative script|arguments.
DRIFT_CHECKS=(
  "badges|scripts/badges/compute_badges.sh|--check"
  "gate-env-allowlist|scripts/gates/cm_gate_env_reads_allowlisted.sh|"
)
DRIFT_TIMEOUT=900
LDC_SELF="${BASH_SOURCE[0]}"             # the running copy of this library (compared with the base's, ldc_runner_trusted)
LDC_SELF_PATH=scripts/release/lib/landing_drift_checks.sh

# CON-446 (producer/verifier, section 11.4.240): a check script runs from the TRUSTED BASE, never from the landing
# candidate. The candidate is what is being judged; a candidate that carried a weakened copy of the check (or of a
# library the check sources) would be judged by that copy. So `scripts/` of <base> (the commit main had before the
# landing: trusted by construction) is extracted to a scratch directory outside <root>, and the check runs from there
# with --root <root> (the candidate's data is what the check reads). A check whose script is absent from <base> is NEW
# in the candidate: it runs from the candidate (it cannot weaken a check that did not exist) and the log line says so.
# The extraction uses `git archive`: an export-ignore line in the base's .gitattributes would leave that path out, and
# the check then runs from the candidate only if the base does not hold the path; a base path that failed to extract
# is FAIL-script-missing, never a pass. An unreadable base fails the whole run closed.
ldc_cleanup() { # remove the scratch tree; safe_rm_rf refuses anything it cannot delete safely, and a refusal is said (CON-446 F4)
  local d=${1:?}
  # shellcheck source=scripts/lib/safe_rm.sh
  if ! . "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../lib" && pwd)/safe_rm.sh" 2>/dev/null; then
    "$LDC_LOG" "WARNING: cannot load safe_rm.sh; the scratch directory $d was left behind"; return 0
  fi
  safe_rm_rf "$d" 2>/dev/null || "$LDC_LOG" "WARNING: safe_rm_rf refused to remove the scratch directory $d; it was left behind (remove it by hand)"
  return 0
}
ldc_runner_trusted() { # ldc_runner_trusted <base>: the running library and caller equal the base's copies; prints the reason on failure
  local base=$1 f p want have
  "$LDC_GIT" cat-file -e "$base^{commit}" 2>/dev/null || return 0   # an unreadable base is refused by ldc_trusted_tree
  [ -n "${LDC_CALLER_FILE:-}" ] && [ -n "${LDC_CALLER_PATH:-}" ] || { printf 'the caller did not declare LDC_CALLER_FILE and LDC_CALLER_PATH'; return 1; }
  for f in "$LDC_SELF|$LDC_SELF_PATH" "$LDC_CALLER_FILE|$LDC_CALLER_PATH"; do
    p=${f#*|}; f=${f%%|*}
    want="$("$LDC_GIT" rev-parse -q --verify "$base:$p" 2>/dev/null)" || continue   # not in the base: new, nothing to compare
    have="$(git hash-object -- "$f" 2>/dev/null)" || { printf 'cannot read the running %s' "$p"; return 1; }
    [ "$have" = "$want" ] || { printf 'the running %s differs from the copy in the base commit; run the base commit'"'"'s copy' "$p"; return 1; }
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

ldc_run() {
  local root=$1 base=$2 head=$3 evdir=$4 tsv spec name path args req rc res bad=0 trusted="" runfrom where why
  tsv="$evdir/drift_checks.tsv"
  if ! why="$(ldc_runner_trusted "$base")"; then
    "$LDC_LOG" "drift checks refused: $why"
    printf 'check\tscript\trequired\trc\tresult\n' > "$tsv"
    printf 'all\t-\tyes\t-\tFAIL-runner-untrusted\n' >> "$tsv"
    return 1
  fi
  trusted="$(mktemp -d "${TMPDIR:-/tmp}/ldc_trusted.XXXXXX")" || { "$LDC_LOG" "cannot create the scratch directory for the trusted check scripts"; return 1; }
  : "${trusted:?}"
  if ! ldc_trusted_tree "$base" "$trusted"; then
    "$LDC_LOG" "cannot extract scripts/ of the base commit $base: the checks cannot be run from the trusted base"
    printf 'check\tscript\trequired\trc\tresult\n' > "$tsv"
    printf 'all\t-\tyes\t-\tFAIL-trusted-base-unreadable\n' >> "$tsv"
    ldc_cleanup "$trusted"; return 1
  fi
  printf 'check\tscript\trequired\trc\tresult\n' > "$tsv"
  for spec in "${DRIFT_CHECKS[@]}"; do
    IFS='|' read -r name path args <<< "$spec"
    req=no
    if "$LDC_GIT" cat-file -e "$base:$path" 2>/dev/null || "$LDC_GIT" cat-file -e "$head:$path" 2>/dev/null; then req=yes; fi
    if [ "$req" = no ]; then
      printf '%s\t%s\tno\t-\tnot-applicable\n' "$name" "$path" >> "$tsv"; continue
    fi
    if ! "$LDC_GIT" cat-file -e "$head:$path" 2>/dev/null || [ ! -f "$root/$path" ]; then
      printf '%s\t%s\tyes\t-\tFAIL-script-missing\n' "$name" "$path" >> "$tsv"
      "$LDC_LOG" "drift check $name: FAIL (script $path is in the base but not in the landing candidate)"; bad=1; continue
    fi
    local -a argv=()
    [ -z "$args" ] || read -r -a argv <<< "$args"
    if "$LDC_GIT" cat-file -e "$base:$path" 2>/dev/null; then
      runfrom="$trusted/$path"; where=trusted-base
      if [ ! -f "$runfrom" ]; then   # in the base tree but not extracted (export-ignore, a path outside scripts/): fail closed
        printf '%s\t%s\tyes\t-\tFAIL-script-missing\n' "$name" "$path" >> "$tsv"
        "$LDC_LOG" "drift check $name: FAIL (script $path is in the base but could not be extracted for a trusted run)"; bad=1; continue
      fi
    else
      runfrom="$root/$path"; where="candidate (new check, not in the base)"
    fi
    rc=0
    (cd "$root" && timeout "$DRIFT_TIMEOUT" bash "$runfrom" --root "$root" "${argv[@]}") \
      < /dev/null > "$evdir/drift_$name.log" 2>&1 9>&- || rc=$?
    if [ "$rc" -eq 0 ]; then res=PASS; else res=FAIL; bad=1; fi
    if [ "$rc" -eq 124 ]; then res=FAIL-timeout; fi
    printf '%s\t%s\tyes\t%s\t%s\n' "$name" "$path" "$rc" "$res" >> "$tsv"
    "$LDC_LOG" "drift check $name: $res (rc=$rc, script from $where, log $evdir/drift_$name.log)"
  done
  ldc_cleanup "$trusted"
  [ -z "$("$LDC_GIT" status --porcelain --untracked-files=all --ignore-submodules=none)" ] \
    || { "$LDC_LOG" "drift checks changed the clone working tree"; bad=1; }
  [ "$("$LDC_GIT" rev-parse -q --verify "$LDC_REF" || true)" = "$head" ] \
    || { "$LDC_LOG" "landing candidate moved while the drift checks ran"; bad=1; }
  [ "$bad" -eq 0 ]
}
