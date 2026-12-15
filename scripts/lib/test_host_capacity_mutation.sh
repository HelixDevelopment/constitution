#!/usr/bin/env bash
# test_host_capacity_mutation.sh - paired §1.1 mutations for scripts/lib/host_capacity.sh.
# Each mutation copies the library to a mktemp sandbox, applies one sed edit, and runs
# test_host_capacity.sh against the copy: the suite MUST fail (mutation killed). A mutation
# whose sed did not change the file is reported as a broken mutation (not a kill).
# Usage: bash scripts/lib/test_host_capacity_mutation.sh      Exit: 0 all killed, 1 otherwise.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
lib="$here/host_capacity.sh"; test="$here/test_host_capacity.sh"
sb="$(mktemp -d)"; [ -n "$sb" ] && [ -d "$sb" ] || { echo "no sandbox"; exit 1; }
trap 'rm -rf "${sb:?}"' EXIT
muts=(
  "ceiling 60 -> 90|s#_hc_pct \"\$_t\" 60#_hc_pct \"\$_t\" 90#"  # host-limit: test-fixture mutation text
  "drop cpu reserve|s#_j=\$(( _c - _rc ))#_j=\$(( _c ))#"
  "drop memory bound|s#_j=\$(_hc_min \"\$_j\" \"\$_mb\")#:#"
  "drop thread bound|s#_j=\$(_hc_min \"\$_j\" \"\$_tb\")#:#"
  "timeout clamp removed|s#_hc_clamp \$(( _f1 \* _f2 / 100 )) 100 1000#_hc_clamp \$(( _f1 * _f2 / 100 )) 100 99999#"
  "weak-cpu factor removed|s#_f1=\$(_hc_max 100 \$(( 400 / _c )))#_f1=100#"
  "load factor removed|s#_f2=\$(_hc_max 100 \$(( _l / _c )))#_f2=100#"
  "mem floor not capped|s#if \[ \"\$_n\" -gt \"\$_ce\" \]; then#if false; then#"
  "override may shorten|s#\"\$(_hc_norm \"\$HELIX_TIMEOUT_SCALE\")\" -ge 100#\"\$(_hc_norm \"\$HELIX_TIMEOUT_SCALE\")\" -ge 1#"
  "bad input guessed|s#_hc_isnum \"\${1-}\" \&\& _hc_isnum \"\${2-}\" || return 2#:#"
  "RM1 HELIX_JOBS override uncapped|s#_hc_min \"\$_o\" \"\$_mem_cap\"#printf '%s' \"\$_o\"#"
  # host-limit: test-fixture simulated host or tool input for a derivation test
  "RM2 disk floor 1 GiB minimum dropped|s#_hc_max \"\$_f\" \"\$_g\"; printf#printf '%s' \"\$_f\"; printf#"
  "RM3 timeout factors max instead of product|s#_hc_clamp \$(( _f1 \* _f2 / 100 )) 100 1000#_hc_clamp \$(_hc_max \$_f1 \$_f2) 100 1000#"
  "RM4 cgroup cpu.max clamp dropped|s#if \[ \"\$_q\" != max \]; then#if false; then#"
  "RM5 thread reserve back to literal 1024|s#_hc_min \"\$_r\" \$(( _l / 2 )); printf#printf '1024'; printf#"
  "RM6 disk floor ignores the DB size|s#_f=\$(_hc_max \$(( 2 \* _ew )) \"\$_p\")#_f=\$_p#"
  "cgroup walk reads the root only|s#_d=\"\$_root\$_rel\"; _lim=max#_d=\"\$_root\"; _lim=max#"
  "cgroup walk ignores ancestors|s#    _d=\${_d%/\*}; \[ -n \"\$_d\" \] || break#    break#"
  "cgroup headroom ignores memory.current|s#_fr=\$(( _l - _cur / 1024 + _ina / 1024 ))#_fr=\$_l#"
  "jobs over-commit hidden (exit 0)|s#printf '1.n'; return 3#printf '1\\n'; return 0#"
  "scaled timeout overflow unguarded|s#\[ \"\$_b\" -le 1000000000000000 \] || _b=1000000000000000#:#"
  "override uncapped at x10|s#_hc_min \"\$(_hc_norm \"\$HELIX_TIMEOUT_SCALE\")\" 1000#_hc_norm \"\$HELIX_TIMEOUT_SCALE\"#"
  "thread reserve floor 1024 dropped|s#_r=\$(_hc_max 1024 \$(( 64 \* _c )))#_r=\$(( 64 * _c ))#"
  # review r2 F-B (reviewer mutant): per-level min(memory.max, memory.high) turned into max
  "F-B level limit max instead of min|s#else _l=\$(_hc_min \"\$_l\" \"\$_v\")#else _l=\$(_hc_max \"\$_l\" \"\$_v\")#"
  # review r2 F-A: the cgroup pids controller
  "F-A pids bound dropped from jobs|s#_j=\$(_hc_min \"\$_j\" \"\$_pb\")#:#"
  "F-A pids reserve dropped|s#_pb=\$(( (_pf - _pr) / _tpj ))#_pb=\$(( _pf / _tpj ))#"
  "F-A pids walk ignores pids.current|s#_ph=\$(( _pm - \$(_hc_norm \"\$_pc\") ))#_ph=\$_pm#"
  "F-A pids walk keeps the first level only|s#if \[ \"\$_pf\" = max \] || \[ \"\$_ph\" -lt \"\$_pf\" \]; then#if [ \"\$_pf\" = max ]; then#"
  "F-A pids over-limit not floored|s#\[ \"\$_ph\" -ge 0 \] || _ph=0#:#"
  "F-A pids.current missing guessed|s#_hc_isnum \"\$_pc\" || return 2#_hc_isnum \"\$_pc\" || _pc=0#"
  "F-A override cap drops the measured pids|s#\"\$_tp\" \"\$_pf\" \"\$_pl\" nocpu)#\"\$_tp\" max max nocpu)#"
  "override cap keeps the CPU bound|s#\"\$_pl\" nocpu) || _mem_cap=1#\"\$_pl\") || _mem_cap=1#"
  "F-A hc_jobs drops the measured pids|s#\"\$_tp\" \"\$_pf\" \"\$_pl\") || _drc=\$?#\"\$_tp\") || _drc=\$?#"
  # review r2 F-E: the plain assignment form lets a caller's set -e eat the documented 1
  "F-E set -e eats the over-commit 1|s#_drc=0; _d=\$(hc_derive_jobs \(.*\)) || _drc=\$?#_d=\$(hc_derive_jobs \1); _drc=\$?#"
)
killed=0; survived=0; broken=0
for m in "${muts[@]}"; do
  name="${m%%|*}"; expr="${m#*|}"
  cp "$lib" "$sb/lib.sh"; sed -i "$expr" "$sb/lib.sh"
  if cmp -s "$lib" "$sb/lib.sh"; then echo "BROKEN  $name (sed changed nothing)"; broken=$((broken+1)); continue; fi
  if bash "$test" --lib "$sb/lib.sh" >/dev/null 2>&1; then echo "SURVIVED $name"; survived=$((survived+1))
  else echo "KILLED  $name"; killed=$((killed+1)); fi
done
# control: the unmutated library passes
bash "$test" >/dev/null 2>&1 && echo "CONTROL unmutated library passes" || { echo "CONTROL FAILED"; survived=$((survived+1)); }
echo "mutations: $killed killed, $survived survived, $broken broken"
[ "$survived" -eq 0 ] && [ "$broken" -eq 0 ]
