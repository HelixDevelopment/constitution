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
    # rc 3 = even one job breaks a bound: then 1 is printed and the caller must report the over-commit
    if [ "$rc" -eq 3 ]; then eq "$n over-commit prints 1 pj=$pj" "$j" 1; else eq "$n jobs rc pj=$pj" "$rc" 0; fi
    ge "$n jobs>=1 pj=$pj" "$j" 1
    le "$n jobs<=cores pj=$pj" "$j" "$c"
    [ "$j" -gt 1 ] && le "$n jobs*mem<=ceiling pj=$pj" $((j*pj)) "$ce"
    if [ "$l" != unlimited ] && [ "$j" -gt 1 ]; then
      tr=$(hc_derive_thread_reserve "$l" "$c")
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
# thread reserve (§12.12): never below 1024 where the limit allows, raised by cores and large limits, <= half the limit
eq "thread reserve tiny limit is half the limit" "$(hc_derive_thread_reserve 1000)" 500
eq "thread reserve 4096 limit keeps 1024 (§12.12 forensic shape)" "$(hc_derive_thread_reserve 4096 16)" 1024
eq "thread reserve 4096 limit, 128 cores -> half the limit" "$(hc_derive_thread_reserve 4096 128)" 2048
eq "thread reserve large limit scales (5%)" "$(hc_derive_thread_reserve 123692 16)" 6184
eq "thread reserve unlimited 128 cores" "$(hc_derive_thread_reserve unlimited 128)" 8192
eq "thread reserve unlimited 1 core" "$(hc_derive_thread_reserve unlimited)" 1024
eq "strong jobs cpu-bound" "$(hc_derive_jobs 128 $((900*GIB_KB)) $((1024*GIB_KB)) $GIB_KB unlimited 0 1)" 112
eq "weak jobs memory-bound" "$(hc_derive_jobs 2 $((3*GIB_KB)) $((4*GIB_KB)) $((2*GIB_KB)) 15000 400 1)" 1
eq "medium jobs thread-bound" "$(hc_derive_jobs 16 $((22*GIB_KB)) $((30*GIB_KB)) 1024 8192 6000 100)" 11
j=$(hc_derive_jobs 4 $((6*GIB_KB)) $((8*GIB_KB)) 1024 1000 800 50); rc=$?
eq "tiny-ulimit: no thread headroom -> exit 3" "$rc" 3; eq "tiny-ulimit prints 1" "$j" 1
j=$(hc_derive_jobs 2 $((3*GIB_KB)) $((4*GIB_KB)) $((8*GIB_KB)) 15000 400 1); rc=$?
eq "weak host, 8 GiB job does not fit -> exit 3" "$rc" 3
f=$(hc_derive_mem_floor_kb $((32*GIB_KB)) $((4*GIB_KB))); rc=$?
eq "memfloor capped on 4 GiB host (exit 3)" "$rc" 3  # host-limit: test-fixture simulated weak host
eq "memfloor cap value = 60% of 4 GiB" "$f" $((4*GIB_KB*60/100))  # host-limit: test-fixture expected §12.6 ceiling
f=$(hc_derive_mem_floor_kb $((32*GIB_KB)) $((1024*GIB_KB))); rc=$?
eq "memfloor uncapped on 1 TiB (exit 0)" "$rc" 0; eq "memfloor value 1 TiB" "$f" $((32*GIB_KB))
eq "disk floor small volume" "$(hc_derive_disk_floor_bytes $((20*1073741824)) 0)" 1073741824
eq "disk floor 10 GiB volume keeps the 1 GiB minimum" "$(hc_derive_disk_floor_bytes $((10*1073741824)) 0)" 1073741824
eq "disk floor follows 2 x the expected write" "$(hc_derive_disk_floor_bytes $((20*1073741824)) $((5*1073741824)))" $((10*1073741824))
eq "disk floor 1 EB-class volume (19 digits not needed, 18 ok)" "$(hc_derive_disk_floor_bytes 999999999999999999 0)" $((60*1073741824))
eq "timeout scale is a PRODUCT of the two factors" "$(hc_derive_timeout_scale_pct 2 400)" 400
eq "scaled timeout scale capped at x10" "$(hc_derive_scaled_timeout 10000 999999999999999)" 100000
eq "scaled timeout base saturates at 1e15 (no int64 wrap)" "$(hc_derive_scaled_timeout 999999999999999999 1000)" 10000000000000000
eq "scaled timeout scale below 100 is raised to 100" "$(hc_derive_scaled_timeout 30 50)" 30
eq "disk floor huge volume capped at 60 GiB" "$(hc_derive_disk_floor_bytes $((7000*1073741824)) 0)" $((60*1073741824))

# review r2 F-A: the cgroup pids budget bounds jobs like RLIMIT_NPROC does (live shape: scope pids.max 6000, 208 charged,
# ulimit -u 123701, 1154 threads, 1000 threads per job: RLIMIT allows 116 jobs, the scope only (5792 - 1024) / 1000 = 4).
# review r3 R3-A: the pids argument is the LIST of every limited level of the chain, `free:limit`, deepest first.
eq "jobs bounded by cgroup pids headroom" "$(hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 123701 1154 1000 5792:6000)" 4
eq "jobs: pids max = no cgroup bound" "$(hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 123701 1154 1000 max)" 14
eq "jobs: pids bound applies with an unlimited RLIMIT" "$(hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 unlimited 0 1000 5792:6000)" 4
j=$(hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 123701 1154 1000 500:6000); rc=$?
eq "jobs: pids headroom below the reserve -> exit 3" "$rc" 3; eq "jobs: pids over-commit prints 1" "$j" 1  # host-limit: test-fixture expected exit code and printed value
for bad_pids in bogus 100 100: :6000 100:0 5792:6000, ,5792:6000 5792:6000,,7384:16384 1:2:3 -5:6000; do
  hc_derive_jobs 16 1 1 1 unlimited 0 1 "$bad_pids" >/dev/null 2>&1; eq "jobs bad pids level list '$bad_pids' exit 2" "$?" 2
done
hc_derive_jobs 16 1 1 1 unlimited 0 1 5792:6000 bogus >/dev/null 2>&1; eq "jobs: a 9th argument other than nocpu exit 2" "$?" 2  # host-limit: test-fixture fixture value of the library unit test, not a host limit
# R3-A (review r3, the reviewer's fixture 1): the reserve grows with the limit (5% of pids.max), so the level with the
# smallest RAW headroom is not the binding one. Scope 1500 free of 6000 (reserve 1024, slack 476); the user slice 2000 free
# of 40000 (reserve 2000, slack 0): the slice binds, not even one job fits (exit 3), never the 14 the scope alone allows.
j=$(hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 unlimited 0 1 1500:6000,2000:40000); rc=$?
eq "R3-A jobs: an ancestor whose own reserve is unmet binds (prints 1)" "$j" 1; eq "R3-A jobs: ... and exits 3" "$rc" 3  # host-limit: test-fixture fixture value of the library unit test, not a host limit
eq "R3-A jobs: the order of the levels does not matter" "$(hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 unlimited 0 1 2000:40000,1500:6000; echo "rc=$?")" "1
rc=3"
eq "R3-A jobs: scope binds when the ancestor has slack (476 / 100 per job)" "$(hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 unlimited 0 100 1500:6000,9000:40000)" 4
# R3-B / RV3: the pids bound at its division boundary: (1423 - 1024) / 100 = 3 (an off-by-one gives 400 / 100 = 4)
eq "R3-B pids bound at the division boundary" "$(hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 unlimited 0 100 1423:6000)" 3
# R3-B / RV7: the pids reserve uses the REAL core count: 64 cores -> reserve(6000, 64) = min(4096, 3000) = 3000, so
# (5000 - 3000) / 100 = 20 (a reserve computed for 1 core would be 1024 and allow 39)
eq "R3-B pids reserve follows the core count (64 cores)" "$(hc_derive_jobs 64 $((200*GIB_KB)) $((251*GIB_KB)) 1 unlimited 0 100 5000:6000)" 20
# the shared binding function (one implementation for hc_derive_jobs and the codegraph preflight):
# hc_derive_pids_binding <cores> <levels|max> [raise] -> "<free> <limit> <reserve>" of the level with the least slack
eq "binding: R3-A fixture 1, the slice binds" "$(hc_derive_pids_binding 16 1500:6000,2000:40000)" "2000 40000 2000"
eq "binding: single level, 1 core" "$(hc_derive_pids_binding 1 5792:6000)" "5792 6000 1024"
eq "binding: no pids limit anywhere" "$(hc_derive_pids_binding 16 max)" max
# RV1: equal slack (1000 each): the DEEPEST level (listed first) wins, deterministically
eq "binding: tie keeps the deepest level" "$(hc_derive_pids_binding 16 2024:6000,3000:40000)" "2024 6000 1024"
eq "binding: 64 cores raise the reserve of a small limit to half the limit" "$(hc_derive_pids_binding 64 5000:6000)" "5000 6000 3000"
# the raise (CG_SAFE_MIN_THREAD_HEADROOM in the preflight) takes part in choosing the binding level:
eq "binding: no raise, the slice binds (slack 2100 < 2476)" "$(hc_derive_pids_binding 1 3500:6000,4100:40000)" "4100 40000 2000"
eq "binding: raise 3000, the scope binds (slack 500 < 1100)" "$(hc_derive_pids_binding 1 3500:6000,4100:40000 3000)" "3500 6000 3000"
eq "binding: a raise below every reserve changes nothing" "$(hc_derive_pids_binding 1 3500:6000,4100:40000 7)" "4100 40000 2000"
for bad_b in "0 5792:6000" "x 5792:6000" "1" "1 ''" "1 5792" "1 5792:6000 x" "1 5792:6000 1234567890123456789"; do
  eval "hc_derive_pids_binding $bad_b" >/dev/null 2>&1; eq "binding: bad input '$bad_b' exit 2" "$?" 2
done
# review r2 F-E: under a caller's `set -e` the over-commit still prints the documented 1 (exit 3), never nothing
fe=$(bash -c 'set -e; . "$1"; hc_measure_cores() { echo 2; }; hc_measure_mem_avail_kb() { echo 1024; }; hc_measure_mem_total_kb() { echo 2048; }
  hc_measure_nproc_limit() { echo unlimited; }; hc_measure_threads_used() { echo 1; }; hc_measure_pids_headroom() { echo max; }
  hc_jobs 999999999' _ "$lib" 2>&1); rc=$?   # NOT in an ||/&& context: errexit is live inside hc_jobs
eq "hc_jobs under set -e prints 1" "$fe" 1; eq "hc_jobs under set -e returns 3" "$rc" 3
# the live wrapper feeds the MEASURED cgroup pids pair into the derivation (stubbed measurements: 16 cores, plenty of
# memory and RLIMIT headroom; the scope has 1500 free of 6000 pids: (1500 - 1024) / 100 threads per job = 4, not 14)
fp=$(bash -c '. "$1"; hc_measure_cores() { echo 16; }; hc_measure_mem_avail_kb() { echo 209715200; }; hc_measure_mem_total_kb() { echo 263192576; }
  hc_measure_nproc_limit() { echo 123701; }; hc_measure_threads_used() { echo 1154; }; hc_measure_pids_headroom() { echo 1500:6000; }
  # host-limit: test-fixture simulated job size and override value
  hc_jobs 1 100; HELIX_JOBS=50 hc_jobs 1 100' _ "$lib" 2>&1 | tr '\n' ' ')  # host-limit: test-fixture simulated job size and override value
eq "hc_jobs derived and HELIX_JOBS override are both capped by the measured pids budget" "$fp" "4 4 "
fo=$(bash -c '. "$1"; hc_measure_cores() { echo 16; }; hc_measure_mem_avail_kb() { echo 209715200; }; hc_measure_mem_total_kb() { echo 263192576; }
  hc_measure_nproc_limit() { echo 123701; }; hc_measure_threads_used() { echo 1154; }; hc_measure_pids_headroom() { echo max; }
  # host-limit: test-fixture simulated job size and override value
  hc_jobs 1 100; HELIX_JOBS=40 hc_jobs 1 100' _ "$lib" 2>&1 | tr '\n' ' ')  # host-limit: test-fixture simulated job size and override value
eq "HELIX_JOBS may exceed the CPU-reserve bound (documented DATA) when memory/threads/pids allow it" "$fo" "14 40 "  # host-limit: test-fixture override value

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

eq "scale override capped at x10" "$(HELIX_TIMEOUT_SCALE=999999999999999 hc_timeout_scale_pct)" 1000  # host-limit: test-fixture override value
eq "HELIX_JOBS override is capped by the memory bound" "$(HELIX_JOBS=500 hc_jobs $((1024*1024*GIB_KB)))" 1  # host-limit: test-fixture override value
# RM1: a job size of half the LIVE available memory leaves a memory bound of about 2; the override must not exceed it
_av=$(hc_measure_mem_avail_kb) && _pj=$(( _av / 2 + 1 )) && _hj=$(HELIX_JOBS=500 hc_jobs "$_pj") && [ "$_hj" -le 10 ]; eq "HELIX_JOBS=500 capped by the live memory bound (got ${_hj:-?})" "$?" 0  # host-limit: test-fixture override value

# cgroup v2 walk over a fixture tree: the limit sits on an ANCESTOR, the root has no limit files (like real v2)
cg="$(mktemp -d)"; [ -n "$cg" ] && [ -d "$cg" ] || { echo "FAIL: no sandbox"; exit 1; }
trap 'rm -rf "${cg:?}"' EXIT
mkdir -p "$cg/app.slice/s.scope"
printf '%s\n' $((2*GIB_KB*1024)) > "$cg/app.slice/memory.max"; printf 'max\n' > "$cg/app.slice/memory.high"
# host-limit: test-fixture simulated host or tool input for a derivation test
printf '%s\n' $((GIB_KB*1024)) > "$cg/app.slice/memory.current"; printf 'inactive_file %s\n' $((256*1024*1024)) > "$cg/app.slice/memory.stat"
printf '150000 100000\n' > "$cg/app.slice/cpu.max"
printf 'max\n' > "$cg/app.slice/s.scope/memory.max"; printf '%s\n' $((3*GIB_KB*1024)) > "$cg/app.slice/s.scope/memory.high"
printf '%s\n' $((GIB_KB*1024)) > "$cg/app.slice/s.scope/memory.current"; printf 'max 100000\n' > "$cg/app.slice/s.scope/cpu.max"
# pids controller (review r2 F-A): the scope caps forks at 6000 with 208 charged; the ancestor allows 16384 with 9000 charged
printf '6000\n' > "$cg/app.slice/s.scope/pids.max"; printf '208\n' > "$cg/app.slice/s.scope/pids.current"
printf '16384\n' > "$cg/app.slice/pids.max"; printf '9000\n' > "$cg/app.slice/pids.current"
# review r3 R3-A: the walk reports EVERY limited pids level as `free:limit`, deepest first (the binding level is chosen by
# hc_derive_pids_binding, whose reserve depends on each level's own limit; the raw-minimum level is not always the binding one)
eq "cgroup walk: ancestor limit, headroom, cpu quota, every pids level" "$(hc_cg_walk "$cg" /app.slice/s.scope)" "$((2*GIB_KB)) $((GIB_KB + 256*1024)) 2 5792:6000,7384:16384"
printf '7000\n' > "$cg/app.slice/pids.current"   # R3-E: the ancestor at 7000 charged (headroom 9384) is reported too
eq "cgroup walk: an ancestor with more pids headroom is still listed (R3-E)" "$(hc_cg_walk "$cg" /app.slice/s.scope | cut -d' ' -f4)" "5792:6000,9384:16384"
printf '15000\n' > "$cg/app.slice/pids.current"  # ancestor headroom 1384 < 5792
eq "cgroup walk: an ancestor with less pids headroom is listed with its own limit" "$(hc_cg_walk "$cg" /app.slice/s.scope | cut -d' ' -f4)" "5792:6000,1384:16384"
eq "binding over that walk: the ancestor (1384 - 1024 = 360 < 5792 - 1024)" "$(hc_derive_pids_binding 1 "$(hc_cg_walk "$cg" /app.slice/s.scope | cut -d' ' -f4)")" "1384 16384 1024"
printf '20000\n' > "$cg/app.slice/pids.current"  # charged above the limit (possible after a limit is lowered): floor 0
eq "cgroup walk: pids over the limit floors at 0" "$(hc_cg_walk "$cg" /app.slice/s.scope | cut -d' ' -f4)" "5792:6000,0:16384"
printf '9000\n' > "$cg/app.slice/pids.current"
eq "cgroup walk: no limit anywhere -> max" "$(hc_cg_walk "$cg" /)" "max max max max"
# R3-B / CM4: each controller is walked on its own (selector), so a broken file of one controller never hides another's
# measurement; fields of controllers not selected print `-`
eq "cgroup walk: memory selector" "$(hc_cg_walk "$cg" /app.slice/s.scope memory)" "$((2*GIB_KB)) $((GIB_KB + 256*1024)) - -"
eq "cgroup walk: cpu selector" "$(hc_cg_walk "$cg" /app.slice/s.scope cpu)" "- - 2 -"
eq "cgroup walk: pids selector" "$(hc_cg_walk "$cg" /app.slice/s.scope pids)" "- - - 5792:6000,7384:16384"
hc_cg_walk "$cg" /app.slice/s.scope bogus >/dev/null 2>&1; eq "cgroup walk: unknown selector -> exit 2" "$?" 2
cp "$cg/app.slice/s.scope/pids.current" "$cg/pc.bak"; rm -f "$cg/app.slice/s.scope/pids.current"
hc_cg_walk "$cg" /app.slice/s.scope >/dev/null 2>&1; eq "cgroup walk: pids.max without pids.current -> exit 2" "$?" 2
mv "$cg/pc.bak" "$cg/app.slice/s.scope/pids.current"
printf 'n/a\n' > "$cg/app.slice/s.scope/pids.current"; hc_cg_walk "$cg" /app.slice/s.scope >/dev/null 2>&1
eq "cgroup walk: malformed pids.current -> exit 2 (never read as 0)" "$?" 2
printf '208\n' > "$cg/app.slice/s.scope/pids.current"
printf 'lots\n' > "$cg/app.slice/s.scope/pids.max"; hc_cg_walk "$cg" /app.slice/s.scope >/dev/null 2>&1
eq "cgroup walk: malformed pids.max -> exit 2" "$?" 2
hc_cg_walk "$cg" /app.slice/s.scope pids >/dev/null 2>&1; eq "cgroup walk: malformed pids.max, pids selector -> exit 2" "$?" 2
eq "cgroup walk: malformed pids.max does not break the memory measurement" "$(hc_cg_walk "$cg" /app.slice/s.scope memory)" "$((2*GIB_KB)) $((GIB_KB + 256*1024)) - -"
# the live measurement functions use their own controller only (stubbed _hc_cg_live walks the fixture tree)
iso=$(bash -c '. "$1"; cg=$2; _hc_cg_live() { hc_cg_walk "$cg" /app.slice/s.scope "$@"; }
  t=$(hc_measure_mem_total_kb); echo "total_rc=$?"; a=$(hc_measure_mem_avail_kb); echo "avail_rc=$?"
  c=$(hc_measure_cores); echo "cores=$c"; p=$(hc_measure_pids_headroom); echo "pids_rc=$?"' _ "$lib" "$cg" 2>&1 | tr '\n' ' ')
eq "live measures: a malformed pids.max fails only the pids measurement" "$iso" "total_rc=0 avail_rc=0 cores=$(_hc_min "$(nproc)" 2) pids_rc=2 "
printf '6000\n' > "$cg/app.slice/s.scope/pids.max"
printf '1 x\n' > "$cg/app.slice/cpu.max"
iso=$(bash -c '. "$1"; cg=$2; _hc_cg_live() { hc_cg_walk "$cg" /app.slice/s.scope "$@"; }
  t=$(hc_measure_mem_total_kb); echo "total_rc=$?"; p=$(hc_measure_pids_headroom); echo "pids=$p"; c=$(hc_measure_cores); echo "cores_rc=$?"' _ "$lib" "$cg" 2>&1 | tr '\n' ' ')
eq "live measures: a malformed cpu.max fails only the core count" "$iso" "total_rc=0 pids=5792:6000,7384:16384 cores_rc=2 "
printf '150000 100000\n' > "$cg/app.slice/cpu.max"
# R3-A behavioural (the reviewer's fixture 1, through the live wrapper): user slice 40000 with 38000 charged (reserve 2000,
# slack 0) above a scope 6000 with 4500 charged (reserve 1024, slack 476). 16 cores, plenty of memory, no RLIMIT_NPROC:
# hc_jobs must report the over-commit (1, exit 3), never the 14 the scope alone would allow.
mkdir -p "$cg/user.slice/s.scope"
printf '6000\n' > "$cg/user.slice/s.scope/pids.max"; printf '4500\n' > "$cg/user.slice/s.scope/pids.current"
printf '40000\n' > "$cg/user.slice/pids.max"; printf '38000\n' > "$cg/user.slice/pids.current"
fl=$(bash -c '. "$1"; cg=$2; _hc_cg_live() { hc_cg_walk "$cg" /user.slice/s.scope "$@"; }
  hc_measure_cores() { echo 16; }; hc_measure_mem_avail_kb() { echo 209715200; }; hc_measure_mem_total_kb() { echo 263192576; }
  hc_measure_nproc_limit() { echo unlimited; }; hc_measure_threads_used() { echo 0; }
  # host-limit: test-fixture simulated job size
  j=$(hc_jobs 1 1); echo "$j rc=$?"' _ "$lib" "$cg" 2>&1)
eq "R3-A hc_jobs: an ancestor whose own reserve is unmet binds (over-commit 1, exit 3)" "$fl" "1 rc=3"
# review r2 F-B: ONE level carries both memory.max and memory.high, high lower: the level's limit is the LOWER one
mkdir -p "$cg/b.slice"; printf '%s\n' $((4*GIB_KB*1024)) > "$cg/b.slice/memory.max"; printf '%s\n' $((3*GIB_KB*1024)) > "$cg/b.slice/memory.high"
printf '0\n' > "$cg/b.slice/memory.current"
eq "cgroup walk: memory.high below memory.max on one level binds" "$(hc_cg_walk "$cg" /b.slice | cut -d' ' -f1)" $((3*GIB_KB))
printf '%s\n' $((5*GIB_KB*1024)) > "$cg/b.slice/memory.high"
eq "cgroup walk: memory.max below memory.high on one level binds" "$(hc_cg_walk "$cg" /b.slice | cut -d' ' -f1)" $((4*GIB_KB))
printf 'garbage\n' > "$cg/app.slice/memory.high"; hc_cg_walk "$cg" /app.slice/s.scope >/dev/null 2>&1
eq "cgroup walk: malformed limit file -> exit 2 (never guessed)" "$?" 2
hc_cg_walk /nonexistent/cg /x >/dev/null 2>&1; eq "cgroup walk: no root -> exit 2" "$?" 2
# review r4 F-A: the LIVE chain shape, three limited levels with unlimited levels between them (measured 2026-12-15:
# scope 6000 -> app.slice 16384 -> user@1000.service max -> user-1000.slice 40000 -> user.slice max). The walk must pass
# THROUGH every unlimited level (RV-L1: a walk that stops at the first `max` level drops user-1000.slice), report all
# three pids levels deepest first, and the binding must read all three (RV-L2: two levels only would bind the scope).
# Memory and cpu get the same shape (an unlimited level between two limited ones) so a walk that stops early on any
# controller is caught. 16 cores: reserves 1024 / 1024 / 2000, slack 3976 / 12976 / 100 -> the OUTERMOST level binds.
L5=/user.slice/user-1000.slice/user@1000.service/app.slice/x.scope
mkdir -p "$cg$L5"
lvl() { # lvl <rel> <pids.max> <pids.current> <memory.max-bytes|max> <cpu.max quota|max>
  printf '%s\n' "$2" > "$cg$1/pids.max"; printf '%s\n' "$3" > "$cg$1/pids.current"
  printf '%s\n' "$4" > "$cg$1/memory.max"; printf 'max\n' > "$cg$1/memory.high"; printf '0\n' > "$cg$1/memory.current"
  printf '%s 100000\n' "$5" > "$cg$1/cpu.max"
}
lvl "$L5" 6000 1000 max max   # host-limit: test-fixture live-shape pids/memory/cpu fixture values
lvl /user.slice/user-1000.slice/user@1000.service/app.slice 16384 2384 $((8*GIB_KB*1024)) 800000   # host-limit: test-fixture live-shape level values
lvl /user.slice/user-1000.slice/user@1000.service max 2570 max max   # host-limit: test-fixture live-shape unlimited middle level
lvl /user.slice/user-1000.slice 40000 37900 $((4*GIB_KB*1024)) 300000   # host-limit: test-fixture live-shape outermost limited level
lvl /user.slice max 2596 max max   # host-limit: test-fixture live-shape unlimited top level
eq "F-A live shape: walk passes every unlimited level (pids, memory, cpu)" "$(hc_cg_walk "$cg" "$L5")" "$((4*GIB_KB)) $((4*GIB_KB)) 3 5000:6000,14000:16384,2100:40000"
eq "F-A live shape: pids selector lists all three limited levels" "$(hc_cg_walk "$cg" "$L5" pids)" "- - - 5000:6000,14000:16384,2100:40000"
eq "F-A live shape: binding over three levels, the outermost binds (RV-L2)" "$(hc_derive_pids_binding 16 5000:6000,14000:16384,2100:40000)" "2100 40000 2000"
eq "F-A live shape: binding over the walk" "$(hc_derive_pids_binding 16 "$(hc_cg_walk "$cg" "$L5" pids | cut -d' ' -f4)")" "2100 40000 2000"
eq "F-A live shape: jobs bounded by the outermost level ((2100 - 2000) / 100 = 1)" "$(hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 unlimited 0 100 "$(hc_cg_walk "$cg" "$L5" pids | cut -d' ' -f4)")" 1
printf '38000\n' > "$cg/user.slice/user-1000.slice/pids.current"   # 2000 free = its reserve: still 0 jobs of 100 -> exit 3
hc_derive_jobs 16 $((200*GIB_KB)) $((251*GIB_KB)) 1 unlimited 0 100 "$(hc_cg_walk "$cg" "$L5" pids | cut -d' ' -f4)" >/dev/null; eq "F-A live shape: outermost at its reserve -> over-commit exit 3" "$?" 3
printf '37900\n' > "$cg/user.slice/user-1000.slice/pids.current"
# RV-L5: pids.current with a leading zero is decimal (01000 read as octal would be 512, free 5488)
printf '01000\n' > "$cg$L5/pids.current"
eq "F-A pids.current with a leading zero is decimal (RV-L5)" "$(hc_cg_walk "$cg" "$L5" pids | cut -d' ' -f4)" "5000:6000,14000:16384,2100:40000"
printf '1000\n' > "$cg$L5/pids.current"
# review r4 nit: a process in the root cgroup (relative path `/`) reads the root ONCE (it used to be listed twice)
rt="$(mktemp -d)"; [ -n "$rt" ] && [ -d "$rt" ] || { echo "FAIL: no sandbox"; exit 1; }
printf '100\n' > "$rt/pids.max"; printf '10\n' > "$rt/pids.current"   # host-limit: test-fixture root-level pids values
eq "cgroup walk: relative path / reads the root once" "$(hc_cg_walk "$rt" / pids)" "- - - 90:100"
rm -rf "${rt:?}"

# control needle: the live measurements see a real host (positive) and are plausible
lc=$(hc_measure_cores); ge "live cores" "${lc:-0}" 1
lt=$(hc_measure_mem_total_kb); ge "live MemTotal >= 256 MiB" "${lt:-0}" 262144
la=$(hc_measure_mem_avail_kb); le "live avail <= total" "${la:-999999999999}" "${lt:-0}"
ll=$(hc_measure_nproc_limit); [ -n "$ll" ] && ok || bad "live nproc limit unreadable"
lu=$(hc_measure_threads_used); ge "live threads >= 1" "${lu:-0}" 1
lp=$(hc_measure_pids_headroom); case "$lp" in max|[0-9]*:[0-9]*) ok ;; *) bad "live pids levels '$lp'" ;; esac
# F-A live oracle: count the limited pids levels of THIS process's chain with a plain loop (independent of the walk) and
# require the walk to list exactly that many (RV-L1 measured: a walk that stops at the first `max` level drops
# user-1000.slice on the live host). No cgroup v2 / no pids controller: both sides are `max` / 0.
lrel=$(sed -n 's/^0:://p' /proc/self/cgroup 2>/dev/null | head -n 1); nlim=0
if [ -n "$lrel" ] && [ -d /sys/fs/cgroup ]; then
  ld="/sys/fs/cgroup$lrel"
  while :; do
    if [ -r "$ld/pids.max" ] && [ "$(cat "$ld/pids.max")" != max ]; then nlim=$((nlim+1)); fi
    [ "$ld" = /sys/fs/cgroup ] && break; ld=${ld%/*}; [ -n "$ld" ] || break
  done
fi
if [ "$lp" = max ]; then nwalk=0; else nwalk=$(printf '%s\n' "$lp" | tr ',' '\n' | grep -c ':'); fi
eq "live: the walk lists every limited pids level of the chain ($nlim by direct read)" "$nwalk" "$nlim"
lb=$(hc_derive_pids_binding "${lc:-1}" "${lp:-x}"); case "$lb" in max|[0-9]*" "[0-9]*" "[0-9]*) ok ;; *) bad "live pids binding '$lb'" ;; esac
lj=$(hc_jobs $GIB_KB); ge "live jobs >= 1" "$lj" 1; le "live jobs <= cores" "$lj" "${lc:-0}"
lto=$(hc_timeout 10); ge "live scaled timeout >= base" "$lto" 10

echo "host_capacity: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
