# shellcheck shell=sh
# scripts/lib/host_capacity.sh - measure host capacity and DERIVE host-dependent limits.
#
# Purpose
#   Operator mandate (2026-12-09): hosts that run Constitution-driven projects can be
#   much weaker (2 cores, 4 GiB) or much stronger (128 cores, 1 TiB) than the host a
#   number was tuned on, so every host-dependent limit is DERIVED from capacity
#   measured at run time (§12.11, §11.4.6 never hardcode), with documented formulas
#   and clamps, and never above the §12.6 60%-of-RAM ceiling or into the §12.12
#   thread reserve. One implementation, sourced by every caller (§11.4.274).
#
# Design
#   Every multi-line function body runs in a subshell `( ... )`, so the library never clobbers a
#   caller's variables (the only globals it may touch are _hc_v / _hc_c of two one-line helpers).
#   hc_measure_*  read the live host. They are cgroup-v2-aware through hc_cg_walk: the process's OWN
#                 cgroup (/proc/self/cgroup) and EVERY ancestor up to the root are read and the minimum
#                 limit wins (on cgroup v2 the root has no memory.max/cpu.max; the binding limits sit on
#                 the slice/scope, e.g. an agent app.slice shared by every session). Each one walks ONLY its own
#                 controller, so a broken file of one controller never hides another controller's measurement.
#                 They print a decimal integer, the word `unlimited` (nproc limit only), the pids level list
#                 (hc_measure_pids_headroom) or nothing on failure (an unreadable value is never guessed;
#                 callers decide fail-closed).
#   hc_derive_*   are PURE: every input is an argument, so a synthetic host profile
#                 (weak / medium / strong) is tested without any environment seam.
#                 They print one decimal integer on stdout and return 0, or return 2
#                 on bad input (non-decimal, zero where a positive value is needed).
#   hc_*          convenience wrappers = measure + derive for the live host. Where a measurement fails they fall back
#                 to a DOCUMENTED value, return 0 and print one `host_capacity: NOTICE ...` line on stderr (review r7
#                 N9; the measurement itself is never guessed, the fallback is a stated policy, never silent):
#                   hc_timeout_scale_pct  cores unmeasurable -> 100 (the reference budget, unscaled);
#                                         load unmeasurable  -> load taken as 0 (load factor 1)
#                   hc_jobs               memory unmeasurable -> exit 2, no output (fail closed, review r3 G);
#                                         any other capacity input -> 1 job (serial), HELIX_JOBS not applied
#                   hc_timeout            inherits the scale fallback above
#                 hc_ceiling_kb has no fallback (exit 2). An unreadable /proc/self/cgroup makes every measurement exit 2.
#   IFS           every function splits with the DEFAULT IFS whatever the caller has set (newline+tab, empty, `0`):
#                 each subshell body starts with `unset IFS`; the caller's IFS is never changed (review r7 N2).
#
# Consumer DATA (§11.4.35) - every derived value has an override; an override is a
#   decimal integer and is used as given, but NEVER above the §12.6 ceiling for
#   memory or above the measured RLIMIT_NPROC / cgroup pids headroom for threads:
#     HELIX_TIMEOUT_SCALE     integer percent applied to every scaled timeout (100 = x1)
#     HELIX_JOBS              parallel job count
#   reserve_cores has NO override: it is always derived (round 1 listed a HELIX_HOST_RESERVE_CORES knob that no code ever
#   read; the claim was removed in review round 6 instead of adding an unused knob, HELIX_JOBS already overrides the job
#   count; docs/findings/dynamic_limits_r2_unfiled_2026-12-15.md)
#
# Formulas (all integer arithmetic; kB = KiB)
#   ceiling_kb(total)              = total * 60 / 100                       (§12.6)
#   reserve_cores(cores)           = max(1, cores / 8)
#   jobs(cores, avail, total, per_job_kb, nproc_lim, threads_used, thr_per_job, pids_levels)
#                                  = max(1, min(cores - reserve_cores,
#                                               min(avail, ceiling) / per_job_kb,
#                                               (nproc_lim - threads_used - thread_reserve(nproc_lim)) / thr_per_job,
#                                               pids_slack(pids_levels) / thr_per_job))
#                                    the last term only when the cgroup chain has a pids limit (pids.max is what
#                                    makes fork/clone fail with EAGAIN inside a scope; RLIMIT_NPROC is per uid)
#   pids_slack(levels, raise=0)    = min over EVERY limited level i of (free_i - max(thread_reserve(limit_i), raise))
#                                    (review r3 R3-A: the reserve grows with each level's own limit, so the level with
#                                     the least RAW headroom is not always the binding one; the binding level is the one
#                                     with the least slack, ties keep the deepest level; hc_derive_pids_binding)
#   thread_reserve(nproc_lim, cores)
#                                  = min(max(1024, 64 * cores, nproc_lim * 5 / 100), nproc_lim / 2)
#                                    (§12.12 headroom: never below the historical 1024 where the limit
#                                     allows it, raised by core count (thread DEMAND grows with cores) and
#                                     by large limits; never more than half the limit, which would make
#                                     every run impossible)
#   timeout_scale_pct(cores, load_x100)
#                                  = clamp(100 * max(1, 4/cores) * max(1, load/cores), 100, 1000)
#                                    (reference host for every literal timeout: 4 cores, unloaded;
#                                     a slower or busier host gets proportionally longer budgets,
#                                     never shorter ones, never more than 10x)
#   scale_timeout(base_s, pct)     = ceil(base_s * pct / 100)
#   mem_floor_kb(need_kb, total)   = min(need_kb, ceiling_kb(total))  -- a requirement larger than
#                                    the §12.6 ceiling can never be met; it is capped, and the cap is
#                                    reported by hc_derive_mem_floor_capped (exit 3) so the caller can
#                                    say so honestly instead of refusing forever.
#   disk_floor_bytes(vol_total, expected_write)
#                                  = max(2 * expected_write, min(vol_total * 5 / 100, 60 GiB), 1 GiB)
#   jobs exit 3: even ONE job does not fit (memory or thread headroom); 1 is still printed so a caller
#                may run serially, but it must report the over-commit (the ceiling is never silently broken)
#   cgroup walk (hc_cg_walk root rel): mem_limit_kb = min over the chain of min(memory.max, memory.high);
#                mem_free_kb = min over the chain of (limit - memory.current + inactive_file), >= 0
#                (inactive file cache is reclaimable, active is not counted); cpu = min over the chain of
#                ceil(quota / period); pids_levels = EVERY level with a pids limit as `free:limit`, deepest first,
#                comma-separated, free = pids.max - pids.current, >= 0 (the binding level is chosen by
#                hc_derive_pids_binding, never by the walk); a field with no limit anywhere prints `max`.
#                Every number read is decimal (leading zeros stripped); cpu.max is exactly one line of two fields
#                (`max <period>` or `<quota> <period>`, period > 0), a trailing newline optional. The walk is checked
#                against an independent oracle (scripts/lib/test_host_capacity_oracle.py) over many chain shapes.
#                Controllers read: memory (memory.max, memory.high, memory.current, memory.stat), cpu (cpu.max),
#                pids (pids.max, pids.current). cgroup v1 / hybrid hosts are NOT read (no unified "0::" line or no
#                v2 files): the walk then reports `max` and only the host-wide measurements bind (honest gap).
#
# Exit codes: 0 ok, 2 bad input / unmeasurable, 3 (mem_floor_capped only) requirement exceeds ceiling.
# Dependencies: POSIX sh, awk, ps, df, nproc (all optional - a missing tool yields "unmeasurable").
# Cross-refs: Constitution §12.6, §12.9, §12.11, §12.12, §11.4.6, §11.4.35, §11.4.201, §11.4.225.

_hc_isnum() { case ${1-} in ''|*[!0-9]*) return 1 ;; esac; [ "${#1}" -le 18 ]; }   # <= 18 digits: inside int64
_hc_pct()   { printf '%s' "$(( $1 / 100 * $2 + $1 % 100 * $2 / 100 ))"; }        # x * pct / 100 without overflow (quoted: r7 N2)
_hc_norm()  { _hc_v=$1; while :; do case $_hc_v in 0?*) _hc_v=${_hc_v#0} ;; *) break ;; esac; done; printf '%s' "$_hc_v"; }
_hc_min()   { if [ "$1" -lt "$2" ]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
_hc_max()   { if [ "$1" -gt "$2" ]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
_hc_clamp() { _hc_c=$(_hc_max "$1" "$2"); _hc_min "$_hc_c" "$3"; }
_hc_notice() { printf 'host_capacity: NOTICE %s\n' "$*" >&2; }   # a documented fallback is announced on stderr (r7 N9)

# ----------------------------------------------------------------- measure ---
# hc_cg_walk <cgroup_root> <relative_path> [all|memory|cpu|pids]: walk the cgroup and every ancestor (pure: no env, a
#   fixture tree tests it). Prints "<mem_limit_kb|max> <mem_free_kb|max> <cpus|max> <pids_levels|max>", pids_levels =
#   every level with a pids limit as `free:limit`, deepest first, comma-separated. With a controller selector only that
#   controller's files are read and the other fields print `-` (review r3: a malformed pids.max used to fail the memory
#   measurement first, so the pids branch of a caller was unreachable). Exit 2 when a limit file of a read controller
#   exists but is unreadable or malformed, or on a bad argument.
hc_cg_walk() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _root=${1-}; _rel=${2-}; _sel=${3:-all}
  [ -n "$_root" ] && [ -d "$_root" ] || return 2
  case $_rel in /*|'') ;; *) return 2 ;; esac
  case $_sel in all|memory|cpu|pids) ;; *) return 2 ;; esac
  # review dynlim_r1 F9: a `.` or `..` segment (the kernel prints `0::/../..` for a process outside its cgroup namespace
  #   root) cannot be walked textually: it is unmeasurable, never "no limit"
  case /${_rel#/}/ in */../*|*/./*) _hc_notice "hc_cg_walk: cgroup path '$_rel' has a . or .. segment (outside the cgroup namespace root?); unmeasurable, refused"; return 2 ;; esac
  _d="$_root${_rel%/}"; _lim=max; _free=max; _cpu=max; _pids=max   # `/` is the root itself (read once, review r4)
  # the process's OWN level must exist: when it does not, no limit of its real cgroup is ever read, and the walk would
  #   climb to the root and print "no limit" (review dynlim_r1 F9). The ancestors of an existing level always exist on v2.
  [ -d "$_d" ] || { _hc_notice "hc_cg_walk: own cgroup level '$_rel' does not exist under $_root; unmeasurable, refused (never read as no limit)"; return 2; }
  while :; do
    # review r3 I: a level directory that exists but cannot be searched hides its limit files (`[ -e ]` is false): refused
    if [ -d "$_d" ] && [ ! -x "$_d" ]; then return 2; fi
    if [ -d "$_d" ]; then
      case $_sel in all|memory)
      _l=max
      for _f in memory.max memory.high; do
        [ -e "$_d/$_f" ] || continue
        [ -r "$_d/$_f" ] || return 2
        _v=$(cat "$_d/$_f" 2>/dev/null) || return 2
        case $_v in max) ;; *) _hc_isnum "$_v" || return 2; _v=$(( $(_hc_norm "$_v") / 1024 ))
             if [ "$_l" = max ]; then _l=$_v; else _l=$(_hc_min "$_l" "$_v"); fi ;; esac
      done
      if [ "$_l" != max ]; then
        if [ "$_lim" = max ]; then _lim=$_l; else _lim=$(_hc_min "$_lim" "$_l"); fi
        [ -r "$_d/memory.current" ] || return 2
        _cur=$(cat "$_d/memory.current" 2>/dev/null) || return 2; _hc_isnum "$_cur" || return 2; _cur=$(_hc_norm "$_cur")
        _ina=0   # leading zeros are decimal (review r5: `$(( 0123 / 1024 ))` is octal, `08...` an arithmetic error)
        if [ -r "$_d/memory.stat" ]; then
          if _ina=$(awk '$1=="inactive_file"{print $2; exit}' "$_d/memory.stat" 2>/dev/null) && _hc_isnum "$_ina"; then
            _ina=$(_hc_norm "$_ina"); else _ina=0; fi   # a failed or malformed read adds nothing (r7 fallback table)
        fi
        _fr=$(( _l - _cur / 1024 + _ina / 1024 )); [ "$_fr" -ge 0 ] || _fr=0
        if [ "$_free" = max ]; then _free=$_fr; else _free=$(_hc_min "$_free" "$_fr"); fi
      fi ;;
      esac
      case $_sel in all|cpu)
      if [ -e "$_d/cpu.max" ]; then
        [ -r "$_d/cpu.max" ] || return 2
        # cat, not `read -r`: a file without a trailing newline made read fail at EOF (review r5); one line, two fields
        _cm=$(cat "$_d/cpu.max" 2>/dev/null) || return 2
        case $_cm in *"
"*) return 2 ;; esac
        set -f; set -- $_cm; _q=${1-}; _p=${2-}; _x=${3-}
        # review dynlim_r1 F10: the period and "no extra field" are validated for a `max` quota too (a bare `max` is malformed)
        [ -z "$_x" ] && _hc_isnum "$_p" || return 2
        _p=$(_hc_norm "$_p"); [ "$_p" -gt 0 ] || return 2
        if [ "$_q" != max ]; then
          _hc_isnum "$_q" || return 2
          _q=$(_hc_norm "$_q")
          _c=$(( (_q + _p - 1) / _p )); [ "$_c" -ge 1 ] || _c=1
          if [ "$_cpu" = max ]; then _cpu=$_c; else _cpu=$(_hc_min "$_cpu" "$_c"); fi
        fi
      fi ;;
      esac
      case $_sel in all|pids)
      if [ -e "$_d/pids.max" ]; then
        [ -r "$_d/pids.max" ] || return 2
        _pm=$(cat "$_d/pids.max" 2>/dev/null) || return 2
        if [ "$_pm" != max ]; then
          _hc_isnum "$_pm" || return 2; _pm=$(_hc_norm "$_pm")
          [ -r "$_d/pids.current" ] || return 2
          _pc=$(cat "$_d/pids.current" 2>/dev/null) || return 2; _hc_isnum "$_pc" || return 2
          _ph=$(( _pm - $(_hc_norm "$_pc") )); [ "$_ph" -ge 0 ] || _ph=0
          if [ "$_pids" = max ]; then _pids="$_ph:$_pm"; else _pids="$_pids,$_ph:$_pm"; fi
        fi
      fi ;;
      esac
    fi
    [ "$_d" = "$_root" ] && break
    _d=${_d%/*}; [ -n "$_d" ] || break
    case $_d in "$_root"*) ;; *) break ;; esac
  done
  case $_sel in memory) _cpu=-; _pids=- ;; cpu) _lim=-; _free=-; _pids=- ;; pids) _lim=-; _free=-; _cpu=- ;; esac
  printf '%s %s %s %s\n' "$_lim" "$_free" "$_cpu" "$_pids"
)
# _hc_cg_live_at <proc_cgroup_file> <cgroup_root> [controller]: hc_cg_walk for the process whose cgroup file is given
#   (cgroup v2 unified line "0::<path>"). An unreadable or absent file, or a v2 line without the cgroup root directory,
#   is unmeasurable => exit 2 (review r3 I: never read as "no limit"). A readable file with no v2 line (cgroup v1) or an
#   empty path => "max max max max" (only the host-wide measurements bind; v1 limits are NOT read, an honest gap).
#   Pure (no fixed path), so a fixture tests every branch (review r7 table).
_hc_cg_live_at() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  [ $# -ge 2 ] || return 2
  _pf=$1; _cr=$2; shift 2
  _all=$(cat "$_pf" 2>/dev/null) || return 2
  _rel=$(printf '%s\n' "$_all" | sed -n 's/^0:://p' | head -n 1)
  [ -n "$_rel" ] || { printf 'max max max max\n'; return 0; }
  [ -d "$_cr" ] || return 2
  hc_cg_walk "$_cr" "$_rel" "$@"
)
# _hc_cg_live [controller]: the walk for THIS process.
_hc_cg_live() { _hc_cg_live_at /proc/self/cgroup /sys/fs/cgroup "$@"; }
# hc_measure_cores: CPUs this process may use = min(affinity nproc, cgroup cpu.max quota over the whole chain).
hc_measure_cores() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _n=$(nproc 2>/dev/null) || _n=""
  _hc_isnum "$_n" || return 2
  _w=$(_hc_cg_live cpu) || return 2
  set -f; set -- $_w   # no pathname expansion of the walk's fields; a non-numeric field is refused, never forwarded
  [ "${3-}" = max ] || _hc_isnum "${3-}" || return 2
  [ "$3" = max ] || _n=$(_hc_min "$_n" "$3")
  printf '%s\n' "$_n"
)
_hc_meminfo() { awk -v k="$1:" '$1==k {print $2; exit}' "${2:-/proc/meminfo}" 2>/dev/null; }   # [file] = a /proc/meminfo-shaped fixture (review r8 F2)
# hc_measure_mem_total_kb: min(MemTotal, effective cgroup limit = min of memory.max/memory.high over the chain).
hc_measure_mem_total_kb() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _t=$(_hc_meminfo MemTotal); _hc_isnum "$_t" || return 2
  _w=$(_hc_cg_live memory) || return 2
  set -f; set -- $_w
  [ "${1-}" = max ] || _hc_isnum "${1-}" || return 2
  [ "$1" = max ] || _t=$(_hc_min "$_t" "$1")
  printf '%s\n' "$_t"
)
# hc_measure_mem_avail_kb: min(MemAvailable, the smallest cgroup headroom over the chain).
hc_measure_mem_avail_kb() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _a=$(_hc_meminfo MemAvailable); _hc_isnum "$_a" || return 2
  _w=$(_hc_cg_live memory) || return 2
  set -f; set -- $_w
  [ "${2-}" = max ] || _hc_isnum "${2-}" || return 2
  [ "$2" = max ] || _a=$(_hc_min "$_a" "$2")
  printf '%s\n' "$_a"
)
# hc_measure_pids_headroom: every cgroup pids level of the chain as "free:limit[,free:limit...]" (deepest first), or `max`.
#   Feed it to hc_derive_pids_binding / hc_derive_jobs, which choose the binding level (review r3 R3-A).
hc_measure_pids_headroom() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _w=$(_hc_cg_live pids) || return 2
  set -f; set -- $_w
  case ${4-} in max) ;; ''|*[!0-9:,]*) return 2 ;; esac
  printf '%s\n' "$4"
)
# hc_measure_nproc_limit: soft RLIMIT_NPROC, or `unlimited`.
hc_measure_nproc_limit() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _v=$(awk '/^Max processes[ \t]/ && NF >= 4 {print $3; exit}' /proc/self/limits 2>/dev/null)
  # shellcheck disable=SC3045
  [ -n "$_v" ] || _v=$(ulimit -u 2>/dev/null)  # host-limit: derived measurement of RLIMIT_NPROC, not a limit
  case $_v in unlimited) printf 'unlimited\n' ;; *) _hc_isnum "$_v" || return 2; printf '%s\n' "$_v" ;; esac
)
# hc_measure_threads_used: threads owned by the real uid (§12.12 census).
hc_measure_threads_used() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _o=$(ps -L --no-headers -U "$(id -ru)" 2>/dev/null) || return 2
  [ -n "$_o" ] || return 2
  printf '%s\n' "$_o" | grep -c ''
)
# hc_measure_load_x100 [file]: 1-minute load average x 100 (file defaults to /proc/loadavg; a /proc/loadavg-shaped
#   fixture lets the real awk be tested on a controlled input, review r8 F2).
hc_measure_load_x100() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  awk '$1 ~ /^[0-9]+(\.[0-9]+)?$/ { printf "%d\n", int($1 * 100 + 0.5) }' "${1:-/proc/loadavg}" 2>/dev/null | grep -E '^[0-9]+$' || return 2  # host-limit: derived measurement of load
)
# hc_measure_disk_free_bytes <path> / hc_measure_disk_total_bytes <path>
hc_measure_disk_free_bytes()  ( _d=$(df -B1 --output=avail "${1:-.}" 2>/dev/null | tail -n 1 | tr -d ' '); _hc_isnum "$_d" || return 2; printf '%s\n' "$_d"; )
hc_measure_disk_total_bytes() ( _d=$(df -B1 --output=size  "${1:-.}" 2>/dev/null | tail -n 1 | tr -d ' '); _hc_isnum "$_d" || return 2; printf '%s\n' "$_d"; )

# ------------------------------------------------------------------ derive ---
# hc_derive_ceiling_kb <mem_total_kb>                         §12.6 60% ceiling
hc_derive_ceiling_kb() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _hc_isnum "${1-}" || return 2; _t=$(_hc_norm "$1"); [ "$_t" -ge 1 ] || return 2
  _hc_pct "$_t" 60; printf '\n'  # host-limit: constant the §12.6 60% ceiling itself
)
# hc_derive_reserve_cores <cores>
hc_derive_reserve_cores() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _hc_isnum "${1-}" || return 2; _c=$(_hc_norm "$1"); [ "$_c" -ge 1 ] || return 2
  _hc_max 1 $(( _c / 8 )); printf '\n'
)
# hc_derive_thread_reserve <nproc_limit|unlimited> [cores]   (cores default 1)
hc_derive_thread_reserve() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _c=${2:-1}; _hc_isnum "$_c" || return 2; _c=$(_hc_norm "$_c"); [ "$_c" -ge 1 ] || return 2
  [ "$_c" -le 1000000000000000 ] || _c=1000000000000000   # host-limit: constant int64 saturation (64 * cores must not wrap)
  _r=$(_hc_max 1024 $(( 64 * _c )))   # host-limit: constant §12.12 historical floor and per-core thread demand
  case ${1-} in unlimited) printf '%s\n' "$_r"; return 0 ;; esac
  _hc_isnum "${1-}" || return 2; _l=$(_hc_norm "$1")
  _r=$(_hc_max "$_r" "$(_hc_pct "$_l" 5)")
  _hc_min "$_r" $(( _l / 2 )); printf '\n'
)
# hc_derive_pids_binding <cores> <pids_levels|max> [raise]: the BINDING cgroup pids level = the level with the least slack,
#   free - max(thread_reserve(limit, cores), raise). The reserve grows with each level's OWN limit, so the level with the
#   least raw headroom is not always the binding one (review r3 R3-A: a scope with 1500 free of 6000 hid a user slice
#   with 2000 free of 40000, whose own reserve of 2000 was unmet). Ties keep the level listed first (hc_cg_walk lists the
#   deepest first). Prints "<free> <limit> <reserve>" of that level (reserve = the one compared, raise included), or
#   `max` when no level has a pids limit. One implementation for hc_derive_jobs and the codegraph preflight (§11.4.274).
hc_derive_pids_binding() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  set -f   # the level list is split on commas below: no pathname expansion of its pieces
  _hc_isnum "${1-}" || return 2; _c=$(_hc_norm "$1"); [ "$_c" -ge 1 ] || return 2
  _rs=${3:-0}; _hc_isnum "$_rs" || return 2; _rs=$(_hc_norm "$_rs")
  case ${2-} in max) printf 'max\n'; return 0 ;; ''|,*|*,|*,,*) return 2 ;; esac
  _bs=''; _out=''
  IFS=,; set -- $2; unset IFS   # restore the DEFAULT IFS (r7 N2: restoring a caller's empty IFS kept splitting off)
  for _e in "$@"; do
    case $_e in *:*:*|:*|*:) return 2 ;; *:*) ;; *) return 2 ;; esac
    _f=${_e%%:*}; _l=${_e#*:}
    _hc_isnum "$_f" && _hc_isnum "$_l" || return 2
    _f=$(_hc_norm "$_f"); _l=$(_hc_norm "$_l"); [ "$_l" -ge 1 ] || return 2
    _r=$(hc_derive_thread_reserve "$_l" "$_c") || return 2
    _r=$(_hc_max "$_r" "$_rs")
    _s=$(( _f - _r ))
    if [ -z "$_bs" ] || [ "$_s" -lt "$_bs" ]; then _bs=$_s; _out="$_f $_l $_r"; fi
  done
  [ -n "$_out" ] || return 2
  printf '%s\n' "$_out"
)
# hc_derive_jobs <cores> <mem_avail_kb> <mem_total_kb> <per_job_kb> <nproc_limit|unlimited> <threads_used>
#                [threads_per_job] [pids_levels|max] [nocpu]   (pids_levels comes from hc_measure_pids_headroom: every
#                limited cgroup pids level as free:limit; `nocpu` drops only the CPU-reserve bound, for the HELIX_JOBS
#                override cap; any other 9th argument is exit 2)
hc_derive_jobs() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  [ $# -ge 6 ] || return 2
  for _x in "$1" "$2" "$3" "$4" "$6"; do _hc_isnum "$_x" || return 2; done
  _c=$(_hc_norm "$1"); _a=$(_hc_norm "$2"); _t=$(_hc_norm "$3"); _pj=$(_hc_norm "$4"); _u=$(_hc_norm "$6")
  _tpj=${7:-1}; _hc_isnum "$_tpj" || return 2; _tpj=$(_hc_norm "$_tpj")
  [ "$_c" -ge 1 ] && [ "$_t" -ge 1 ] && [ "$_pj" -ge 1 ] && [ "$_tpj" -ge 1 ] || return 2
  case ${9-} in ''|nocpu) ;; *) return 2 ;; esac
  _ceil=$(hc_derive_ceiling_kb "$_t")
  _mb=$(( $(_hc_min "$_a" "$_ceil") / _pj ))
  if [ "${9-}" = nocpu ]; then
    _j=$_mb   # override cap (hc_jobs): every bound except the CPU reserve; the thread reserves still use the REAL cores
  else
    _rc=$(hc_derive_reserve_cores "$_c")
    _j=$(( _c - _rc )); [ "$_j" -ge 1 ] || _j=1
    _j=$(_hc_min "$_j" "$_mb")
  fi
  if [ "$5" != unlimited ]; then
    _hc_isnum "$5" || return 2
    _l=$(_hc_norm "$5"); _tr=$(hc_derive_thread_reserve "$_l" "$_c")
    _tb=$(( (_l - _u - _tr) / _tpj ))
    _j=$(_hc_min "$_j" "$_tb")
  fi
  _bind=$(hc_derive_pids_binding "$_c" "${8:-max}") || return 2   # "<free> <limit> <reserve>" of the binding level, or max
  if [ "$_bind" != max ]; then
    _pf=${_bind%% *}; _pr=${_bind##* }
    _pb=$(( (_pf - _pr) / _tpj ))
    _j=$(_hc_min "$_j" "$_pb")
  fi
  if [ "$_j" -ge 1 ]; then printf '%s\n' "$_j"; return 0; fi
  printf '1\n'; return 3   # even one job breaks the memory ceiling or the thread reserve: caller must report it
)
# hc_derive_timeout_scale_pct <cores> <load_x100>
hc_derive_timeout_scale_pct() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _hc_isnum "${1-}" && _hc_isnum "${2-}" || return 2
  _c=$(_hc_norm "$1"); _l=$(_hc_norm "$2"); [ "$_c" -ge 1 ] || return 2
  _f1=$(_hc_max 100 $(( 400 / _c )))            # weak-CPU factor x100 (reference 4 cores)
  _f2=$(_hc_max 100 $(( _l / _c )))             # load-per-core factor x100
  [ "$_f2" -le 1000 ] || _f2=1000                # saturate: the result is clamped at 1000 anyway; _f1 * _f2 stays in int64
  _hc_clamp $(( _f1 * _f2 / 100 )) 100 1000; printf '\n'
)
# hc_derive_scaled_timeout <base_seconds> <scale_pct>
hc_derive_scaled_timeout() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _hc_isnum "${1-}" && _hc_isnum "${2-}" || return 2
  _b=$(_hc_norm "$1"); _p=$(_hc_clamp "$(_hc_norm "$2")" 100 1000)   # a scale never shortens and never exceeds x10
  [ "$_b" -le 1000000000000000 ] || _b=1000000000000000             # saturate: (b * 1000) stays inside int64
  printf '%s\n' $(( (_b * _p + 99) / 100 ))
)
# hc_derive_mem_floor_kb <need_kb> <mem_total_kb>   (exit 3 when the need exceeds the ceiling; value printed is the cap)
hc_derive_mem_floor_kb() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _hc_isnum "${1-}" || return 2
  _ce=$(hc_derive_ceiling_kb "${2-}") || return 2
  _n=$(_hc_norm "$1")
  if [ "$_n" -gt "$_ce" ]; then printf '%s\n' "$_ce"; return 3; fi
  printf '%s\n' "$_n"
)
# hc_derive_disk_floor_bytes <volume_total_bytes> <expected_write_bytes>
hc_derive_disk_floor_bytes() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _hc_isnum "${1-}" && _hc_isnum "${2-}" || return 2
  _vt=$(_hc_norm "$1"); _ew=$(_hc_norm "$2")
  _g=1073741824
  _p=$(_hc_min "$(_hc_pct "$_vt" 5)" $(( 60 * _g )))
  _f=$(_hc_max $(( 2 * _ew )) "$_p"); _hc_max "$_f" "$_g"; printf '\n'
)

# ------------------------------------------------------------ live wrappers ---
# hc_timeout_scale_pct: HELIX_TIMEOUT_SCALE (DATA) wins when it is a decimal >= 100; else derived.
hc_timeout_scale_pct() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  if _hc_isnum "${HELIX_TIMEOUT_SCALE-}" && [ "$(_hc_norm "$HELIX_TIMEOUT_SCALE")" -ge 100 ]; then
    _hc_min "$(_hc_norm "$HELIX_TIMEOUT_SCALE")" 1000; printf '\n'; return 0   # same x10 ceiling as the derived scale
  fi
  [ -z "${HELIX_TIMEOUT_SCALE-}" ] || _hc_notice "hc_timeout_scale_pct: HELIX_TIMEOUT_SCALE='$HELIX_TIMEOUT_SCALE' is not a decimal >= 100; ignored, the scale is derived (review r8 F9)"
  _c=$(hc_measure_cores) || { _hc_notice "hc_timeout_scale_pct: core count unmeasurable; scale 100 (the reference budget, unscaled)"; printf '100\n'; return 0; }
  _l=$(hc_measure_load_x100) || { _hc_notice "hc_timeout_scale_pct: load unmeasurable; load factor 1 (load taken as 0)"; _l=0; }
  hc_derive_timeout_scale_pct "$_c" "$_l"
)
# hc_timeout <base_seconds>: a literal timeout tuned on the 4-core reference host, scaled to this host.
hc_timeout() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _hc_isnum "${1-}" || return 2
  _s=$(hc_timeout_scale_pct)
  hc_derive_scaled_timeout "$1" "$_s"
)
# hc_jobs <per_job_kb> [threads_per_job]: HELIX_JOBS (DATA) wins when it is a decimal >= 1, capped by the derived limit's
# memory, thread and cgroup pids bounds; otherwise derived. Unmeasurable MEMORY => exit 2 and no output (operator rule:
# fail closed, review r3 G); any other unmeasurable input => 1 job (serial, §11.4.201(4)). Exit 3: see hc_derive_jobs.
hc_jobs() (
  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local
  _pj=${1:-1048576}; _tp=${2:-1}
  _a=$(hc_measure_mem_avail_kb) && _t=$(hc_measure_mem_total_kb) \
    || { _hc_notice "hc_jobs: memory unmeasurable; refused (no job count, fail closed)"; return 2; }
  _c=$(hc_measure_cores) \
    && _l=$(hc_measure_nproc_limit) && _u=$(hc_measure_threads_used) && _p=$(hc_measure_pids_headroom) \
    || { _hc_notice "hc_jobs: capacity unmeasurable (cores, RLIMIT_NPROC, threads or cgroup pids); 1 job, HELIX_JOBS not applied"; printf '1\n'; return 0; }
  _drc=0; _d=$(hc_derive_jobs "$_c" "$_a" "$_t" "$_pj" "$_l" "$_u" "$_tp" "$_p") || _drc=$?   # `|| ` keeps a caller's set -e from eating the documented 1
  [ "$_drc" -eq 0 ] || { printf '1\n'; return "$_drc"; }
  if _hc_isnum "${HELIX_JOBS-}" && [ "$(_hc_norm "$HELIX_JOBS")" -ge 1 ]; then
    _o=$(_hc_norm "$HELIX_JOBS")
    # the override may exceed the CPU-reserve bound but never the memory, thread or cgroup pids bounds (review r2: the
    # old cap passed 1000000 cores, which inflated the per-core thread reserve and collapsed the cap to 1)
    _mem_cap=$(hc_derive_jobs "$_c" "$_a" "$_t" "$_pj" "$_l" "$_u" "$_tp" "$_p" nocpu) || _mem_cap=1   # host-limit: constant one job is the floor when the memory bound cannot be derived
    _hc_min "$_o" "$_mem_cap"; printf '\n'; return 0
  fi
  [ -z "${HELIX_JOBS-}" ] || _hc_notice "hc_jobs: HELIX_JOBS='$HELIX_JOBS' is not a decimal >= 1; ignored, the job count is derived (review r8 F9)"   # host-limit: override notice naming the HELIX_JOBS override variable
  printf '%s\n' "$_d"
)
# hc_ceiling_kb: §12.6 ceiling for this host.
hc_ceiling_kb() ( _t=$(hc_measure_mem_total_kb) || exit 2; hc_derive_ceiling_kb "$_t" )
