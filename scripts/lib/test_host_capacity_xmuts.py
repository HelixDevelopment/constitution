import sys
# test_host_capacity_xmuts.py - exact-text mutants for scripts/lib/test_host_capacity_mutation.sh (review r7).
# Usage: python3 test_host_capacity_xmuts.py count | name <i> | apply <i> <library-copy>   Exit: 0, or 3 when an old
# text does not occur exactly once (the harness reports the mutant BROKEN). Read-only except the named copy.
# Exact-text mutants of scripts/lib/host_capacity.sh (review r7). Each old text must occur exactly once, or BROKEN.
U = "  unset IFS   # split with the default IFS whatever the caller uses (review r7 N2); the subshell keeps it local\n"
M = [
 ("RH-1 memory.current unreadable read as 0 (adapted to the r7 table line: the read error now refuses too)", [
   ('        [ -r "$_d/memory.current" ] || return 2\n', '        :\n'),
   ('        _cur=$(cat "$_d/memory.current" 2>/dev/null) || return 2; _hc_isnum "$_cur" || return 2; _cur=$(_hc_norm "$_cur")',
    '        _cur=$(cat "$_d/memory.current" 2>/dev/null) || _cur=0; _hc_isnum "$_cur" || _cur=0; _cur=$(_hc_norm "$_cur")')]),
 ("RH-2 unreadable cpu.max read as max", [
   ('        [ -r "$_d/cpu.max" ] || return 2\n', '        :\n'),
   ('        _cm=$(cat "$_d/cpu.max" 2>/dev/null) || return 2', '        _cm=$(cat "$_d/cpu.max" 2>/dev/null) || _cm=max')]),
 ("RH-3 pids.current unreadable read as 0 (adapted to the r7 table line: the read error now refuses too)", [
   ('          [ -r "$_d/pids.current" ] || return 2\n', '          :\n'),
   ('_pc=$(cat "$_d/pids.current" 2>/dev/null) || return 2; _hc_isnum "$_pc" || return 2',
    '_pc=$(cat "$_d/pids.current" 2>/dev/null) || _pc=0; _hc_isnum "$_pc" || _pc=0')]),
 ("RH-5 unmeasurable timeout scale is x10 not x1 (adapted to the r7 line)",
  [("; printf '100\\n'; return 0; }", "; printf '1000\\n'; return 0; }")]),
 ("RH-6 unmeasurable host gets 4 jobs not 1 (adapted to the r7 line)",
  [("; printf '1\\n'; return 0; }", "; printf '4\\n'; return 0; }")]),
 ("RH-7 per-job memory bound ignores the 60% ceiling",
  [('  _mb=$(( $(_hc_min "$_a" "$_ceil") / _pj ))', '  _mb=$(( _a / _pj ))')]),
 ("RH-8 19-digit numbers accepted (int64 overflow)", [('[ "${#1}" -le 18 ]; }', '[ "${#1}" -le 19 ]; }')]),
 ("RH-17 HELIX_JOBS=0 accepted as an override", [  # host-limit: test-fixture RH-17 mutant label naming the override value it accepts
   ('if _hc_isnum "${HELIX_JOBS-}" && [ "$(_hc_norm "$HELIX_JOBS")" -ge 1 ]; then',
    'if _hc_isnum "${HELIX_JOBS-}" && [ "$(_hc_norm "$HELIX_JOBS")" -ge 0 ]; then')]),
 ("RH-18 the measured load is ignored (adapted to the r7 line)", [
   ('  _l=$(hc_measure_load_x100) || { _hc_notice "hc_timeout_scale_pct: load unmeasurable; load factor 1 (load taken as 0)"; _l=0; }\n',
    '  _l=0\n')]),
 ("R7-H1 hc_measure_cores splits with the caller IFS", [("hc_measure_cores() (\n" + U, "hc_measure_cores() (\n")]),
 ("R7-H2 hc_measure_mem_total_kb splits with the caller IFS", [("hc_measure_mem_total_kb() (\n" + U, "hc_measure_mem_total_kb() (\n")]),
 ("R7-H3 hc_measure_mem_avail_kb splits with the caller IFS", [("hc_measure_mem_avail_kb() (\n" + U, "hc_measure_mem_avail_kb() (\n")]),
 ("R7-H4 hc_measure_pids_headroom splits with the caller IFS", [("hc_measure_pids_headroom() (\n" + U, "hc_measure_pids_headroom() (\n")]),
 ("R7-H5 hc_derive_timeout_scale_pct splits with the caller IFS",
  [("hc_derive_timeout_scale_pct() (\n" + U, "hc_derive_timeout_scale_pct() (\n")]),
 ("R7-H6 _hc_pct result unquoted again",
  [("printf '%s' \"$(( $1 / 100 * $2 + $1 % 100 * $2 / 100 ))\"", "printf '%s' $(( $1 / 100 * $2 + $1 % 100 * $2 / 100 ))")]),
 ("R7-H7 pids_binding splits the level list without IFS=, (the level list stays one field)",
  [("  IFS=,; set -- $2; unset IFS", "  set -- $2; unset IFS")]),
 ("R7-H8 notices go to stdout",
  [("printf 'host_capacity: NOTICE %s\\n' \"$*\" >&2; }", "printf 'host_capacity: NOTICE %s\\n' \"$*\"; }")]),
 ("R7-H9 jobs fallback notice dropped", [('{ _hc_notice "hc_jobs: capacity unmeasurable', '{ : "hc_jobs: capacity unmeasurable')]),
 ("R7-H10 scale fallback notice dropped",
  [('{ _hc_notice "hc_timeout_scale_pct: core count unmeasurable', '{ : "hc_timeout_scale_pct: core count unmeasurable')]),
 ("R7-H11 load fallback notice dropped",
  [('{ _hc_notice "hc_timeout_scale_pct: load unmeasurable', '{ : "hc_timeout_scale_pct: load unmeasurable')]),
 ("R7-H12 the jobs fallback returns rc 2 instead of the documented 0",
  [("; printf '1\\n'; return 0; }", "; printf '1\\n'; return 2; }")]),
 ("R7-H13 the scale fallback returns rc 2 instead of the documented 0",
  [("; printf '100\\n'; return 0; }", "; printf '100\\n'; return 2; }")]),
 ("R7-H14 hc_cg_walk splits cpu.max with the caller IFS", [("hc_cg_walk() (\n" + U, "hc_cg_walk() (\n")]),
 # r7 fallback / error table (round-2 fixer): one own mutant per newly pinned branch
 ("R7-H15 a failed memory.current read keeps its partial output",
  [('_cur=$(cat "$_d/memory.current" 2>/dev/null) || return 2;', '_cur=$(cat "$_d/memory.current" 2>/dev/null) || :;')]),
 ("R7-H16 a failed pids.current read keeps its partial output",
  [('_pc=$(cat "$_d/pids.current" 2>/dev/null) || return 2;', '_pc=$(cat "$_d/pids.current" 2>/dev/null) || :;')]),
 ("R7-H17 a failed inactive_file read keeps its partial output",
  [('"$_d/memory.stat" 2>/dev/null) && _hc_isnum', '"$_d/memory.stat" 2>/dev/null; true) && _hc_isnum')]),
 ("R7-H18 _hc_cg_live_at: no v2 line refuses instead of answering max",
  [("[ -n \"$_rel\" ] || { printf 'max max max max\\n'; return 0; }",
    "[ -n \"$_rel\" ] || { printf 'max max max max\\n'; return 2; }")]),
 ("R9-H1 _hc_cg_live_at: an unreadable /proc cgroup file read as no limit",
  [('_all=$(cat "$_pf" 2>/dev/null) || return 2', '_all=$(cat "$_pf" 2>/dev/null) || :')]),
 ("R9-H2 _hc_cg_live_at: a missing cgroup root read as no limit",
  [('[ -d "$_cr" ] || return 2\n  hc_cg_walk', "[ -d \"$_cr\" ] || { printf 'max max max max\\n'; return 0; }\n  hc_cg_walk")]),
 ("R7-H19 _hc_cg_live_at drops the controller argument",
  [('  hc_cg_walk "$_cr" "$_rel" "$@"', '  hc_cg_walk "$_cr" "$_rel"')]),
 ("R7-H20 a failed nproc keeps its partial output",
  [('_n=$(nproc 2>/dev/null) || _n=""', '_n=$(nproc 2>/dev/null) || :')]),
 ("R7-H21 a failed ps keeps its partial output",
  [('_o=$(ps -L --no-headers -U "$(id -ru)" 2>/dev/null) || return 2', '_o=$(ps -L --no-headers -U "$(id -ru)" 2>/dev/null) || :')]),
 ("R7-H22 the ulimit -u fallback of the nproc limit dropped",
  [('[ -n "$_v" ] || _v=$(ulimit -u 2>/dev/null)', '[ -n "$_v" ] || :')]),  # host-limit: test-fixture R7-H22 mutant text (the library's own ulimit -u fallback line)
 ("R7-H23 hc_ceiling_kb uses a total whose measurement failed",
  [('hc_ceiling_kb() ( _t=$(hc_measure_mem_total_kb) || exit 2;', 'hc_ceiling_kb() ( _t=$(hc_measure_mem_total_kb) || :;')]),
 ("R7-H24 the one-core job fallback is 2 instead of 1", [('[ "$_j" -ge 1 ] || _j=1', '[ "$_j" -ge 1 ] || _j=2')]),
 # review r8 F2: the measuring-command ARGUMENTS (success values on real commands); H-own4/5/8 = the reviewer's own mutants
 ("R8-H4 load x10 instead of x100 (reviewer H-own4)", [('int($1 * 100 + 0.5)', 'int($1 * 10 + 0.5)')]),
 ("R8-H5 ps -L -> ps, the thread census counts processes (reviewer H-own5)", [('ps -L --no-headers -U', 'ps --no-headers -U')]),
 ("R8-H8 df --output=avail -> size, free = total (reviewer H-own8)", [('df -B1 --output=avail', 'df -B1 --output=size')]),
 ("R8-H9 df total reads avail", [('df -B1 --output=size', 'df -B1 --output=avail')]),
 ("R8-H10 load rounding dropped (0.29 -> 28)", [('int($1 * 100 + 0.5)', 'int($1 * 100)')]),
 ("R8-H11 load non-numeric read as 0", [("awk '$1 ~ /^[0-9]+(\\.[0-9]+)?$/ { printf", "awk '{ printf")]),
 ("R8-H12 ps census of every uid, not the real uid", [('ps -L --no-headers -U "$(id -ru)"', 'ps -L --no-headers -A')]),
 ("R8-H13 RLIMIT_NPROC reads the hard limit column", [("/^Max processes[ \\t]/ && NF >= 4 {print $3; exit}", "/^Max processes[ \\t]/ && NF >= 4 {print $4; exit}")]),
 ("R8-H14 meminfo key matched as a prefix", [("awk -v k=\"$1:\" '$1==k {print $2; exit}'", "awk -v k=\"$1\" 'index($1,k)==1 {print $2; exit}'")]),
 ("R8-H15 nproc ignored (cores = 1)", [('_n=$(nproc 2>/dev/null) || _n=""', '_n=$(echo 1) || _n=""')]),
 ("R8-H16 an invalid HELIX_JOBS is ignored without a notice", [('  [ -z "${HELIX_JOBS-}" ] || _hc_notice', '  [ -z "${HELIX_JOBS-}" ] || :   # _hc_notice')]),
 ("R8-H17 an invalid HELIX_TIMEOUT_SCALE is ignored without a notice", [('  [ -z "${HELIX_TIMEOUT_SCALE-}" ] || _hc_notice', '  [ -z "${HELIX_TIMEOUT_SCALE-}" ] || :   # _hc_notice')]),
 ("R8-H18 the notice fires for an empty (unset-like) HELIX_JOBS", [('  [ -z "${HELIX_JOBS-}" ] || _hc_notice', '  _hc_notice')]),
]
if sys.argv[1] == "count":
    print(len(M)); sys.exit(0)
if sys.argv[1] == "name":
    print(M[int(sys.argv[2])][0]); sys.exit(0)
i, path = int(sys.argv[2]), sys.argv[3]
t = open(path).read()
for old, new in M[i][1]:
    if t.count(old) != 1:
        print(f"count {t.count(old)} for {old!r}", file=sys.stderr); sys.exit(3)
    t = t.replace(old, new)
open(path, "w").write(t)
