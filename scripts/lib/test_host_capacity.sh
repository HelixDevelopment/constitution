#!/usr/bin/env bash
# test_host_capacity.sh - simulation test for scripts/lib/host_capacity.sh over synthetic
# weak / medium / strong host profiles (operator mandate 2026-12-09, §12.6, §12.11, §12.12).
#
# Usage   : bash scripts/lib/test_host_capacity.sh [--lib <path>]
# Proves  : every derived value is sane on a 2-core/4 GiB host, a 16-core/30 GiB host under load,
#           and a 128-core/1 TiB host; nothing exceeds the §12.6 60% ceiling or eats the §12.12
#           thread reserve; bad input is refused (exit 2), never guessed; a live measurement
#           returns plausible numbers (control needle: the live host is NOT synthetic).
# Exit    : 0 all pass, 1 any failure, 2 library missing.
# Paired mutations: scripts/lib/test_host_capacity_mutation.sh
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
lib="$here/host_capacity.sh"
[ "${1-}" = --lib ] && lib="$2"
[ -r "$lib" ] || { echo "FAIL: library not readable: $lib"; exit 2; }
# shellcheck source=/dev/null
. "$lib"
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $*"; }
eq()  { if [ "$2" = "$3" ]; then ok; else bad "$1: got '$2' want '$3'"; fi; }
le()  { if [ "$2" -le "$3" ]; then ok; else bad "$1: $2 > $3"; fi; }
ge()  { if [ "$2" -ge "$3" ]; then ok; else bad "$1: $2 < $3"; fi; }

GIB_KB=1048576
# profile: name cores total_kb avail_kb nproc_limit threads_used load_x100
profiles=(
  "weak 2 $((4*GIB_KB)) $((3*GIB_KB)) 15000 400 50"
  "medium 16 $((30*GIB_KB)) $((22*GIB_KB)) 120000 9000 4000"
  "strong 128 $((1024*GIB_KB)) $((900*GIB_KB)) unlimited 30000 2000"
  "tiny-ulimit 4 $((8*GIB_KB)) $((6*GIB_KB)) 1000 900 0"
)
for p in "${profiles[@]}"; do
  set -- $p; n=$1; c=$2; t=$3; a=$4; l=$5; u=$6; ld=$7
  ce=$(hc_derive_ceiling_kb "$t"); le "$n ceiling<=60%" $((ce*100)) $((t*60))
  for pj in $((512*1024)) $((2*GIB_KB)) $((8*GIB_KB)); do
    j=$(hc_derive_jobs "$c" "$a" "$t" "$pj" "$l" "$u" 4); rc=$?
    eq "$n jobs rc pj=$pj" "$rc" 0
    ge "$n jobs>=1 pj=$pj" "$j" 1
    le "$n jobs<=cores pj=$pj" "$j" "$c"
    [ "$j" -gt 1 ] && le "$n jobs*mem<=ceiling pj=$pj" $((j*pj)) "$ce"
    if [ "$l" != unlimited ] && [ "$j" -gt 1 ]; then
      tr=$(hc_derive_thread_reserve "$l")
      le "$n jobs threads within limit-reserve pj=$pj" $((u + j*4)) $((l - tr))
    fi
  done
  s=$(hc_derive_timeout_scale_pct "$c" "$ld"); ge "$n scale>=100" "$s" 100; le "$n scale<=1000" "$s" 1000
  f=$(hc_derive_mem_floor_kb $((32*GIB_KB)) "$t"); le "$n memfloor<=ceiling" "$f" "$ce"
  df=$(hc_derive_disk_floor_bytes $((500*1073741824)) $((10*1073741824))); ge "$n diskfloor>=2x write" "$df" $((20*1073741824))
done

# exact formula pins (one per branch)
eq "weak timeout scale (2 cores, unloaded)" "$(hc_derive_timeout_scale_pct 2 50)" 200
eq "reference timeout scale (4 cores, unloaded)" "$(hc_derive_timeout_scale_pct 4 0)" 100
eq "strong timeout scale" "$(hc_derive_timeout_scale_pct 128 2000)" 100
eq "loaded medium (16 cores, load 40)" "$(hc_derive_timeout_scale_pct 16 4000)" 250
eq "scale clamp at 10x" "$(hc_derive_timeout_scale_pct 1 100000)" 1000
eq "scaled timeout rounds up" "$(hc_derive_scaled_timeout 30 250)" 75
eq "scaled timeout ceil" "$(hc_derive_scaled_timeout 7 150)" 11
eq "reserve cores weak" "$(hc_derive_reserve_cores 2)" 1
eq "reserve cores strong" "$(hc_derive_reserve_cores 128)" 16
eq "thread reserve small limit" "$(hc_derive_thread_reserve 1000)" 64
eq "thread reserve large limit" "$(hc_derive_thread_reserve 120000)" 1024
eq "thread reserve unlimited" "$(hc_derive_thread_reserve unlimited)" 1024
eq "strong jobs cpu-bound" "$(hc_derive_jobs 128 $((900*GIB_KB)) $((1024*GIB_KB)) $GIB_KB unlimited 0 1)" 112
eq "weak jobs memory-bound" "$(hc_derive_jobs 2 $((3*GIB_KB)) $((4*GIB_KB)) $((2*GIB_KB)) 15000 400 1)" 1
eq "tiny-ulimit jobs thread-bound" "$(hc_derive_jobs 4 $((6*GIB_KB)) $((8*GIB_KB)) 1024 1000 800 50)" 2
f=$(hc_derive_mem_floor_kb $((32*GIB_KB)) $((4*GIB_KB))); rc=$?
eq "memfloor capped on 4 GiB host (exit 3)" "$rc" 3  # host-limit: test-fixture simulated weak host
eq "memfloor cap value = 60% of 4 GiB" "$f" $((4*GIB_KB*60/100))  # host-limit: test-fixture expected §12.6 ceiling
f=$(hc_derive_mem_floor_kb $((32*GIB_KB)) $((1024*GIB_KB))); rc=$?
eq "memfloor uncapped on 1 TiB (exit 0)" "$rc" 0; eq "memfloor value 1 TiB" "$f" $((32*GIB_KB))
eq "disk floor small volume" "$(hc_derive_disk_floor_bytes $((20*1073741824)) 0)" 1073741824
eq "disk floor huge volume capped at 60 GiB" "$(hc_derive_disk_floor_bytes $((7000*1073741824)) 0)" $((60*1073741824))

# bad input is refused, never guessed
for args in "x 1" "0 0" ""; do
  hc_derive_timeout_scale_pct $args >/dev/null 2>&1; eq "bad timeout input '$args' exit 2" "$?" 2
done
hc_derive_jobs 0 1 1 1 unlimited 0 >/dev/null 2>&1; eq "jobs zero cores exit 2" "$?" 2
hc_derive_jobs 2 1 1 1 bogus 0 >/dev/null 2>&1; eq "jobs bad nproc limit exit 2" "$?" 2
hc_derive_ceiling_kb "" >/dev/null 2>&1; eq "ceiling empty exit 2" "$?" 2
hc_derive_scaled_timeout x 100 >/dev/null 2>&1; eq "scaled timeout bad base exit 2" "$?" 2
hc_derive_disk_floor_bytes 10 -5 >/dev/null 2>&1; eq "disk floor bad write exit 2" "$?" 2

# override DATA: HELIX_TIMEOUT_SCALE wins only when >= 100 (a scale can never SHORTEN a budget)
eq "scale override 300" "$(HELIX_TIMEOUT_SCALE=300 hc_timeout_scale_pct)" 300  # host-limit: test-fixture override value
s50=$(HELIX_TIMEOUT_SCALE=50 hc_timeout_scale_pct); ge "scale override below 100 ignored" "$s50" 100  # host-limit: test-fixture override value

# control needle: the live measurements see a real host (positive) and are plausible
lc=$(hc_measure_cores); ge "live cores" "${lc:-0}" 1
lt=$(hc_measure_mem_total_kb); ge "live MemTotal >= 256 MiB" "${lt:-0}" 262144
la=$(hc_measure_mem_avail_kb); le "live avail <= total" "${la:-999999999999}" "${lt:-0}"
ll=$(hc_measure_nproc_limit); [ -n "$ll" ] && ok || bad "live nproc limit unreadable"
lu=$(hc_measure_threads_used); ge "live threads >= 1" "${lu:-0}" 1
lj=$(hc_jobs $GIB_KB); ge "live jobs >= 1" "$lj" 1; le "live jobs <= cores" "$lj" "${lc:-0}"
lto=$(hc_timeout 10); ge "live scaled timeout >= base" "$lto" 10

echo "host_capacity: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
