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
  # review r5 (the reviewer's RV5 mutants, reconstructed from the round-5 finding text): the fixtures only ever had the
  # OUTER level smaller, so a walk keeping the outermost value passed; killed by the oracle property test and the named
  # deepest-smaller / current-above-limit / unreadable-ancestor shapes in test_host_capacity.sh
  "RV5-1 memory limit from the outermost level, not the minimum|s#if \[ \"\$_lim\" = max \]; then _lim=\$_l; else _lim=\$(_hc_min \"\$_lim\" \"\$_l\"); fi#_lim=\$_l#"
  "RV5-2 free memory from the outermost level, not the minimum|s#if \[ \"\$_free\" = max \]; then _free=\$_fr; else _free=\$(_hc_min \"\$_free\" \"\$_fr\"); fi#_free=\$_fr#"
  "RV5-3 cpu from the outermost level, not the minimum|s#if \[ \"\$_cpu\" = max \]; then _cpu=\$_c; else _cpu=\$(_hc_min \"\$_cpu\" \"\$_c\"); fi#_cpu=\$_c#"
  "RV5-5 free memory not floored at 0|s#\[ \"\$_fr\" -ge 0 \] || _fr=0#:#"   # host-limit: test-fixture mutant text
  "RV5-7 unreadable memory limit file skipped|s#\[ -r \"\$_d/\$_f\" \] || return 2#[ -r \"\$_d/\$_f\" ] || continue#"
  "RV5-11 hc_measure_mem_total_kb ignores the cgroup|s#\[ \"\$1\" = max \] || _t=\$(_hc_min \"\$_t\" \"\$1\")#:#"
  # review r6 own mutants (the walk's parsing and the measures' validation; not in the reviewer's set)
  "O-1 memory.current not normalised (octal)|s#_hc_isnum \"\$_cur\" || return 2; _cur=\$(_hc_norm \"\$_cur\")#_hc_isnum \"\$_cur\" || return 2#"
  "O-2 inactive_file not normalised (octal; adapted to the r7 table line)|s#_ina=\$(_hc_norm \"\$_ina\"); else _ina=0; fi#:; else _ina=0; fi#"
  "O-3 cpu quota rounded down, not up|s#_c=\$(( (_q + _p - 1) / _p ))#_c=\$(( _q / _p ))#"
  "O-4 cpu quota not normalised (octal; retargeted r4: the quota and the period are normalised on separate lines now)|s#          _q=\$(_hc_norm \"\$_q\")\$#          :#"
  "O-4p cpu period not normalised (octal; retargeted r4)|s#        _p=\$(_hc_norm \"\$_p\"); \[ \"\$_p\" -gt 0 \] || return 2#        [ \"\$_p\" -gt 0 ] || return 2#"
  "O-5 cpu.max read with read -r (fails without a trailing newline)|s#_cm=\$(cat \"\$_d/cpu.max\" 2>/dev/null) || return 2#read -r _cm < \"\$_d/cpu.max\" || return 2#"
  "O-6 cpu.max with a second line accepted|s#^\"\*) return 2 ;; esac#\"*) ;; esac#"
  "O-7 cpu.max with a third field accepted|s#\[ -z \"\$_x\" \] \&\& _hc_isnum#_hc_isnum#"
  "O-8 inactive_file not added to free|s#_fr=\$(( _l - _cur / 1024 + _ina / 1024 ))#_fr=\$(( _l - _cur / 1024 ))#"
  "O-9 memory.high ignored|s#for _f in memory.max memory.high; do#for _f in memory.max; do#"
  "O-10 free from the running minimum, not the level's own limit|s#_fr=\$(( _l - _cur#_fr=\$(( _lim - _cur#"
  "O-11 hc_measure_mem_avail_kb ignores the cgroup|s#\[ \"\$2\" = max \] || _a=\$(_hc_min \"\$_a\" \"\$2\")#:#"
  "O-12 hc_measure_cores ignores the cgroup|s#\[ \"\$3\" = max \] || _n=\$(_hc_min \"\$_n\" \"\$3\")#:#"
  "O-13 cores forwards a non-numeric field|s#\[ \"\${3-}\" = max \] || _hc_isnum \"\${3-}\" || return 2#:#"
  "O-14 total forwards a non-numeric field|s#\[ \"\${1-}\" = max \] || _hc_isnum \"\${1-}\" || return 2#:#"
  "O-15 avail forwards a non-numeric field|s#\[ \"\${2-}\" = max \] || _hc_isnum \"\${2-}\" || return 2#:#"
  "O-16 pids measure forwards a non-numeric field|s#case \${4-} in max) ;; ''|\*\[!0-9:,\]\*) return 2 ;; esac#:#"
  "O-17 timeout-scale saturation removed (int64 wrap)|s#\[ \"\$_f2\" -le 1000 \] || _f2=1000#:#"
  "O-18 thread-reserve saturation removed (int64 wrap)|s#\[ \"\$_c\" -le 1000000000000000 \] || _c=1000000000000000#:#"
  "O-19 missing memory.current skips the level|s#\[ -r \"\$_d/memory.current\" \] || return 2#[ -r \"\$_d/memory.current\" ] || continue#"
  "O-20 unreadable cpu.max skipped|s#\[ -r \"\$_d/cpu.max\" \] || return 2#[ -r \"\$_d/cpu.max\" ] || continue#"
  "O-21 malformed memory limit skipped|s#\*) _hc_isnum \"\$_v\" || return 2; _v=#*) _hc_isnum \"\$_v\" || continue; _v=#"
  # review r2 F-E: the plain assignment form lets a caller's set -e eat the documented 1
  "F-E set -e eats the over-commit 1|s#_drc=0; _d=\$(hc_derive_jobs \(.*\)) || _drc=\$?#_d=\$(hc_derive_jobs \1); _drc=\$?#"
)
killed=0; survived=0; broken=0
# Each mutant run is bounded (review r6): a mutant that turns `return 2` into `continue` inside the `while :` chain walk of
# hc_cg_walk (O-19, O-20) skips the step-up at the loop bottom and loops forever; unbounded, it hung the harness for 20+
# minutes. The bound is measured, not guessed: five times the runtime of the unmutated suite under the same shell set.
# review r7 N10: the unmutated suite is timed TWICE and the slower run sets the bound (one sample on a busy host can be
# short); only O-19 and O-20 may hang (they loop forever by construction), a hang of any other mutant is HUNG and fails
dur=0
for _i in 1 2; do
  t0=$(date +%s)
  HC_PROPERTY_SHELLS=bash bash "$test" >/dev/null 2>&1; rc0=$?
  d=$(( $(date +%s) - t0 )); [ "$d" -gt "$dur" ] && dur=$d
  [ "$rc0" -eq 0 ] || { echo "CONTROL FAILED (unmutated library, bash only, rc=$rc0): no mutant result can be believed"; exit 1; }
done
bound=$(( dur * 5 )); [ "$bound" -ge 60 ] || bound=60   # host-limit: test-fixture floor of the measured per-mutant bound
echo "BOUND   ${bound}s per mutant (slower of two unmutated runs took ${dur}s)"
hung=0
judge() { # judge <name> <rc>
  case $2 in
    0) echo "SURVIVED $1"; survived=$((survived+1)) ;;
    124|137) case $1 in
               "O-19 "*|"O-20 "*) echo "KILLED  $1 (hung as expected: ended by the ${bound}s bound)"; killed=$((killed+1)) ;;
               *) echo "HUNG    $1 (ended by the ${bound}s bound; only O-19 and O-20 may hang)"; hung=$((hung+1)) ;;
             esac ;;
    *) echo "KILLED  $1"; killed=$((killed+1)) ;;
  esac
}
for m in "${muts[@]}"; do
  name="${m%%|*}"; expr="${m#*|}"
  cp "$lib" "$sb/lib.sh"; sed -i "$expr" "$sb/lib.sh"
  if cmp -s "$lib" "$sb/lib.sh"; then echo "BROKEN  $name (sed changed nothing)"; broken=$((broken+1)); continue; fi
  HC_PROPERTY_SHELLS=bash timeout -k 5 "$bound" bash "$test" --lib "$sb/lib.sh" >/dev/null 2>&1; rc=$?   # host-limit: test-fixture grace before the kill signal
  judge "$name" "$rc"
done
# review r7: exact-text mutants (test_host_capacity_xmuts.py): the reviewer's RH mutants adopted verbatim (RH-5, RH-6 and
# RH-18 adapted to the r7 lines, which announce the fallback first; the replaced value and the dropped measurement are the
# reviewer's own) and the round-7 mutants R7-H* of the changed code (caller IFS, notices). An old text that does not occur
# exactly once makes the mutant BROKEN.
xm="$here/test_host_capacity_xmuts.py"
nx="$(python3 "$xm" count)" || { echo "BROKEN  exact-text mutant table unreadable"; broken=$((broken+1)); nx=0; }
for ((xi = 0; xi < nx; xi++)); do
  name="$(python3 "$xm" name "$xi")" || { echo "BROKEN  exact-text mutant $xi has no readable name"; broken=$((broken+1)); continue; }   # the status of the name lookup is consumed (a failed lookup is BROKEN, not a blank name)
  cp "$lib" "$sb/lib.sh"
  python3 "$xm" apply "$xi" "$sb/lib.sh" || { echo "BROKEN  $name"; broken=$((broken+1)); continue; }   # the apply status is consumed by this ||
  if cmp -s "$lib" "$sb/lib.sh"; then echo "BROKEN  $name"; broken=$((broken+1)); continue; fi
  HC_PROPERTY_SHELLS=bash timeout -k 5 "$bound" bash "$test" --lib "$sb/lib.sh" >/dev/null 2>&1; rc=$?   # host-limit: test-fixture grace before the kill signal
  judge "$name" "$rc"
done
# control: the unmutated library passes
bash "$test" >/dev/null 2>&1 && echo "CONTROL unmutated library passes" || { echo "CONTROL FAILED"; survived=$((survived+1)); }
echo "mutations: $killed killed, $survived survived, $broken broken, $hung hung"
[ "$survived" -eq 0 ] && [ "$broken" -eq 0 ] && [ "$hung" -eq 0 ]
