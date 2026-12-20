#!/usr/bin/env bash
# scripts/release/lib/ldc_judge.sh - the JUDGE of the derived-file drift checks (CON-446 round 3). RUN, never sourced:
#   bash ldc_judge.sh <root> <base> <head> <evidence dir> <ref> <trusted dir>
# Called by ldc_run (scripts/release/lib/landing_drift_checks.sh) in a child process with a cleared environment. The
# point of the child process is WHO LOADED IT: ldc_run runs this file from the copy extracted from the trusted BASE commit
# (the commit main had before the landing; <trusted dir> is that extraction), so the code that judges the landing candidate
# - this file, the check list, the library it sources, scripts/lib/safe_rm.sh and protected_paths.list, and the check
# scripts themselves - is the BASE's own copy, never a copy the candidate wrote (section 11.4.240 producer/verifier; the
# class "the judging code is read from the candidate" came back in rounds 1, 2 and 3 of CON-446). It is a capability, not
# an instruction: nothing in the candidate's tree is sourced after the child starts. When the base holds no copy of this
# file (the landing that introduces it) ldc_run runs the running tree's copy and says so.
# Reads: the base's landing_drift_checks.sh (DRIFT_CHECKS, DRIFT_TIMEOUT only) and the base's scripts/lib/safe_rm.sh, both next
# to this file's tree. Writes: <evidence dir>/drift_checks.tsv and drift_<check>.log. Prints one progress line per event
# (ldc_run relays them through the caller's log function). Exit 0 every required check passed, 1 otherwise.
# Environment (set by ldc_run): LDC_TIMEOUT (seconds, optional), LDC_ACCEPT_CHECK_CHANGES (comma list of check names whose
# reviewed change of the check script itself is accepted, see below).
# A check script whose copy in the candidate differs from the base's is RUN BOTH WAYS when the base copy fails: base FAIL and
# candidate PASS is a reviewed "check changed together with the data it judges" landing (CON-446 round 3, R1B-3). It is
# FAIL-check-changed unless the check's name is in LDC_ACCEPT_CHECK_CHANGES (an explicit decision of the merging agent or
# operator), then PASS-candidate-check. A candidate copy that also fails stays FAIL; a base copy that passes is PASS.
set +x +v
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
unset CDPATH
umask 077
export LC_ALL=C
[ $# -eq 6 ] || { echo "ldc_judge: usage: ldc_judge.sh <root> <base> <head> <evidence dir> <ref> <trusted dir>" >&2; exit 2; }
root=$1 base=$2 head=$3 evdir=$4 ref=$5 trusted=$6
JHERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
jlog() { printf '%s\n' "$*"; }
jg() {
  git --no-pager --no-replace-objects --literal-pathspecs -C "$root" --git-dir="$root/.git" --work-tree="$root" \
    -c core.hooksPath=/dev/null -c core.fsmonitor=false -c core.attributesFile=/dev/null -c core.excludesFile=/dev/null \
    -c core.untrackedCache=false -c advice.detachedHead=false "$@" 9>&-
}
# shellcheck source=scripts/release/lib/landing_drift_checks.sh
. "$JHERE/landing_drift_checks.sh" || { jlog "cannot load the drift-check library next to the judge"; exit 2; }
[ "${#DRIFT_CHECKS[@]}" -gt 0 ] || { jlog "no drift check is configured (an empty check list is never a pass)"; printf 'check\tscript\trequired\trc\tresult\nall\t-\tyes\t-\tFAIL-no-checks\n' > "$evdir/drift_checks.tsv"; exit 1; }
[ -z "${LDC_TIMEOUT:-}" ] || DRIFT_TIMEOUT=$LDC_TIMEOUT
case "$DRIFT_TIMEOUT" in ''|*[!0-9]*) DRIFT_TIMEOUT=900 ;; esac
accepted=",${LDC_ACCEPT_CHECK_CHANGES:-},"

run_check() { # run_check <script path> <log file> <args...>: rc of the check run from <script path> with --root <root>
  local from=$1 log=$2; shift 2
  local rc=0
  (cd "$root" && timeout "$DRIFT_TIMEOUT" bash "$from" --root "$root" "$@") < /dev/null > "$log" 2>&1 9>&- || rc=$?
  return "$rc"
}

bad=0 tsv="$evdir/drift_checks.tsv"
printf 'check\tscript\trequired\trc\tresult\n' > "$tsv"
for spec in "${DRIFT_CHECKS[@]}"; do
  IFS='|' read -r name path args <<< "$spec"
  req=no
  if jg cat-file -e "$base:$path" 2>/dev/null || jg cat-file -e "$head:$path" 2>/dev/null; then req=yes; fi
  if [ "$req" = no ]; then
    printf '%s\t%s\tno\t-\tnot-applicable\n' "$name" "$path" >> "$tsv"; continue
  fi
  if ! jg cat-file -e "$head:$path" 2>/dev/null || [ ! -f "$root/$path" ]; then
    printf '%s\t%s\tyes\t-\tFAIL-script-missing\n' "$name" "$path" >> "$tsv"
    jlog "drift check $name: FAIL (script $path is in the base but not in the landing candidate)"; bad=1; continue
  fi
  argv=()
  [ -z "$args" ] || read -r -a argv <<< "$args"
  if jg cat-file -e "$base:$path" 2>/dev/null; then
    runfrom="$trusted/$path"; where=trusted-base
    if [ ! -f "$runfrom" ]; then   # in the base tree but not extracted (export-ignore, a path outside scripts/): fail closed
      printf '%s\t%s\tyes\t-\tFAIL-script-missing\n' "$name" "$path" >> "$tsv"
      jlog "drift check $name: FAIL (script $path is in the base but could not be extracted for a trusted run)"; bad=1; continue
    fi
  else
    runfrom="$root/$path"; where="candidate (new check, not in the base)"
  fi
  rc=0; run_check "$runfrom" "$evdir/drift_$name.log" "${argv[@]}" || rc=$?
  if [ "$rc" -eq 0 ]; then res=PASS; else res=FAIL; bad=1; fi
  if [ "$rc" -eq 124 ]; then res=FAIL-timeout; fi
  # R1B-3: the base copy failed and the candidate carries a DIFFERENT copy of this very script: a check changed together
  # with the data it judges (or a weakened check; the two look alike). Run the candidate's copy for information only.
  if [ "$res" = FAIL ] && [ "$where" = trusted-base ] && ! cmp -s "$runfrom" "$root/$path"; then
    crc=0; run_check "$root/$path" "$evdir/drift_${name}_candidate.log" "${argv[@]}" || crc=$?
    if [ "$crc" -eq 0 ]; then
      case "$accepted" in
        *",$name,"*) res=PASS-candidate-check; bad=0
          jlog "drift check $name: the base copy fails and the candidate's own changed copy passes; ACCEPTED by LDC_ACCEPT_CHECK_CHANGES (a reviewed check-plus-data change; log $evdir/drift_${name}_candidate.log)" ;;
        *) res=FAIL-check-changed
          jlog "drift check $name: the base copy fails but the candidate's own changed copy passes (a check changed together with its data, or a weakened check): refused; if a reviewer confirmed the change, run again with $name in LDC_ACCEPT_CHECK_CHANGES (pr_landing_check.sh --accept-check-change $name)" ;;
      esac
    fi
  fi
  printf '%s\t%s\tyes\t%s\t%s\n' "$name" "$path" "$rc" "$res" >> "$tsv"
  jlog "drift check $name: $res (rc=$rc, script from $where, log $evdir/drift_$name.log)"
done
[ -z "$(jg status --porcelain --untracked-files=all --ignore-submodules=none)" ] \
  || { jlog "drift checks changed the clone working tree"; bad=1; }
[ "$(jg rev-parse -q --verify "$ref" || true)" = "$head" ] \
  || { jlog "landing candidate moved while the drift checks ran"; bad=1; }
[ "$bad" -eq 0 ]
