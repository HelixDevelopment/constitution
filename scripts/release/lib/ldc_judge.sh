#!/usr/bin/env bash
# scripts/release/lib/ldc_judge.sh - the JUDGE of the derived-file drift checks (CON-446, structural replacement of round 3). RUN, never sourced:
#   bash ldc_judge.sh <root> <base> <head> <evidence dir> <ref> <trusted dir> <timeout> <accept list> <reviewed head> <scratch dir>
# Called by ldc_run (scripts/release/lib/landing_drift_checks.sh) in a child process with a cleared environment, from the copy extracted from the
# trusted BASE commit (the commit main had before the landing). The class this file closes: code that the landing candidate controls takes part in
# producing the verdict on that candidate. How:
#   INV-1  no candidate code FILE is executed before the verdict is frozen (the base checks do read candidate DATA and must treat it as data, review F1): whether a check "changed" is decided from git object ids (a digest of
#          the check's declared dependency closure), never by running anything;
#   INV-2  every process that may execute candidate-influenced code - the base's check reading candidate data AND, only after an explicit bound
#          acceptance, the candidate's own copy - runs in the sandbox of ldc_sandbox.sh (no write to the trusted tree, the judge or the evidence
#          directory; no credentials; no network; no inherited fd; a purpose-built git dir; bounded memory and tasks);
#   INV-3  the verdict is a pure function of a per-row table, computed once at the end (no shared mutable pass/fail variable);
#   INV-4  acceptance of a changed check is by exact name bound to the FULL id of the reviewed head commit or of its tree, from an argument only;
#   INV-5  this file and every file it sources are fully read before the first child process starts: the whole body is a function, and the last line
#          is the only statement, so bash has parsed everything before it runs anything.
# Arguments: <root> a clean working tree whose checked-out commit is the landing candidate (C); <base> the commit main had before; <head> the candidate
# commit (the merge result for a pull request); <evidence dir> (E); <ref> the ref that must still equal <head>; <trusted dir> (T) the extraction of the
# base's scripts/; <timeout> seconds; <accept list> comma list of NAME@<full commit or tree id> ("" = none); <reviewed head> the reviewed head commit
# id the acceptance binds to; <scratch dir> (W) the run's private scratch, which holds l/ (check logs, never published), s/ (staged closures),
# g/ (the sandbox git dir) and lst/ (listings).
# Reads no environment variable for any decision. Writes <evidence dir>/drift_checks.tsv (check, script, required, rc, result, phase, closure_changed,
# Db, Dc, accepted, accepted_binding, head, tree, log_bytes, log_sha256), drift_verdict_phaseA.txt and sandbox_probe.txt. Raw check logs go to <scratch>/l only.
# Exit: 0 every row passed | 1 a row failed | 2 BLIND (usage, duplicate check name, unbound or unknown acceptance, path overlap, no working sandbox or scope).

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
jlog() { printf '%s\n' "$*"; }
jg() {
  git --no-pager --no-replace-objects --literal-pathspecs -C "$root" --git-dir="$root/.git" --work-tree="$root" \
    -c core.hooksPath=/dev/null -c core.fsmonitor=false -c core.attributesFile=/dev/null -c core.excludesFile=/dev/null \
    -c core.untrackedCache=false -c advice.detachedHead=false "$@" 9>&-
}
jblind() { # jblind <global state> <message>: record one global row and end BLIND
  jlog "BLIND: $2"
  printf 'check\tscript\trequired\trc\tresult\n' > "$evdir/drift_checks.tsv"
  printf 'all\t-\tyes\t-\t%s\n' "$1" >> "$evdir/drift_checks.tsv"
  ldc_sb_release 2>/dev/null
  return 2
}
jpathok() { # jpathok <path>: a repository-relative path with no empty, '.' or '..' segment, no leading '-' or '/', and only safe characters
  local p=$1 seg
  [ -n "$p" ] || return 1
  case "$p" in /*|-*|*//*|*'|'*|*','*) return 1 ;; esac
  [[ "$p" =~ ^[A-Za-z0-9._@+/-]+$ ]] || return 1
  local IFS=/
  for seg in $p; do case "$seg" in ''|.|..) return 1 ;; esac; done
  return 0
}
jphys() { realpath -e -- "$1" 2>/dev/null; }
jnested() { # jnested <a> <b>: 0 when a == b or one is inside the other
  case "$1/" in "$2/"*) return 0 ;; esac
  case "$2/" in "$1/"*) return 0 ;; esac
  return 1
}
joverlap() { # joverlap <name:path>...: the physical paths must be pairwise disjoint; prints the first offending pair
  local -a n p
  local i j spec q
  for spec in "$@"; do
    n+=("${spec%%:*}"); q=$(jphys "${spec#*:}") || { printf '%s does not exist' "${spec%%:*}"; return 1; }; p+=("$q")
  done
  for ((i = 0; i < ${#p[@]}; i++)); do for ((j = i + 1; j < ${#p[@]}; j++)); do
    if jnested "${p[$i]}" "${p[$j]}"; then printf '%s and %s overlap' "${n[$i]}" "${n[$j]}"; return 1; fi
  done; done
  return 0
}

# jlisting <commit> <out file> <path>...: ONE listing per commit (git --no-replace-objects ls-tree -r) of the declared paths, validated and sorted;
# an absent declared path contributes an explicit ABSENT record. Return 0 ok, 1 unreadable, 3 gitlink in the closure, 4 unsafe path.
jlisting() {
  local c=$1 out=$2; shift 2
  local rec meta path mode type oid p seen
  : > "$out.u"
  jg ls-tree -r --full-tree -z "$c" -- "$@" > "$out.raw" 2>/dev/null || return 1
  while IFS= read -r -d '' rec; do
    meta=${rec%%$'\t'*}; path=${rec#*$'\t'}
    IFS=' ' read -r mode type oid <<< "$meta"
    jpathok "$path" || return 4
    case "$type:$mode" in
      commit:*) return 3 ;;
      blob:100644|blob:100755|blob:120000) : ;;
      *) return 1 ;;
    esac
    printf '%s\0' "$rec" >> "$out.u"
  done < "$out.raw"
  for p in "$@"; do
    p=${p%/}; seen=0
    while IFS= read -r -d '' rec; do
      path=${rec#*$'\t'}
      case "$path" in "$p"|"$p"/*) seen=1; break ;; esac
    done < "$out.u"
    [ "$seen" -eq 1 ] || printf 'ABSENT\t%s\0' "$p" >> "$out.u"
  done
  LC_ALL=C sort -z "$out.u" > "$out"
}
jdigest() { sha256sum "$1" | cut -d' ' -f1; }
jstage() { # jstage <listing> <dest dir>: write the blobs of the listing from git objects (no attributes, no archive); modes 755/644, symlinks as symlinks
  local lst=$1 dest=$2 rec meta path mode type oid d real
  mkdir -p "$dest" || return 1
  real=$(jphys "$dest") || return 1
  while IFS= read -r -d '' rec; do
    case "$rec" in ABSENT*) continue ;; esac
    meta=${rec%%$'\t'*}; path=${rec#*$'\t'}
    IFS=' ' read -r mode type oid <<< "$meta"
    d=$(dirname "$dest/$path")
    mkdir -p "$d" || return 1
    case "$(jphys "$d")/" in "$real/"*) : ;; *) return 1 ;; esac    # a symlinked parent that leaves the staging root: refused
    case "$mode" in
      120000) ln -s -- "$(jg cat-file blob "$oid")" "$dest/$path" || return 1 ;;
      100755) jg cat-file blob "$oid" > "$dest/$path" || return 1; chmod 755 "$dest/$path" ;;
      *) jg cat-file blob "$oid" > "$dest/$path" || return 1; chmod 644 "$dest/$path" ;;
    esac
  done < "$lst"
}
jcandidate_closure() { # jcandidate_closure <name>: the candidate's declared closure for <name>, read as DATA (never executed); rc 1 when unparsable
  local name=$1 txt line cl="" f
  txt=$(jg cat-file blob "$head:scripts/release/lib/landing_drift_checks.sh" 2>/dev/null) || return 1
  while IFS= read -r line; do
    [[ "$line" =~ ^[[:space:]]*\"([A-Za-z0-9._-]+)\|([A-Za-z0-9._@+/-]+)\|([^\|\"]*)\|([A-Za-z0-9._@+/,-]+)\"[[:space:]]*$ ]] || continue
    [ "${BASH_REMATCH[1]}" = "$name" ] || continue
    [ -z "$cl" ] || return 1
    cl=${BASH_REMATCH[4]}
  done < <(printf '%s\n' "$txt" | awk '/^DRIFT_CHECKS=\(/ {on=1; next} on && /^\)/ {exit} on {print}')
  [ -n "$cl" ] || return 1
  local IFS=,
  for f in $cl; do jpathok "${f%/}" || return 1; done
  printf '%s' "$cl"
}
jglobal() { # jglobal: working tree clean and the candidate ref unmoved; records a global row and returns 1 on a violation
  if [ -n "$(jg status --porcelain --untracked-files=all --ignore-submodules=none)" ]; then
    jlog "drift checks changed the clone working tree"; GROWS+=("worktree-changed"); return 1
  fi
  if [ "$(jg rev-parse -q --verify "$ref" || true)" != "$head" ]; then
    jlog "landing candidate moved while the drift checks ran"; GROWS+=("candidate-moved"); return 1
  fi
  return 0
}
jwrite_tsv() { # jwrite_tsv <file>
  local n g
  {
    printf 'check\tscript\trequired\trc\tresult\tphase\tclosure_changed\tDb\tDc\taccepted\taccepted_binding\thead\ttree\tlog_bytes\tlog_sha256\n'
    for n in "${ROWS[@]}"; do
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "${R_path[$n]}" "${R_req[$n]}" "${R_rc[$n]}" "${R_state[$n]}" \
        "${R_phase[$n]}" "${R_cc[$n]}" "${R_db[$n]}" "${R_dc[$n]}" "${R_acc[$n]}" "${R_bind[$n]}" "$head" "$treeid" "${R_lb[$n]}" "${R_ls[$n]}"
    done
    for g in "${GROWS[@]}"; do printf 'all\t-\tyes\t-\t%s\t-\t-\t-\t-\t-\t-\t%s\t%s\t-\t-\n' "$g" "$head" "$treeid"; done
  } > "$1"
}
jclassify() { # jclassify <rc>: the state of one sandboxed run from SB_* (capped and resource limits first: they are not check results)
  if [ "$SB_CAPPED" -eq 1 ]; then echo FAIL-output-capped
  elif [ "$SB_RESLIMIT" -eq 1 ]; then echo FAIL-resource-limit
  elif [ "$1" -eq 124 ]; then echo FAIL-timeout
  elif [ "$1" -eq 137 ] || [ "$1" -eq 143 ]; then echo FAIL-resource-limit   # killed by SIGKILL/SIGTERM (an OOM kill the counters could not show): not a check result, never acceptable
  elif [ "$1" -eq 0 ]; then echo PASS
  else echo FAIL; fi
}

main() {
  set +x +v
  set -u
  local _ge_v
  for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
  unset CDPATH
  umask 077
  export LC_ALL=C
  [ $# -eq 10 ] || { echo "ldc_judge: usage: ldc_judge.sh <root> <base> <head> <evidence dir> <ref> <trusted dir> <timeout> <accept list> <reviewed head> <scratch dir>" >&2; return 2; }
  # host-limit: derived the wall-clock bound is the caller-supplied timeout argument, not a literal limit
  root=$1 base=$2 head=$3 evdir=$4 ref=$5 trusted=$6 timeout_s=$7 accept=$8 reviewed=$9 scratch=${10}
  local JHERE
  JHERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  # INV-5: every dependency is sourced here, before the first child process; no `source` appears anywhere else
  # shellcheck source=scripts/release/lib/landing_drift_checks.sh
  . "$JHERE/landing_drift_checks.sh" || { jlog "cannot load the drift-check library next to the judge"; return 2; }
  # shellcheck source=scripts/release/lib/ldc_sandbox.sh
  . "$JHERE/ldc_sandbox.sh" || { jlog "cannot load the sandbox library next to the judge"; return 2; }
  # host-limit: constant the timeout value is supplied by the caller; this literal is only the fallback for a non-numeric argument
  case "$timeout_s" in ''|*[!0-9]*) timeout_s=900 ;; esac
  [ "${#DRIFT_CHECKS[@]}" -gt 0 ] || { jlog "no drift check is configured (an empty check list is never a pass)"; printf 'check\tscript\trequired\trc\tresult\nall\t-\tyes\t-\tFAIL-no-checks\n' > "$evdir/drift_checks.tsv"; return 1; }
  local cap=262144
  declare -gA R_path=() R_req=() R_rc=() R_state=() R_cc=() R_db=() R_dc=() R_acc=() R_bind=() R_lb=() R_ls=() R_phase=() R_args=() R_cl=()
  declare -ga ROWS=() GROWS=()
  declare -g treeid=""
  local spec name path args closure n

  # 0. the base's check list: strict grammar, no duplicate name (D-14)
  local IFS=$' \t\n'
  for spec in "${DRIFT_CHECKS[@]}"; do
    IFS='|' read -r name path args closure <<< "$spec"; IFS=$' \t\n'
    [[ "$name" =~ ^[A-Za-z0-9._-]+$ ]] || { jblind FAIL-duplicate-check "the check name '$name' is not valid"; return; }
    jpathok "$path" || { jblind FAIL-duplicate-check "the script path of $name is not valid"; return; }
    [ -n "$closure" ] || { jblind FAIL-closure-unreadable "the check $name declares no dependency closure"; return; }
    case ",$closure," in *,,*|*$'\n'*|*$'\r'*) jblind FAIL-closure-unreadable "the closure of $name holds an empty item, a newline or a carriage return"; return ;; esac
    local c
    local -a clv=(); set -f; IFS=, read -r -a clv <<< "$closure"; set +f; IFS=$' \t\n'
    for c in "${clv[@]}"; do jpathok "${c%/}" || { jblind FAIL-closure-unreadable "the closure path '$c' of $name is not valid"; return; }; done
    [ -z "${R_path[$name]+x}" ] || { jblind FAIL-duplicate-check "duplicate check name $name in DRIFT_CHECKS"; return; }
    R_path[$name]=$path; R_args[$name]=$args; R_cl[$name]=$closure; R_req[$name]=no; R_rc[$name]=-; R_state[$name]=""; R_cc[$name]=no
    R_db[$name]=-; R_dc[$name]=-; R_acc[$name]=no; R_bind[$name]=-; R_lb[$name]=-; R_ls[$name]=-; R_phase[$name]=A
    ROWS+=("$name")
  done
  mkdir -p "$scratch/l" "$scratch/s" "$scratch/g" "$scratch/lst" || { jblind FAIL-path-overlap "cannot create the scratch directories"; return; }
  chmod 700 "$scratch/l"
  local why
  # 1. path overlap (D-11): C, T, E, L, S, G, listings pairwise disjoint
  why=$(joverlap "candidate clone:$root" "trusted tree:$trusted" "evidence dir:$evdir" "check logs:$scratch/l" "staging:$scratch/s" "sandbox git dir:$scratch/g" "listings:$scratch/lst") \
    || { jblind FAIL-path-overlap "path overlap: $why"; return; }
  # 2. the sandbox (mandatory): tools, limits, purpose-built git dir, property probe
  ldc_sb_init "$root" "$scratch/l" "$scratch/g" || { jblind FAIL-sandbox-unavailable "the sandbox cannot be set up: ${SB_WHY:-unknown}"; return; }
  local bs
  for bs in "${SB_OBJDIRS[@]:-}"; do
    [ -n "$bs" ] || continue
    why=$(joverlap "bind source:$bs" "trusted tree:$trusted" "evidence dir:$evdir" "check logs:$scratch/l" "staging:$scratch/s" "sandbox git dir:$scratch/g") \
      || { jblind FAIL-path-overlap "path overlap: $why"; return; }
  done
  mkdir -p "$scratch/s/_probe"
  ldc_sb_probe "$scratch/s/_probe" "$scratch/l" || { jblind FAIL-sandbox-unavailable "the sandbox property probe failed: ${SB_WHY:-unknown}"; return; }
  {
    printf 'bwrap\t%s\nbwrap_sha256\t%s\nbwrap_version\t%s\nscope_mode\t%s\nscope_fallback_reason\t%s\nfallback_decision\t%s\nlimits\t%s\n' "${SB_BWRAP:-}" "${SB_BWRAP_SHA:-}" "${SB_BWRAP_VERSION:-}" "${SB_SCOPE_MODE:-}" "${SB_WHYS:-none}" "$([ "${SB_SCOPE_MODE:-}" = prlimit ] && echo "${LDC_SB_PRLIMIT_DECISION:-none}" || echo none)" "${SB_INPUTS:-}"
  } > "$evdir/sandbox_probe.txt"
  jlog "sandbox probe passed (scope mode ${SB_SCOPE_MODE:-?})"

  # 3. acceptance (INV-4): NAME@<full commit or tree id>, validated before anything runs
  local revid
  revid=$(jg rev-parse -q --verify "$reviewed^{commit}" 2>/dev/null) || { jblind FAIL-acceptance-invalid "the reviewed head does not resolve to a commit"; return; }
  [ "$revid" = "$reviewed" ] || { jblind FAIL-acceptance-invalid "the reviewed head must be passed as the full commit id"; return; }
  treeid=$(jg rev-parse -q --verify "$revid^{tree}" 2>/dev/null) || { jblind FAIL-acceptance-invalid "the reviewed head has no tree"; return; }
  declare -A ACC=()
  local item an ao
  local -a acc_items=()
  # N3 (round-2 review): `read` stops at the first newline, so a newline would silently drop every later item; a newline, a carriage return and an empty item are refused
  case "$accept" in *$'\n'*|*$'\r'*) jblind FAIL-acceptance-invalid "the accept list holds a newline or a carriage return: it is NAME@<full id> items separated by single commas, nothing else"; return ;; esac
  case "${accept:+,$accept,}" in *,,*) jblind FAIL-acceptance-invalid "the accept list holds an empty item (a leading, trailing or doubled comma)"; return ;; esac
  if [ -n "$accept" ]; then set -f; IFS=, read -r -a acc_items <<< "$accept"; set +f; IFS=$' \t\n'; fi   # no pathname expansion: a '*' stays literal and is refused
  for item in "${acc_items[@]}"; do
    if [[ "$item" =~ ^([A-Za-z0-9._-]+)@([0-9a-f]{40}|[0-9a-f]{64})$ ]]; then
      an=${BASH_REMATCH[1]}; ao=${BASH_REMATCH[2]}
    elif [[ "$item" =~ ^[A-Za-z0-9._-]+$ ]]; then
      jblind FAIL-acceptance-invalid "acceptance of $item must be bound: use $item@<the full id of the reviewed head commit $revid or of its tree $treeid>"; return
    else
      jblind FAIL-acceptance-invalid "the acceptance '$item' is not NAME@<full lowercase commit or tree id> (a short or uppercase id is refused)"; return
    fi
    [ -n "${R_path[$an]+x}" ] || { jblind FAIL-acceptance-invalid "--accept-check-change names no configured check: $an"; return; }
    if [ "$ao" = "$revid" ]; then ACC[$an]=head; elif [ "$ao" = "$treeid" ]; then ACC[$an]=tree
    else jblind FAIL-acceptance-invalid "acceptance $an@$ao does not match the candidate head $revid or its tree $treeid"; return; fi
    R_acc[$an]=yes; R_bind[$an]="$ao (${ACC[$an]})"
  done

  # 3b. N1 (round-2 review), the CLASS guard: candidate DATA must reach a base check as data, never as structure. A newline, a tab or a carriage return in a
  # candidate path name is structure for every line- or tab-delimited reader (the badges facts lines, the gate-env census rows and its mapfile split, a
  # listing). The names are read NUL-separated from the git object database of the candidate head and any control character is a global FAIL-path-name
  # row, before any check runs, whatever the check: it covers the two checks of today and every check added later. Closed by construction elsewhere: the
  # closure paths (jpathok charset), ls-tree -z records, git status (emptiness only).
  local npn=0
  jg ls-tree -r -z --name-only --full-tree "$head" > "$scratch/lst/candidate_paths.z" 2>/dev/null || { jblind FAIL-closure-unreadable "the path names of the candidate head cannot be listed"; return; }
  npn=$(tr -cd '\n\t\r' < "$scratch/lst/candidate_paths.z" | wc -c)
  if [ "$npn" -gt 0 ]; then
    jlog "path-name guard: the landing candidate holds $npn control character(s) (newline, tab or carriage return) in its path names; a base check would read them as structure. Nothing was run. Offending names (git-quoted):"
    jg ls-tree -r --name-only --full-tree "$head" 2>/dev/null | grep -E '\\[nrt]' | head -5 | while IFS= read -r line; do jlog "  $line"; done
    GROWS+=("FAIL-path-name")
    for n in "${ROWS[@]}"; do R_state[$n]=not-run; done
    jwrite_tsv "$evdir/drift_checks.tsv"
    cp "$evdir/drift_checks.tsv" "$evdir/drift_checks_phaseA.tsv"
    printf 'phase A verdict: FAIL\n' > "$evdir/drift_verdict_phaseA.txt"
    jlog "phase A frozen: FAIL"
    ldc_sb_release
    return 1
  fi

  # 4. phase A: decide without executing candidate code; run the BASE's checks (sandboxed) from their staged base closure
  local argv rc st lstb lstc ret
  local -a cpaths
  for name in "${ROWS[@]}"; do
    path=${R_path[$name]}; closure=${R_cl[$name]}; args=${R_args[$name]}
    if jg cat-file -e "$base:$path" 2>/dev/null || jg cat-file -e "$head:$path" 2>/dev/null; then R_req[$name]=yes; fi
    if [ "${R_req[$name]}" = no ]; then R_state[$name]=not-applicable; continue; fi
    if ! jg cat-file -e "$head:$path" 2>/dev/null || [ ! -f "$root/$path" ]; then
      R_state[$name]=FAIL-script-missing; jlog "drift check $name: FAIL (script $path is in the base but not in the landing candidate)"; continue
    fi
    IFS=, read -r -a cpaths <<< "$closure"; IFS=$' \t\n'
    lstb="$scratch/lst/A_$name.base"; lstc="$scratch/lst/A_$name.cand"
    ret=0; jlisting "$base" "$lstb" "${cpaths[@]}" || ret=$?
    if [ "$ret" -ne 0 ]; then R_state[$name]=FAIL-closure-unreadable; jlog "drift check $name: FAIL-closure-unreadable (base listing, status $ret)"; continue; fi
    ret=0; jlisting "$head" "$lstc" "${cpaths[@]}" || ret=$?
    if [ "$ret" -ne 0 ]; then R_state[$name]=FAIL-closure-unreadable; jlog "drift check $name: FAIL-closure-unreadable (candidate listing, status $ret; 3 = gitlink in the closure)"; continue; fi
    R_db[$name]=$(jdigest "$lstb"); R_dc[$name]=$(jdigest "$lstc")
    [ "${R_db[$name]}" = "${R_dc[$name]}" ] || R_cc[$name]=yes
    if ! jg cat-file -e "$base:$path" 2>/dev/null; then
      R_state[$name]=FAIL-new-check; jlog "drift check $name: FAIL-new-check (the base does not hold $path; nothing was run; an explicit bound acceptance is needed)"; continue
    fi
    jstage "$lstb" "$scratch/s/A_$name" || { R_state[$name]=FAIL-closure-unreadable; jlog "drift check $name: FAIL-closure-unreadable (staging)"; continue; }
    read -r -a argv <<< "$args"
    rc=0; ldc_sb_run "$scratch/s/A_$name" "$path" "$scratch/l/A_$name.log" "$timeout_s" "$cap" "${argv[@]}" || rc=$?
    if [ "$rc" -eq 2 ]; then jblind FAIL-sandbox-unavailable "the sandbox did not start the base check $name (nothing was judged)"; return; fi
    R_rc[$name]=$SB_RC; R_lb[$name]=$SB_LOGBYTES; R_ls[$name]=$SB_LOGSHA
    st=$(jclassify "$SB_RC")
    if [ "$st" = FAIL ] && [ "${R_cc[$name]}" = yes ]; then st=FAIL-check-changed; fi
    R_state[$name]=$st
    jlog "drift check $name: $st (rc=${R_rc[$name]}, base closure staged, sandboxed, closure_changed=${R_cc[$name]})"
  done
  jglobal || true

  # freeze: the phase-A rows are written before any candidate code can run
  local pv=PASS
  for n in "${ROWS[@]}"; do case "${R_state[$n]}" in PASS|not-applicable) : ;; *) pv=FAIL ;; esac; done
  [ "${#GROWS[@]}" -eq 0 ] || pv=FAIL
  jwrite_tsv "$evdir/drift_checks.tsv"
  cp "$evdir/drift_checks.tsv" "$evdir/drift_checks_phaseA.tsv"
  printf 'phase A verdict: %s\n' "$pv" > "$evdir/drift_verdict_phaseA.txt"
  jlog "phase A frozen: $pv"

  # 5. phase B: only when it can still change the verdict; the candidate's own copy runs from its staged candidate closure, sandboxed
  local -a runb=()
  for n in "${ROWS[@]}"; do
    case "${R_state[$n]}" in FAIL-check-changed|FAIL-new-check) [ -z "${ACC[$n]+x}" ] || runb+=("$n") ;; esac
  done
  for n in "${!ACC[@]}"; do
    case "${R_state[$n]}" in FAIL-check-changed|FAIL-new-check) : ;; *) jlog "acceptance of $n unused: the row is ${R_state[$n]}" ;; esac
  done
  local go=1 other
  [ "${#runb[@]}" -gt 0 ] || go=0
  [ "${#GROWS[@]}" -eq 0 ] || go=0
  for other in "${ROWS[@]}"; do
    case " ${runb[*]:-} " in *" $other "*) continue ;; esac
    case "${R_state[$other]}" in PASS|not-applicable) : ;; *) go=0 ;; esac
  done
  if [ "${#runb[@]}" -gt 0 ] && [ "$go" -eq 0 ]; then jlog "phase B skipped: another row did not pass, so no candidate code is run"; fi
  if [ "$go" -eq 1 ]; then
    local ccl bcl un
    local -a upaths
    for name in "${runb[@]}"; do
      path=${R_path[$name]}; R_phase[$name]=B; bcl=${R_cl[$name]}
      if ! ccl=$(jcandidate_closure "$name"); then R_state[$name]=FAIL-candidate-check; R_rc[$name]=-; jlog "drift check $name: FAIL-candidate-check (the candidate's closure declaration is unparsable)"; continue; fi
      un=$(printf '%s\n' "${bcl//,/$'\n'}" "${ccl//,/$'\n'}" | sort -u | paste -sd, -)
      IFS=, read -r -a upaths <<< "$un"; IFS=$' \t\n'
      lstc="$scratch/lst/B_$name.cand"
      ret=0; jlisting "$head" "$lstc" "${upaths[@]}" || ret=$?
      if [ "$ret" -ne 0 ]; then R_state[$name]=FAIL-closure-unreadable; R_rc[$name]=-; jlog "drift check $name: FAIL-closure-unreadable (candidate listing for the candidate run, status $ret)"; continue; fi
      # F4: the bytes run are those of the head; the human reviewed the reviewed head, so the same closure of the reviewed head must be byte-equal
      if [ "$revid" != "$head" ]; then
        ret=0; jlisting "$revid" "$lstc.rev" "${upaths[@]}" || ret=$?
        if [ "$ret" -ne 0 ] || [ "$(jdigest "$lstc.rev")" != "$(jdigest "$lstc")" ]; then
          R_state[$name]=FAIL-candidate-check; R_rc[$name]=-; jlog "drift check $name: FAIL-candidate-check (the closure of the candidate differs from the reviewed head $revid: the merge result changed the accepted closure; nothing was run)"; continue
        fi
      fi
      jstage "$lstc" "$scratch/s/B_$name" || { R_state[$name]=FAIL-closure-unreadable; jlog "drift check $name: FAIL-closure-unreadable (staging the candidate closure)"; continue; }
      if [ ! -f "$scratch/s/B_$name/$path" ]; then R_state[$name]=FAIL-candidate-check; R_rc[$name]=-; jlog "drift check $name: FAIL-candidate-check (the candidate closure holds no $path)"; continue; fi
      read -r -a argv <<< "${R_args[$name]}"
      jlog "drift check $name: running the candidate's own copy (bound acceptance ${R_bind[$name]}), sandboxed, after the freeze"
      rc=0; ldc_sb_run "$scratch/s/B_$name" "$path" "$scratch/l/B_$name.log" "$timeout_s" "$cap" "${argv[@]}" || rc=$?
      if [ "$rc" -eq 2 ]; then jblind FAIL-sandbox-unavailable "the sandbox did not start the candidate check $name"; return; fi
      R_rc[$name]=$SB_RC; R_lb[$name]=$SB_LOGBYTES; R_ls[$name]=$SB_LOGSHA
      st=$(jclassify "$SB_RC")
      case "$st" in PASS) R_state[$name]=PASS-candidate-check ;; FAIL-output-capped|FAIL-resource-limit) R_state[$name]=$st ;; *) R_state[$name]=FAIL-candidate-check ;; esac
      jlog "drift check $name: ${R_state[$name]} (candidate copy, rc=${R_rc[$name]}; acceptance means a human reviewed these bytes of the head)"
    done
    GROWS=(); jglobal || true
  fi

  # 6. the verdict: a pure function of the row table, computed once
  local bad=0
  for n in "${ROWS[@]}"; do
    case "${R_state[$n]}" in
      PASS|PASS-candidate-check|not-applicable) : ;;
      FAIL-check-changed|FAIL-new-check)
        bad=1
        [ -n "${ACC[$n]+x}" ] || jlog "drift check $n: refused. If a reviewer confirmed the change, run again with: --accept-check-change $n@$revid   (head commit; Db=${R_db[$n]} Dc=${R_dc[$n]} tree=$treeid)" ;;
      *) bad=1 ;;
    esac
  done
  [ "${#GROWS[@]}" -eq 0 ] || bad=1
  jwrite_tsv "$evdir/drift_checks.tsv"
  ldc_sb_release
  [ "$bad" -eq 0 ]
}
{ main "$@"; exit "$?"; }
