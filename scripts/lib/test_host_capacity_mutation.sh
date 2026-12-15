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
  "cgroup walk reads the root only|s#_d=\"\$_root\${_rel%/}\"; _lim=max#_d=\"\$_root\"; _lim=max#"
  "review r4 nit root read twice for path /|s#_d=\"\$_root\${_rel%/}\"; _lim=max#_d=\"\$_root\$_rel\"; _lim=max#"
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
  "F-A pids walk keeps the deepest level only|s#else _pids=\"\$_pids,\$_ph:\$_pm\"; fi#else :; fi#"
  "F-A pids over-limit not floored|s#\[ \"\$_ph\" -ge 0 \] || _ph=0#:#"
  "F-A pids.current missing guessed|s#_hc_isnum \"\$_pc\" || return 2#_hc_isnum \"\$_pc\" || _pc=0#"
  "F-A override cap drops the measured pids|s#\"\$_tp\" \"\$_p\" nocpu)#\"\$_tp\" max nocpu)#"
  "override cap keeps the CPU bound|s#\"\$_p\" nocpu) || _mem_cap=1#\"\$_p\") || _mem_cap=1#"
  "F-A hc_jobs drops the measured pids|s#\"\$_tp\" \"\$_p\") || _drc=\$?#\"\$_tp\") || _drc=\$?#"
  # review r3 R3-A: the binding pids level is the one with the least SLACK (free - its own reserve), over every level
  "R3-A binding by raw headroom (the r3 defect)|s#_s=\$(( _f - _r ))#_s=\$_f#"
  "R3-A binding ignores ancestors (first level only)|s#if \[ -z \"\$_bs\" \] || \[ \"\$_s\" -lt \"\$_bs\" \]; then#if [ -z \"\$_bs\" ]; then#"
  "R3-A jobs ignore the pids binding|s#_bind=\$(hc_derive_pids_binding \"\$_c\" \"\${8:-max}\") || return 2#_bind=max#"
  "R3-A binding malformed list guessed|s#''|,\*|\*,|\*,,\*) return 2 ;; esac#''|,*|*,|*,,*) printf 'max\\n'; return 0 ;; esac#"
  "R3-A binding zero limit accepted|s#_l=\$(_hc_norm \"\$_l\"); \[ \"\$_l\" -ge 1 \] || return 2#_l=\$(_hc_norm \"\$_l\")#"
  "R3-A raise ignored by the binding|s#_r=\$(_hc_max \"\$_r\" \"\$_rs\")#:#"
  "R3-A 9th argument not checked|s#case \${9-} in ''|nocpu) ;; \*) return 2 ;; esac#:#"
  # review r3 R3-B: the reviewer's mutants RV1 / RV3 / RV4 / RV7 re-expressed against the binding function
  "RV1 binding tie -lt -> -le|s#|| \[ \"\$_s\" -lt \"\$_bs\" \]; then#|| [ \"\$_s\" -le \"\$_bs\" ]; then#"
  "RV3 pids bound eats reserve by 1|s#_pb=\$(( (_pf - _pr) / _tpj ))#_pb=\$(( (_pf - _pr + 1) / _tpj ))#"
  "RV4 pids reserve from free not limit|s#_r=\$(hc_derive_thread_reserve \"\$_l\" \"\$_c\") || return 2#_r=\$(hc_derive_thread_reserve \"\$_f\" \"\$_c\") || return 2#"
  "RV7 pids reserve uses 1 core|s#_r=\$(hc_derive_thread_reserve \"\$_l\" \"\$_c\") || return 2#_r=\$(hc_derive_thread_reserve \"\$_l\" 1) || return 2#"
  "RV8 nocpu keeps the cpu reserve|s#_j=\$_mb   \# override cap#_j=\$(_hc_min \$_mb 1)   \# override cap#"
  # review r3 (CM4 reachability): every measurement walks ONLY its own controller
  "walk selector ignored|s#case \$_sel in memory) _cpu=-; _pids=- ;; cpu) _lim=-; _free=-; _pids=- ;; pids) _lim=-; _free=-; _cpu=- ;; esac#:#"
  "walk reads every controller under a selector|s#case \$_sel in all|pids)#case all in all|pids)#"
  "memory measurements read every controller|s#_w=\$(_hc_cg_live memory)#_w=\$(_hc_cg_live)#"
  "core count reads every controller|s#_w=\$(_hc_cg_live cpu)#_w=\$(_hc_cg_live)#"
  "pids measurement reads every controller|s#_w=\$(_hc_cg_live pids)#_w=\$(_hc_cg_live)#"
  "unknown selector accepted|s#case \$_sel in all|memory|cpu|pids) ;; \*) return 2 ;; esac#:#"
  # review r4 F-A (the reviewer's RV-L1 / RV-L2 / RV-L5, and the same class for the other two controllers): the walk must
  # pass THROUGH an unlimited level (live chain: scope 6000 -> app.slice 16384 -> user@1000.service max -> user-1000.slice
  # 40000 -> user.slice max), and the binding must read every level, not the first two
  "RV-L1 walk stops at the first unlimited pids level|s#        if \[ \"\$_pm\" != max \]; then#        [ \"\$_pm\" = max ] \\&\\& break; if [ \"\$_pm\" != max ]; then#"
  "RV-L1m walk stops at the first unlimited memory level|s#      if \[ \"\$_l\" != max \]; then#      [ \"\$_l\" = max ] \\&\\& break; if [ \"\$_l\" != max ]; then#"
  "RV-L1c walk stops at the first unlimited cpu level|s#        if \[ \"\$_q\" != max \]; then#        [ \"\$_q\" = max ] \\&\\& break; if [ \"\$_q\" != max ]; then#"
  "RV-L1x walk stops at an unlimited level once a pids limit was seen|s#        if \[ \"\$_pm\" != max \]; then#        [ \"\$_pm\" = max ] \\&\\& [ \"\$_pids\" != max ] \\&\\& break; if [ \"\$_pm\" != max ]; then#"
  "RV-L2 binding sees only the first two levels|s#  for _e in \"\$@\"; do#  for _e in \"\$1\" \${2+\"\$2\"}; do#"
  "RV-L5 pids.current with leading zeros read as octal|s#_ph=\$(( _pm - \$(_hc_norm \"\$_pc\") ))#_ph=\$(( _pm - _pc ))#"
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
