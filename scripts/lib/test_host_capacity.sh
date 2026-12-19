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
trap 'rm -rf "${cg:?}"; [ -z "${rt-}" ] || rm -rf "${rt:?}"; [ -z "${sb_r7-}" ] || rm -rf "${sb_r7:?}"' EXIT   # every sandbox of this suite (r7 N12)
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
# ---- review r7 fallback / error table: every read and parse error branch of hc_cg_walk has its own exact test --------
# A fresh one-level fixture per case (4 GiB limit, 1 GiB charged, 2 CPUs, 10 of 100 pids). Three ways to break a read:
#   a DIRECTORY in place of the file (it exists and is readable, but the read fails), a MALFORMED value, and a FAULT-
#   INJECTED read tool (a `cat` shell function shadows the binary in a child shell): `partial:<file>` prints the right
#   digits and then FAILS (a read error after partial output), `ok:<file>` succeeds whatever the file mode (it shows that
#   the mode check, not the read, refuses a mode-000 file), `awkpartial` (the memory.stat read prints, then FAILS: the
#   reclaimable page cache is then not added). Each error case must give exactly "rc=2 out=" (no measurement).
#   The controls must give the full line: the fault injection is transparent where it does not fault.
fi_root="$cg/fi"
fi_make() {
  rm -rf "${fi_root:?}"; mkdir -p "$fi_root/a"
  printf '4294967296\n' > "$fi_root/a/memory.max"; printf 'max\n' > "$fi_root/a/memory.high"   # host-limit: test-fixture 4 GiB limit
  printf '1073741824\n' > "$fi_root/a/memory.current"; printf 'inactive_file 0\n' > "$fi_root/a/memory.stat"   # host-limit: test-fixture 1 GiB charged
  printf '200000 100000\n' > "$fi_root/a/cpu.max"   # host-limit: test-fixture 2 CPUs
  printf '100\n' > "$fi_root/a/pids.max"; printf '10\n' > "$fi_root/a/pids.current"   # host-limit: test-fixture pids 10 of 100
}
fi_walk() {   # fi_walk <none|partial:FILE|ok:FILE> <relative path>: prints "rc=<exit> out=<stdout>"
  bash -c '. "$1"; f=$2
    v() { case $1 in */memory.max) printf 4294967296 ;; */memory.high) printf 4294967296 ;; */memory.current) printf 1073741824 ;;
            */cpu.max) printf "200000 100000" ;; */pids.max) printf 100 ;; */pids.current) printf 10 ;; esac; }
    case $f in
      partial:*) n=${f#partial:}; cat() { case $1 in */"$n") v "$1"; return 1 ;; *) command cat "$@" ;; esac; } ;;
      ok:*) n=${f#ok:}; cat() { case $1 in */"$n") v "$1"; printf "\n"; return 0 ;; *) command cat "$@" ;; esac; } ;;
      awkpartial) awk() { command awk "$@"; return 1; } ;;   # the memory.stat read prints its value, then FAILS
    esac
    o=$(hc_cg_walk "$3" "$4"); echo "rc=$? out=$o"' _ "$lib" "$1" "$fi_root" "$2" 2>/dev/null
}
fi_full="rc=0 out=$((4*GIB_KB)) $((3*GIB_KB)) 2 90:100"
fi_make; eq "r7 table control: the fixture walk gives the full line" "$(fi_walk none /a)" "$fi_full"
for f in memory.max memory.current cpu.max pids.max pids.current; do
  fi_make; eq "r7 table control: an ok:$f read tool on a readable file is transparent" "$(fi_walk "ok:$f" /a)" "$fi_full"
done
fi_make; eq "r7 table hc_cg_walk:117 a relative path without a leading / -> exit 2" "$(fi_walk none a)" "rc=2 out="
for f in memory.max memory.high memory.current cpu.max pids.max pids.current; do
  fi_make; rm -f "$fi_root/a/$f"; mkdir "$fi_root/a/$f"
  eq "r7 table hc_cg_walk: $f is a directory (exists, read fails) -> exit 2" "$(fi_walk none /a)" "rc=2 out="
  fi_make; eq "r7 table hc_cg_walk: a read of $f that fails after printing its digits -> exit 2 (never believed)" "$(fi_walk "partial:$f" /a)" "rc=2 out="
done
fi_make; printf 'inactive_file 536870912\n' > "$fi_root/a/memory.stat"   # host-limit: test-fixture 512 MiB reclaimable page cache
eq "r7 table control: inactive_file of 512 MiB raises the free by 512 MiB" "$(fi_walk none /a)" "rc=0 out=$((4*GIB_KB)) $((3*GIB_KB + 512*1024)) 2 90:100"
eq "r7 table hc_cg_walk:137 a memory.stat read that fails after printing inactive_file adds nothing" "$(fi_walk awkpartial /a)" "$fi_full"
fi_make; printf '0 100000\n' > "$fi_root/a/cpu.max"   # host-limit: test-fixture a zero cpu quota
eq "r7 table hc_cg_walk:155 a zero cpu quota rounds to 0 CPUs and is floored at 1" "$(fi_walk none /a)" "rc=0 out=$((4*GIB_KB)) $((3*GIB_KB)) 1 90:100"
fi_make; printf 'n/a\n' > "$fi_root/a/memory.current"
eq "r7 table hc_cg_walk:134 a malformed memory.current -> exit 2 (never read as 0)" "$(fi_walk none /a)" "rc=2 out="
if [ "$(id -u)" -ne 0 ]; then
  for f in memory.max memory.high memory.current cpu.max pids.max pids.current; do
    fi_make; chmod 000 "$fi_root/a/$f"
    eq "r7 table hc_cg_walk: a mode-000 $f is refused by the mode check even when the read tool would succeed -> exit 2" "$(fi_walk "ok:$f" /a)" "rc=2 out="
    chmod 600 "$fi_root/a/$f"
  done
else
  echo "SKIP: running as root reads mode-000 files; the r7 mode-check cases are not exercised"
fi
# _hc_cg_live_at (the pure form of _hc_cg_live, review r7 table): every "no chain found" exit gives exactly the
# no-limit line, a found chain is walked, the selector is forwarded, and the live wrapper reads /proc/self/cgroup
fi_make; fi_pf="$cg/fi_proc"
fi_live() { o=$(_hc_cg_live_at "$@"); echo "$o rc=$?"; }   # fi_live <args>: "<stdout> rc=<exit>"
printf '12:memory:/x\n0::/a\n' > "$fi_pf"; eq "r7 table _hc_cg_live_at: a v2 line is walked" "$(fi_live "$fi_pf" "$fi_root")" "${fi_full#rc=0 out=} rc=0"
eq "r7 table _hc_cg_live_at: the selector is forwarded" "$(fi_live "$fi_pf" "$fi_root" pids)" "- - - 90:100 rc=0"
eq "r9 I _hc_cg_live_at: an absent /proc/self/cgroup is unmeasurable, never no-limit" "$(fi_live "$cg/no-such-file" "$fi_root")" " rc=2"
printf '12:memory:/x\n' > "$fi_pf"; eq "r7 table _hc_cg_live_at: no 0:: line (cgroup v1) -> max max max max" "$(fi_live "$fi_pf" "$fi_root")" "max max max max rc=0"
printf '0::\n' > "$fi_pf"; eq "r7 table _hc_cg_live_at: a 0:: line with an empty path -> max max max max" "$(fi_live "$fi_pf" "$fi_root")" "max max max max rc=0"
printf '0::/a\n' > "$fi_pf"; eq "r9 I _hc_cg_live_at: a v2 line without the cgroup root directory is unmeasurable" "$(fi_live "$fi_pf" "$cg/no-such-dir")" " rc=2"
if [ "$(id -u)" -ne 0 ]; then
  printf '0::/a\n' > "$fi_pf"; chmod 000 "$fi_pf"
  eq "r9 I _hc_cg_live_at: a mode-000 /proc/self/cgroup is unmeasurable" "$(fi_live "$fi_pf" "$fi_root")" " rc=2"
  chmod 600 "$fi_pf"; chmod 600 "$fi_root/a"   # read but not search: the limit files cannot be stat-ed
  eq "r9 I hc_cg_walk: a non-searchable level directory is refused, never read as no limit" "$(fi_walk ok /a)" "rc=2 out="
  chmod 700 "$fi_root/a"
else
  echo "SKIP: running as root; the r9 mode cases are not exercised"
fi
# review r3 G: hc_jobs with unmeasurable memory REFUSES (rc 2, no count), override or not
for r9g in 'hc_measure_mem_avail_kb' 'hc_measure_mem_total_kb'; do
  for r9o in '' 4; do
    o=$(HELIX_JOBS="$r9o" bash -c '. "$1"; eval "$2() { return 2; }"; j=$(hc_jobs 1 1 2>/dev/null); echo "out=$j rc=$?"' _ "$lib" "$r9g")   # host-limit: test-fixture refusal case inputs and expected status
    eq "r9 G hc_jobs: $r9g unmeasurable, HELIX_JOBS='$r9o' -> refused" "$o" "out= rc=2"   # host-limit: test-fixture refusal case inputs and expected status
  done
done
o=$(bash -c '. "$1"; hc_measure_threads_used() { return 2; }; j=$(hc_jobs 1 1 2>/dev/null); echo "out=$j rc=$?"' _ "$lib")
eq "r9 G hc_jobs: a non-memory input unmeasurable -> still 1 job (serial)" "$o" "out=1 rc=0"
eq "r7 table _hc_cg_live_at: fewer than two arguments -> exit 2" "$(fi_live "$fi_pf")" " rc=2"
eq "r7 table _hc_cg_live: the live wrapper walks /proc/self/cgroup over /sys/fs/cgroup (memory limit)" "$(_hc_cg_live memory | cut -d' ' -f1)" "$(_hc_cg_live_at /proc/self/cgroup /sys/fs/cgroup memory | cut -d' ' -f1)"
rm -f "${fi_pf:?}"
rm -rf "${fi_root:?}"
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

# ---- review r5 (structural replacement, r6): the walk against an INDEPENDENT oracle over many chain shapes ----------
# Fixed fixtures only ever had the OUTER level smaller, so a walk that kept the outermost value instead of the minimum
# (RV5-1 limit, RV5-2 free, RV5-3 cpu), a free that was not floored (RV5-5) and an unreadable ancestor that was skipped
# (RV5-7) all passed. test_host_capacity_oracle.py builds named shapes (deepest-smaller, outer-smaller, middle `max`,
# current above the limit, outer free binding, unreadable ancestor) plus 40 seeded random chains (leading zeros, no
# trailing newline in cpu.max, malformed and unreadable files), and computes the expected line from the documented
# contract. The walk runs under bash AND dash (the library is POSIX sh; HC_PROPERTY_SHELLS narrows the list, the mutation
# harness uses bash only to keep its run time) and must match the oracle: the `all` selector on every case, and every
# single-controller selector on every case where `all` is refused (a broken file of one controller must not hide another).
oracle="$here/test_host_capacity_oracle.py"
pg="$cg/prop"; mkdir -p "$pg"
if command -v python3 >/dev/null 2>&1 && [ -r "$oracle" ]; then
  python3 "$oracle" gen 20261215 "$pg/t" 40 > "$pg/cases" || bad "oracle generator failed"   # host-limit: test-fixture seed and case count
  python3 "$oracle" expect "$pg/cases" > "$pg/all" || bad "oracle expect failed"
  nexp=$(grep -c '' "$pg/all"); ge "property: oracle produced case lines" "$nexp" 184   # host-limit: test-fixture 46 cases x 4 selectors
  # the plan: `all` for every case, every selector where `all` is refused
  awk '$2=="all" && $3==2 {r[$1]=1} {l[NR]=$0; i[NR]=$1; s[NR]=$2} END {for (n=1;n<=NR;n++) if (s[n]=="all" || r[i[n]]) print l[n]}' "$pg/all" > "$pg/expect"
  nref=$(grep -c '^[0-9]* all 2 $' "$pg/expect"); ge "property: refusal cases generated (the fault branch is live)" "$nref" 5
  # shellcheck disable=SC2016
  walk_all='. "$1"; t=$(printf "\t"); i=0
    while IFS=$t read -r r l; do eval "c_$i=\$r; l_$i=\$l"; i=$((i+1)); done < "$2"
    while read -r i s _rest; do eval "r=\$c_$i; l=\$l_$i"
      o=$(hc_cg_walk "$r" "$l" "$s" 2>/dev/null); printf "%s %s %s %s\n" "$i" "$s" "$?" "$o"; done < "$3"'
  for sh in ${HC_PROPERTY_SHELLS:-bash dash}; do
    if ! command -v "$sh" >/dev/null 2>&1; then echo "SKIP: $sh not installed (property run under $sh not performed)"; continue; fi
    "$sh" -c "$walk_all" _ "$lib" "$pg/cases" "$pg/expect" > "$pg/got.$sh" 2>&1
    nmis=$(diff "$pg/got.$sh" "$pg/expect" | grep -c '^<')
    if [ "$nmis" -ne 0 ]; then diff "$pg/got.$sh" "$pg/expect" | head -n 12 | sed "s/^/  [$sh] /"; fi
    eq "property ($sh): hc_cg_walk equals the oracle on every case x selector" "$nmis" 0
  done
  # the named shapes, pinned by hand as well (so a broken oracle cannot hide them): deepest level smallest everywhere
  ds="$pg/t/named-deepest-smaller"
  eq "RV5-1/2 deepest-smaller: limit and free come from the deepest level" "$(hc_cg_walk "$ds" /l0/l1/l2 memory)" "$((2*GIB_KB)) $((2*GIB_KB - 512*1024)) - -"
  eq "RV5-3 deepest-smaller: cpu comes from the deepest level" "$(hc_cg_walk "$ds" /l0/l1/l2 cpu)" "- - 2 -"
  eq "RV5-5 current above the limit: free floored at 0" "$(hc_cg_walk "$pg/t/named-current-above-limit" /l0/l1 memory)" "$((2*GIB_KB)) 0 - -"
  eq "outer free binds: free is the outer level's own headroom" "$(hc_cg_walk "$pg/t/named-outer-free-binds" /l0/l1 memory)" "$((4*GIB_KB)) $((512*1024)) - -"
  eq "middle max: walk passes the unlimited middle level" "$(hc_cg_walk "$pg/t/named-middle-max" /l0/l1/l2 memory | cut -d' ' -f1)" $((4*GIB_KB))
  if [ "$(id -u)" -ne 0 ]; then
    hc_cg_walk "$pg/t/named-unreadable-ancestor" /l0/l1/l2 memory >/dev/null 2>&1
    eq "RV5-7 unreadable ANCESTOR memory.max -> exit 2 (never skipped)" "$?" 2
    eq "RV5-7 unreadable ancestor memory file does not fail the cpu walk" "$(hc_cg_walk "$pg/t/named-unreadable-ancestor" /l0/l1/l2 cpu)" "- - 2 -"
  else
    echo "SKIP: running as root reads mode-000 files; unreadable-file cases not exercised"
  fi
else
  bad "property: python3 or the oracle is missing ($oracle)"
fi
# leading zeros and a cpu.max without a trailing newline are decimal (octal hazard; `read -r` used to fail at EOF)
mkdir -p "$cg/z.slice"
printf '%s\n' $((4*GIB_KB*1024)) > "$cg/z.slice/memory.max"
printf '01073741824\n' > "$cg/z.slice/memory.current"                   # 1 GiB, leading zero
printf 'anon 1\ninactive_file 0536870912\n' > "$cg/z.slice/memory.stat"  # 512 MiB, leading zero
printf '0200000 0100000' > "$cg/z.slice/cpu.max"                         # 2 cpus, leading zeros, NO trailing newline
eq "leading zeros in memory.current / inactive_file / cpu.max are decimal; cpu.max without a newline is read" "$(hc_cg_walk "$cg" /z.slice)" "$((4*GIB_KB)) $((4*GIB_KB - GIB_KB + 512*1024)) 2 max"
# r4 (class: the quota and the period are normalised INDEPENDENTLY; equal-ratio octal pairs hid a missing normalisation):
# quota alone with a leading zero (0150000 = 150000 decimal, 53248 octal -> 2 vs 1 cpus), period alone (300000/0100000 -> 3 vs 10)
printf '0150000 100000\n' > "$cg/z.slice/cpu.max"
eq "cpu.max quota with a leading zero is decimal (2 cpus, not the octal 1)" "$(hc_cg_walk "$cg" /z.slice cpu)" "- - 2 -"
printf '300000 0100000\n' > "$cg/z.slice/cpu.max"
eq "cpu.max period with a leading zero is decimal (3 cpus, not the octal 10)" "$(hc_cg_walk "$cg" /z.slice cpu)" "- - 3 -"
printf '100000 100000\njunk\n' > "$cg/z.slice/cpu.max"; hc_cg_walk "$cg" /z.slice cpu >/dev/null 2>&1
eq "cpu.max with a second line is malformed -> exit 2" "$?" 2
printf '100000 100000\n \n' > "$cg/z.slice/cpu.max"; hc_cg_walk "$cg" /z.slice cpu >/dev/null 2>&1
eq "cpu.max with a whitespace-only second line is malformed -> exit 2 (one line, not two fields)" "$?" 2
printf '100000 100000 7\n' > "$cg/z.slice/cpu.max"; hc_cg_walk "$cg" /z.slice cpu >/dev/null 2>&1
eq "cpu.max with three fields is malformed -> exit 2" "$?" 2
printf '100000 0\n' > "$cg/z.slice/cpu.max"; hc_cg_walk "$cg" /z.slice cpu >/dev/null 2>&1
eq "cpu.max with a zero period -> exit 2" "$?" 2
# a limited level without memory.current, and an unreadable ANCESTOR cpu.max, refuse (exit 2): never skipped, never 0
mkdir -p "$cg/y.slice/s.scope"; printf '%s\n' $((2*GIB_KB*1024)) > "$cg/y.slice/memory.max"
hc_cg_walk "$cg" /y.slice/s.scope memory >/dev/null 2>&1; eq "a limited level without memory.current -> exit 2 (never read as 0)" "$?" 2
if [ "$(id -u)" -ne 0 ]; then
  printf '200000 100000\n' > "$cg/y.slice/cpu.max"; chmod 000 "$cg/y.slice/cpu.max"
  hc_cg_walk "$cg" /y.slice/s.scope cpu >/dev/null 2>&1; eq "unreadable ANCESTOR cpu.max -> exit 2 (never skipped)" "$?" 2
  chmod 600 "$cg/y.slice/cpu.max"
fi
# RV5-11 / own mutants: the memory and core measurements apply the cgroup limit (value, not only the exit code)
msr=$(bash -c '. "$1"; _hc_meminfo() { case $1 in MemTotal) echo 33554432 ;; MemAvailable) echo 30000000 ;; esac; }
  _hc_cg_live() { echo "4194304 1048576 2 max"; }   # host-limit: test-fixture stubbed chain
  echo "$(hc_measure_mem_total_kb) $(hc_measure_mem_avail_kb) $(hc_measure_cores)"' _ "$lib" 2>&1)
eq "RV5-11 measures: total / avail / cores are capped by the cgroup chain" "$msr" "4194304 1048576 $(_hc_min "$(nproc)" 2)"
msr=$(bash -c '. "$1"; _hc_meminfo() { case $1 in MemTotal) echo 33554432 ;; MemAvailable) echo 30000000 ;; esac; }
  _hc_cg_live() { echo "99999999999 99999999999 999 max"; }   # host-limit: test-fixture limits above the host
  echo "$(hc_measure_mem_total_kb) $(hc_measure_mem_avail_kb) $(hc_measure_cores)"' _ "$lib" 2>&1)
eq "measures: a cgroup limit ABOVE the host never raises total / avail / cores" "$msr" "33554432 30000000 $(nproc)"
msr=$(bash -c '. "$1"; _hc_meminfo() { echo 33554432; }; _hc_cg_live() { echo "x y z w"; }
  hc_measure_mem_total_kb; echo "t=$?"; hc_measure_mem_avail_kb; echo "a=$?"; hc_measure_cores; echo "c=$?"; hc_measure_pids_headroom; echo "p=$?"' _ "$lib" 2>/dev/null | tr '\n' ' ')
eq "measures: a non-numeric walk field is refused (exit 2), never forwarded" "$msr" "t=2 a=2 c=2 p=2 "
# ---- review r7 table: every error and fallback branch of the measurements, exact values. Each child shell shadows the
# command the measurement reads (nproc, ps, df, awk, ulimit) or the library's own helpers (_hc_cg_live, _hc_meminfo) with
# a function, so each branch is driven on purpose; a failure AFTER printing digits pins `|| return 2` (a fall-through
# mutant would use the digits). Run under bash and dash (POSIX: a function is found before a regular builtin).
mx() {   # mx <shell> <stubs and call> : prints "rc=<status> out=<stdout>"
  mx_o=$("$1" -c ". \"\$1\"; $2" _ "$lib" 2>/dev/null); mx_r=$?
  printf 'rc=%s out=%s\n' "$mx_r" "$mx_o"
}
for mxsh in bash dash; do
  mxc='_hc_cg_live() { echo "- - max -"; }; hc_measure_cores'   # host-limit: test-fixture stubbed cpu walk (no cgroup cpu limit)
  eq "r7 table $mxsh cores: nproc fails, no output -> rc 2" "$(mx "$mxsh" "nproc() { return 1; }; $mxc")" "rc=2 out="
  eq "r7 table $mxsh cores: nproc prints 8 then fails -> rc 2 (never the printed value)" "$(mx "$mxsh" "nproc() { echo 8; return 1; }; $mxc")" "rc=2 out="  # host-limit: test-fixture stubbed nproc
  eq "r7 table $mxsh cores: nproc non-numeric -> rc 2" "$(mx "$mxsh" "nproc() { echo abc; }; $mxc")" "rc=2 out="
  eq "r7 table $mxsh cores: no cgroup cpu limit -> nproc" "$(mx "$mxsh" "nproc() { echo 8; }; $mxc")" "rc=0 out=8"  # host-limit: test-fixture stubbed nproc
  eq "r7 table $mxsh cores: cpu walk fails, no output -> rc 2" "$(mx "$mxsh" 'nproc() { echo 8; }; _hc_cg_live() { return 2; }; hc_measure_cores')" "rc=2 out="  # host-limit: test-fixture stubbed nproc
  eq "r7 table $mxsh cores: cpu walk prints a field then fails -> rc 2" "$(mx "$mxsh" 'nproc() { echo 8; }; _hc_cg_live() { echo "- - 2 -"; return 2; }; hc_measure_cores')" "rc=2 out="  # host-limit: test-fixture stubbed nproc and walk
  eq "r7 table $mxsh cores: cpu field missing -> rc 2" "$(mx "$mxsh" 'nproc() { echo 8; }; _hc_cg_live() { echo "- -"; }; hc_measure_cores')" "rc=2 out="  # host-limit: test-fixture stubbed nproc
  eq "r7 table $mxsh cores: cpu limit 2 below nproc 8 -> 2" "$(mx "$mxsh" 'nproc() { echo 8; }; _hc_cg_live() { echo "- - 2 -"; }; hc_measure_cores')" "rc=0 out=2"  # host-limit: test-fixture stubbed nproc and walk
  # hc_measure_mem_total_kb / hc_measure_mem_avail_kb (MemTotal / MemAvailable, then the memory walk fields 1 / 2)
  for mxm in "hc_measure_mem_total_kb:4194304 - - -:MemTotal" "hc_measure_mem_avail_kb:- 4194304 - -:MemAvailable"; do  # host-limit: test-fixture a 4 GiB cgroup field
    mxf=${mxm%%:*}; mxw=${mxm#*:}; mxw=${mxw%:*}; mxk=${mxm##*:}
    eq "r7 table $mxsh $mxf: $mxk empty -> rc 2" "$(mx "$mxsh" "_hc_meminfo() { :; }; _hc_cg_live() { echo '$mxw'; }; $mxf")" "rc=2 out="
    eq "r7 table $mxsh $mxf: $mxk non-numeric -> rc 2" "$(mx "$mxsh" "_hc_meminfo() { echo n/a; }; _hc_cg_live() { echo '$mxw'; }; $mxf")" "rc=2 out="
    eq "r7 table $mxsh $mxf: memory walk fails, no output -> rc 2" "$(mx "$mxsh" "_hc_meminfo() { echo 33554432; }; _hc_cg_live() { return 2; }; $mxf")" "rc=2 out="  # host-limit: test-fixture a 32 GiB host
    eq "r7 table $mxsh $mxf: memory walk prints its fields then fails -> rc 2" "$(mx "$mxsh" "_hc_meminfo() { echo 33554432; }; _hc_cg_live() { echo '$mxw'; return 2; }; $mxf")" "rc=2 out="  # host-limit: test-fixture a 32 GiB host
    eq "r7 table $mxsh $mxf: memory walk empty -> rc 2" "$(mx "$mxsh" "_hc_meminfo() { echo 33554432; }; _hc_cg_live() { echo; }; $mxf")" "rc=2 out="  # host-limit: test-fixture a 32 GiB host
    eq "r7 table $mxsh $mxf: limit 4 GiB below the 32 GiB host -> the limit" "$(mx "$mxsh" "_hc_meminfo() { echo 33554432; }; _hc_cg_live() { echo '$mxw'; }; $mxf")" "rc=0 out=4194304"  # host-limit: test-fixture a 32 GiB host
    eq "r7 table $mxsh $mxf: no cgroup limit -> $mxk" "$(mx "$mxsh" "_hc_meminfo() { echo 33554432; }; _hc_cg_live() { echo 'max max max max'; }; $mxf")" "rc=0 out=33554432"  # host-limit: test-fixture a 32 GiB host
  done
  # hc_measure_pids_headroom (the walk's field 4)
  eq "r7 table $mxsh pids: walk fails, no output -> rc 2" "$(mx "$mxsh" '_hc_cg_live() { return 2; }; hc_measure_pids_headroom')" "rc=2 out="
  eq "r7 table $mxsh pids: walk prints levels then fails -> rc 2" "$(mx "$mxsh" '_hc_cg_live() { echo "- - - 100:200"; return 2; }; hc_measure_pids_headroom')" "rc=2 out="  # host-limit: test-fixture stubbed pids level
  eq "r7 table $mxsh pids: field 4 missing -> rc 2" "$(mx "$mxsh" '_hc_cg_live() { echo "- - -"; }; hc_measure_pids_headroom')" "rc=2 out="
  eq "r7 table $mxsh pids: field 4 not a level list -> rc 2" "$(mx "$mxsh" '_hc_cg_live() { echo "- - - 12a:30"; }; hc_measure_pids_headroom')" "rc=2 out="  # host-limit: test-fixture malformed level
  eq "r7 table $mxsh pids: no limited level -> max" "$(mx "$mxsh" '_hc_cg_live() { echo "max max max max"; }; hc_measure_pids_headroom')" "rc=0 out=max"
  eq "r7 table $mxsh pids: two levels forwarded as they are" "$(mx "$mxsh" '_hc_cg_live() { echo "- - - 5:10,7:20"; }; hc_measure_pids_headroom')" "rc=0 out=5:10,7:20"  # host-limit: test-fixture stubbed pids levels
  # hc_measure_nproc_limit (/proc/self/limits through awk, then `ulimit -u`)
  eq "r7 table $mxsh nproc limit: /proc/self/limits value wins over ulimit" "$(mx "$mxsh" 'awk() { echo 4096; }; ulimit() { echo 1; }; hc_measure_nproc_limit')" "rc=0 out=4096"  # host-limit: test-fixture stubbed RLIMIT_NPROC
  eq "r7 table $mxsh nproc limit: no limits line -> ulimit -u" "$(mx "$mxsh" 'awk() { :; }; ulimit() { echo 777; }; hc_measure_nproc_limit')" "rc=0 out=777"  # host-limit: test-fixture stubbed RLIMIT_NPROC
  eq "r7 table $mxsh nproc limit: unlimited in the limits file" "$(mx "$mxsh" 'awk() { echo unlimited; }; hc_measure_nproc_limit')" "rc=0 out=unlimited"
  eq "r7 table $mxsh nproc limit: unlimited from ulimit" "$(mx "$mxsh" 'awk() { :; }; ulimit() { echo unlimited; }; hc_measure_nproc_limit')" "rc=0 out=unlimited"
  eq "r7 table $mxsh nproc limit: neither source answers -> rc 2" "$(mx "$mxsh" 'awk() { :; }; ulimit() { :; }; hc_measure_nproc_limit')" "rc=2 out="
  eq "r7 table $mxsh nproc limit: non-numeric -> rc 2" "$(mx "$mxsh" 'awk() { echo 12x; }; hc_measure_nproc_limit')" "rc=2 out="
  # hc_measure_threads_used (ps), hc_measure_load_x100 (awk on /proc/loadavg), hc_measure_disk_* (df)
  eq "r7 table $mxsh threads: ps fails -> rc 2" "$(mx "$mxsh" 'ps() { return 1; }; hc_measure_threads_used')" "rc=2 out="
  eq "r7 table $mxsh threads: ps prints lines then fails -> rc 2" "$(mx "$mxsh" 'ps() { printf "a\nb\n"; return 1; }; hc_measure_threads_used')" "rc=2 out="
  eq "r7 table $mxsh threads: ps prints nothing -> rc 2" "$(mx "$mxsh" 'ps() { :; }; hc_measure_threads_used')" "rc=2 out="
  eq "r7 table $mxsh threads: three lines -> 3" "$(mx "$mxsh" 'ps() { printf "a\nb\nc\n"; }; hc_measure_threads_used')" "rc=0 out=3"
  eq "r7 table $mxsh load: 850 -> 850" "$(mx "$mxsh" 'awk() { echo 850; }; hc_measure_load_x100')" "rc=0 out=850"  # host-limit: test-fixture stubbed load
  eq "r7 table $mxsh load: non-numeric -> rc 2" "$(mx "$mxsh" 'awk() { echo abc; }; hc_measure_load_x100')" "rc=2 out="
  eq "r7 table $mxsh load: awk fails -> rc 2" "$(mx "$mxsh" 'awk() { return 1; }; hc_measure_load_x100')" "rc=2 out="
  for mxf in hc_measure_disk_free_bytes hc_measure_disk_total_bytes; do
    eq "r7 table $mxsh $mxf: df value, spaces trimmed" "$(mx "$mxsh" "df() { printf 'Avail\n 123456 \n'; }; $mxf /x")" "rc=0 out=123456"  # host-limit: test-fixture stubbed df
    eq "r7 table $mxsh $mxf: df non-numeric -> rc 2" "$(mx "$mxsh" "df() { printf 'Avail\nabc\n'; }; $mxf /x")" "rc=2 out="
    eq "r7 table $mxsh $mxf: df fails -> rc 2" "$(mx "$mxsh" "df() { return 1; }; $mxf /x")" "rc=2 out="
  done
  eq "r7 table $mxsh hc_timeout: non-numeric base -> rc 2" "$(mx "$mxsh" 'hc_timeout abc')" "rc=2 out="
  eq "r7 table $mxsh hc_timeout: empty base -> rc 2" "$(mx "$mxsh" 'hc_timeout')" "rc=2 out="
  eq "r7 table $mxsh hc_timeout: 19-digit base -> rc 2" "$(mx "$mxsh" 'hc_timeout 1234567890123456789')" "rc=2 out="  # host-limit: test-fixture 19 digits, one past the int64 cap
  # review r7 sweep: the base is refused BEFORE the scale is measured (with the guard falling through, the refusal still
  # came from hc_derive_scaled_timeout, rc 2, but only after a scale measurement and its NOTICE); stderr is kept here
  eq "r7 table $mxsh hc_timeout: a refused base never measures the scale (no NOTICE)" \
    "$(env -u HELIX_TIMEOUT_SCALE "$mxsh" -c '. "$1"; hc_measure_cores() { return 2; }; hc_timeout abc; echo "rc=$?"' _ "$lib" 2>&1)" "rc=2"
  eq "r7 table $mxsh hc_ceiling_kb: total prints digits then fails -> rc 2" "$(mx "$mxsh" 'hc_measure_mem_total_kb() { echo 1000; return 2; }; hc_ceiling_kb')" "rc=2 out="
  eq "r7 table $mxsh hc_ceiling_kb: total 1000 -> 600" "$(mx "$mxsh" 'hc_measure_mem_total_kb() { echo 1000; }; hc_ceiling_kb')" "rc=0 out=600"
done
# ---- review r7 table: every refusal and fallback of the derive functions, exact values ------------------------------
dx() { dx_o=$("$@" 2>/dev/null); dx_r=$?; printf 'rc=%s out=%s\n' "$dx_r" "$dx_o"; }   # dx <function> <args...>
# 19 digits: one past the 18-digit int64 cap of _hc_isnum. A non-digit argument is ALSO refused by a later `-ge` test,
# so only an all-digit value that is too long proves the `_hc_isnum ... || return 2` guard itself (sweep r7: a
# fall-through mutant of that guard survived every non-digit case)
d19=1234567890123456789   # host-limit: test-fixture 19 digits, one past the int64 cap
for dxc in "hc_derive_ceiling_kb|" "hc_derive_ceiling_kb|abc" "hc_derive_ceiling_kb|0" "hc_derive_reserve_cores|" \
  "hc_derive_reserve_cores|x" "hc_derive_reserve_cores|0" "hc_derive_thread_reserve|120000|x" "hc_derive_thread_reserve|120000|0" \
  "hc_derive_thread_reserve||4" "hc_derive_thread_reserve|12x|4" "hc_derive_pids_binding||max" "hc_derive_pids_binding|0|max" \
  "hc_derive_pids_binding|1|max|x" "hc_derive_pids_binding|1|" "hc_derive_pids_binding|1|,1:2" "hc_derive_pids_binding|1|1:2," \
  "hc_derive_pids_binding|1|1:2,,3:4" "hc_derive_pids_binding|1|1:2:3" "hc_derive_pids_binding|1|:2" "hc_derive_pids_binding|1|1:" \
  "hc_derive_pids_binding|1|12" "hc_derive_pids_binding|1|a:2" "hc_derive_pids_binding|1|1:b" "hc_derive_pids_binding|1|1:0" \
  "hc_derive_timeout_scale_pct||0" "hc_derive_timeout_scale_pct|4|x" "hc_derive_timeout_scale_pct|0|0" \
  "hc_derive_scaled_timeout|x|100" "hc_derive_scaled_timeout|10|" "hc_derive_mem_floor_kb|x|1000" "hc_derive_mem_floor_kb|10|x" \
  "hc_derive_disk_floor_bytes|x|0" "hc_derive_disk_floor_bytes|100|" \
  "hc_derive_ceiling_kb|$d19" "hc_derive_reserve_cores|$d19" "hc_derive_thread_reserve|$d19|4" "hc_derive_thread_reserve|120000|$d19" \
  "hc_derive_pids_binding|$d19|max" "hc_derive_pids_binding|1|max|$d19" "hc_derive_pids_binding|1|$d19:2" \
  "hc_derive_pids_binding|1|1:$d19" "hc_derive_timeout_scale_pct|$d19|0" "hc_derive_timeout_scale_pct|4|$d19" \
  "hc_derive_scaled_timeout|$d19|100" "hc_derive_scaled_timeout|10|$d19" "hc_derive_mem_floor_kb|$d19|1000" \
  "hc_derive_mem_floor_kb|10|$d19" "hc_derive_disk_floor_bytes|$d19|0" "hc_derive_disk_floor_bytes|100|$d19"; do   # host-limit: test-fixture malformed derive arguments
  IFS='|'; set -f; set -- $dxc; set +f; unset IFS
  eq "r7 table derive refuses: $dxc -> rc 2" "$(dx "$@")" "rc=2 out="
done
for dxc in "1|1|1|1|unlimited" "1|1|1|1|unlimited|0|1|max|bad" "x|1|1|1|unlimited|0" "1|x|1|1|unlimited|0" "1|1|x|1|unlimited|0" \
  "1|1|1|x|unlimited|0" "1|1|1|1|unlimited|x" "1|1|1|1|unlimited|0|x" "0|1|1|1|unlimited|0" "1|1|0|1|unlimited|0" \
  "1|1|1|0|unlimited|0" "1|1|1|1|unlimited|0|0" "1|1|1|1|12x|0" "1|1|1|1|unlimited|0|1|1:2:3" \
  "$d19|1|1|1|unlimited|0" "1|$d19|1|1|unlimited|0" "1|1|$d19|1|unlimited|0" "1|1|1|$d19|unlimited|0" \
  "1|1|1|1|$d19|0" "1|1|1|1|unlimited|$d19" "1|1|1|1|unlimited|0|$d19"; do   # host-limit: test-fixture malformed hc_derive_jobs arguments
  IFS='|'; set -f; set -- $dxc; set +f; unset IFS
  eq "r7 table hc_derive_jobs refuses: $dxc -> rc 2" "$(dx hc_derive_jobs "$@")" "rc=2 out="
done
eq "r7 table ceiling: leading zeros are decimal (0100 -> 60)" "$(dx hc_derive_ceiling_kb 0100)" "rc=0 out=60"
eq "r7 table reserve cores: 7 -> 1 (floor 1), 17 -> 2" "$(dx hc_derive_reserve_cores 7) $(dx hc_derive_reserve_cores 17)" "rc=0 out=1 rc=0 out=2"
eq "r7 table thread reserve: unlimited, 100 cores -> 6400" "$(dx hc_derive_thread_reserve unlimited 100)" "rc=0 out=6400"  # host-limit: test-fixture 100 cores
eq "r7 table thread reserve: limit 1000 -> half-limit cap 500" "$(dx hc_derive_thread_reserve 1000)" "rc=0 out=500"  # host-limit: test-fixture small limit
eq "r7 table pids binding: max -> max" "$(dx hc_derive_pids_binding 1 max)" "rc=0 out=max"
eq "r7 table pids binding: one level 5000:6000, 1 core -> reserve 1024" "$(dx hc_derive_pids_binding 1 5000:6000)" "rc=0 out=5000 6000 1024"  # host-limit: test-fixture one pids level
eq "r7 table pids binding: the raise wins over a smaller reserve" "$(dx hc_derive_pids_binding 1 5000:6000 2000)" "rc=0 out=5000 6000 2000"  # host-limit: test-fixture raise
eq "r7 table jobs: 1 core -> the CPU bound falls back to 1 job" "$(dx hc_derive_jobs 1 8388608 8388608 1024 unlimited 0)" "rc=0 out=1"  # host-limit: test-fixture 8 GiB host, 1 MiB per job
eq "r7 table jobs: not even one job fits the memory ceiling -> 1, rc 3" "$(dx hc_derive_jobs 4 1048576 1048576 8388608 unlimited 0)" "rc=3 out=1"  # host-limit: test-fixture 8 GiB per job on a 1 GiB host
eq "r7 table scaled timeout: base saturates at 10^15" "$(dx hc_derive_scaled_timeout 9999999999999999 100)" "rc=0 out=1000000000000000"  # host-limit: constant int64 saturation
eq "r7 table mem floor: need above the ceiling -> the ceiling, rc 3" "$(dx hc_derive_mem_floor_kb 700 1000)" "rc=3 out=600"
eq "r7 table mem floor: need within the ceiling -> the need" "$(dx hc_derive_mem_floor_kb 0500 1000)" "rc=0 out=500"
# int64 overflow: an 18-digit input never wraps to a small or negative number
eq "overflow: timeout scale with an 18-digit load saturates at x10" "$(hc_derive_timeout_scale_pct 1 999999999999999999)" 1000
eq "overflow: thread reserve with an 18-digit core count stays the half-limit cap" "$(hc_derive_thread_reserve 15000 999999999999999999)" 7500
r=$(hc_derive_thread_reserve unlimited 999999999999999999); ge "overflow: unlimited thread reserve with 18-digit cores is not wrapped" "${r:-0}" 1024   # host-limit: test-fixture assertion default that makes a missing measurement fail the check
eq "overflow: unlimited thread reserve saturates (cores clamped at 10^15)" "$r" 64000000000000000
# ---- review r7 (N2, N6, N9): caller IFS, exact fallback values, HELIX_JOBS=0, the live wrappers' measured inputs ------
# Every wrapper and measurement is driven through stubbed measurements (function stubs of nproc, _hc_cg_live,
# _hc_meminfo and the hc_measure_* helpers), so each expected value is EXACT, never a range (reviewer mutants RH-5, RH-6,
# RH-17, RH-18 survived range checks). The same probe runs under bash AND dash, with the caller's IFS set to newline+tab,
# to empty and to `0` (a digit): the library must split its own fields with the default IFS whatever the caller uses.
sb_r7="$(mktemp -d)"; [ -n "$sb_r7" ] && [ -d "$sb_r7" ] || { echo "FAIL: no sandbox"; exit 1; }
r7stubs='nproc() { echo 16; }
_hc_cg_live() { case $1 in cpu) echo "- - 4 -" ;; memory) echo "2097152 1048576 - -" ;; pids) echo "- - - 3000:4096,9000:40000" ;; esac; }
_hc_meminfo() { case $1 in MemTotal) echo 33554432 ;; MemAvailable) echo 30000000 ;; esac; }
hc_measure_nproc_limit() { echo 120000; }
hc_measure_threads_used() { echo 9000; }
hc_measure_load_x100() { echo 800; }'   # host-limit: test-fixture simulated host measurements of the r7 exact-value probe
r7probe='. "$1"; eval "$2"; case $3 in nltab) IFS=$(printf "\n\tx"); IFS=${IFS%x} ;; empty) IFS="" ;; zero) IFS=0 ;; default) ;; esac
printf "%s|" "$(hc_measure_cores)" "$(hc_measure_mem_total_kb)" "$(hc_measure_mem_avail_kb)" "$(hc_measure_pids_headroom)" \
  "$(hc_derive_pids_binding 4 3000:4096,9000:40000)" "$(hc_derive_timeout_scale_pct 2 50)" "$(hc_derive_ceiling_kb 1000)" \
  "$(hc_timeout_scale_pct)" "$(hc_timeout 10)" "$(hc_jobs 262144 1)" "$(hc_derive_scaled_timeout 10 150)" \
  "$(hc_derive_disk_floor_bytes 1000000000000 0)" "$(hc_derive_reserve_cores 16)" "$(hc_derive_thread_reserve 120000 4)"'
r7want="4|2097152|1048576|3000:4096,9000:40000|3000 4096 1024|200|600|200|20|3|15|50000000000|2|6000|"   # host-limit: test-fixture expected values of the r7 probe
for r7sh in bash dash; do
  for r7ifs in default nltab empty zero; do
    r7got=$("$r7sh" -c "$r7probe" _ "$lib" "$r7stubs" "$r7ifs" 2>/dev/null)
    eq "r7 N2 $r7sh caller IFS=$r7ifs: measures, derives and wrappers split with the default IFS" "$r7got" "$r7want"
  done
done
# the caller's IFS is unchanged after the calls (the library sets it only inside its own subshells)
r7ifs_after=$(bash -c '. "$1"; eval "$2"; IFS=0; hc_measure_cores >/dev/null; hc_jobs 262144 >/dev/null; printf "%s" "$IFS"' _ "$lib" "$r7stubs")
eq "r7 N2 caller IFS untouched by the library" "$r7ifs_after" 0
# hc_cg_walk is public: a direct caller with a non-default IFS must still get cpu.max split into quota and period
# (R7-H14), and the one-line helper _hc_pct (no subshell of its own) quotes its result (R7-H6: IFS=0 split "500" to "5")
mkdir -p "$sb_r7/cgw"; printf '200000 100000\n' > "$sb_r7/cgw/cpu.max"   # host-limit: test-fixture cpu.max of 2 CPUs
for r7sh in bash dash; do
  for r7ifs in nltab empty zero; do
    r7got=$("$r7sh" -c '. "$1"; case $3 in nltab) IFS=$(printf "\n\tx"); IFS=${IFS%x} ;; empty) IFS="" ;; zero) IFS=0 ;; esac
printf "%s|%s" "$(hc_cg_walk "$2" / cpu)" "$(_hc_pct 1000 50)"' _ "$lib" "$sb_r7/cgw" "$r7ifs" 2>/dev/null)
    eq "r7 N2 $r7sh caller IFS=$r7ifs: direct hc_cg_walk splits cpu.max, _hc_pct quoted" "$r7got" "- - 2 -|500"
  done
done
# review dynlim_r3 F5: _hc_pct really is overflow-free (the comment claims it): an 18-digit input gives the exact 60%
eq "dynlim_r3 F5 _hc_pct 60% of an 18-digit value is exact (no x*pct overflow)" "$(_hc_pct 999999999999999999 60)" 599999999999999999   # host-limit: test-fixture 18-digit input at the int64 edge
# RH-5 / N9: cores unmeasurable -> scale exactly 100 (the reference budget, never longer or shorter) AND a stderr notice
r7f=$(bash -c '. "$1"; eval "$2"; hc_measure_cores() { return 2; }; hc_timeout_scale_pct 2>"$3"; printf "rc=%s" "$?"' _ "$lib" "$r7stubs" "$sb_r7/n1")
eq "r7 RH-5 scale with cores unmeasurable is exactly 100, rc 0" "$(printf '%s' "$r7f" | tr '\n' ' ')" "100 rc=0"
grep -q '^host_capacity: NOTICE hc_timeout_scale_pct: core count unmeasurable' "$sb_r7/n1" && ok || bad "r7 N9 scale fallback without a notice: $(cat "$sb_r7/n1")"
# RH-18 / N9: the measured load is used (cores 4, load 8.00 -> 200); load unmeasurable -> load 0 and a notice
eq "r7 RH-18 scale uses the measured load (cores 4, load 800 -> 200)" "$(bash -c '. "$1"; eval "$2"; hc_measure_cores() { echo 4; }; hc_timeout_scale_pct' _ "$lib" "$r7stubs" 2>/dev/null)" 200
r7f=$(bash -c '. "$1"; eval "$2"; hc_measure_cores() { echo 2; }; hc_measure_load_x100() { return 2; }; hc_timeout_scale_pct 2>"$3"' _ "$lib" "$r7stubs" "$sb_r7/n2")
eq "r7 RH-18 load unmeasurable -> load 0 (cores 2 -> 200)" "$r7f" 200
grep -q '^host_capacity: NOTICE hc_timeout_scale_pct: load unmeasurable' "$sb_r7/n2" && ok || bad "r7 N9 load fallback without a notice: $(cat "$sb_r7/n2")"
eq "r7 no notice when nothing falls back" "$(bash -c '. "$1"; eval "$2"; hc_timeout_scale_pct; hc_jobs 262144' _ "$lib" "$r7stubs" 2>&1 >/dev/null)" ""
# RH-6 / N9: any one capacity measurement unmeasurable -> exactly 1 job, rc 0, and a notice naming the input
for r7m in hc_measure_cores hc_measure_mem_avail_kb hc_measure_mem_total_kb hc_measure_nproc_limit hc_measure_threads_used hc_measure_pids_headroom; do
  r7f=$(bash -c '. "$1"; eval "$2"; eval "$3() { return 2; }"; HELIX_JOBS=6 hc_jobs 262144 2>"$4"; printf "rc=%s" "$?"' _ "$lib" "$r7stubs" "$r7m" "$sb_r7/n3")  # host-limit: test-fixture override value ignored on an unmeasurable host
  case $r7m in hc_measure_mem_*) r7w="rc=2"; r7n="memory unmeasurable" ;; *) r7w="1 rc=0"; r7n="capacity unmeasurable" ;; esac   # review r3 G: unmeasurable memory refuses
  eq "r7 RH-6 $r7m unmeasurable -> ${r7w# } (override not applied)" "$(printf '%s' "$r7f" | tr '\n' ' ')" "$r7w"
  grep -q "^host_capacity: NOTICE hc_jobs: $r7n" "$sb_r7/n3" && ok || bad "r7 N9 jobs fallback without a notice ($r7m): $(cat "$sb_r7/n3")"  # host-limit: test-fixture scanner false positive (the digit of the variable name sb_r7 is not a limit)
done
# RH-17: HELIX_JOBS below 1 or not a decimal is ignored (the derived 3 is used, never 0 = unlimited for xargs -P);
# decimals with leading zeros are decimal; the override is capped by the memory bound (4 jobs of 256 MiB); 1 is the
# smallest override used (sweep r7: a floor of 2 survived, no case set HELIX_JOBS=1)
for r7c in "0:3" "00:3" "abc:3" ":3" "-2:3" "1:1" "01:1" "2:2" "0002:2" "007:4" "4:4" "19:4" "1234567890123456789:3"; do  # host-limit: test-fixture override values and their expected job counts
  r7v=${r7c%%:*}; r7w=${r7c##*:}
  eq "r7 RH-17 HELIX_JOBS='$r7v' -> $r7w" "$(bash -c '. "$1"; eval "$2"; HELIX_JOBS=$3 hc_jobs 262144' _ "$lib" "$r7stubs" "$r7v" 2>/dev/null)" "$r7w"  # host-limit: test-fixture scanner false positive ($3 and $r7v are variables, not limits)
done
# HELIX_TIMEOUT_SCALE: an override is used only when it is a decimal >= 100 (leading zeros stripped), capped at 1000;
# anything else leaves the derived scale (cores 2, load 0 -> 200)
for r7c in "50:200" "099:200" "0100:100" "100:100" "300:300" "5000:1000" "abc:200" ":200" "1000000000000000000:200"; do  # host-limit: test-fixture override values and their expected scales
  r7v=${r7c%%:*}; r7w=${r7c##*:}
  eq "r7 HELIX_TIMEOUT_SCALE='$r7v' -> $r7w" "$(bash -c '. "$1"; eval "$2"; hc_measure_cores() { echo 2; }; hc_measure_load_x100() { echo 0; }; HELIX_TIMEOUT_SCALE=$3 hc_timeout_scale_pct' _ "$lib" "$r7stubs" "$r7v" 2>/dev/null)" "$r7w"  # host-limit: test-fixture scanner false positive ($3 is a positional parameter, not a limit)
done
# review r7 table: the override and fallback paths of the live wrappers exit 0 with the exact value (sweep r7: an
# override path returning 3 survived, because the tests above read only stdout)
for mxsh in bash dash; do
  eq "r7 table $mxsh scale override 300 -> rc 0" "$(mx "$mxsh" 'HELIX_TIMEOUT_SCALE=300 hc_timeout_scale_pct')" "rc=0 out=300"  # host-limit: test-fixture override value
  eq "r7 table $mxsh scale derived (cores 2, load 0) -> rc 0" "$(mx "$mxsh" 'hc_measure_cores() { echo 2; }; hc_measure_load_x100() { echo 0; }; hc_timeout_scale_pct')" "rc=0 out=200"  # host-limit: test-fixture simulated cores and load
  eq "r7 table $mxsh scale fallback (cores unmeasurable) -> 100, rc 0" "$(mx "$mxsh" 'hc_measure_cores() { return 2; }; hc_timeout_scale_pct')" "rc=0 out=100"
  eq "r7 table $mxsh jobs override 2 -> rc 0" "$(mx "$mxsh" "$r7stubs
HELIX_JOBS=2 hc_jobs 262144")" "rc=0 out=2"  # host-limit: test-fixture override value
  eq "r7 table $mxsh jobs fallback (cores unmeasurable) -> 1, rc 0" "$(mx "$mxsh" 'hc_measure_cores() { return 2; }; hc_jobs 262144')" "rc=0 out=1"  # host-limit: test-fixture per-job memory
done
# control needle: the live measurements see a real host (positive) and are plausible
lc=$(hc_measure_cores); ge "live cores" "${lc:-0}" 1   # host-limit: test-fixture assertion default that makes a missing measurement fail the check
lt=$(hc_measure_mem_total_kb); ge "live MemTotal >= 256 MiB" "${lt:-0}" 262144   # host-limit: test-fixture assertion default that makes a missing measurement fail the check
la=$(hc_measure_mem_avail_kb); le "live avail <= total" "${la:-999999999999}" "${lt:-0}"   # host-limit: test-fixture assertion default that makes a missing measurement fail the check
ll=$(hc_measure_nproc_limit); [ -n "$ll" ] && ok || bad "live nproc limit unreadable"
lu=$(hc_measure_threads_used); ge "live threads >= 1" "${lu:-0}" 1   # host-limit: test-fixture assertion default that makes a missing measurement fail the check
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
# review r5: the same live oracle for memory and cpu, read by the independent python oracle (direct read of THIS process's
# chain + /proc/meminfo). The limit and cpu fields are stable during a run; free moves with memory.current, so it is
# bounded (0 <= free <= limit), not pinned. On a host whose chain has a limit below MemTotal (the 2026-12-15 host: the
# session scope's memory.high), a walk keeping the OUTERMOST level (RV5-1) or a total ignoring the cgroup (RV5-11) fails.
if command -v python3 >/dev/null 2>&1 && lo=$(python3 "$oracle" live 2>/dev/null); then
  set -- $lo; olim=$1; ocpu=$2; ototal=$3
  lw=$(_hc_cg_live); set -- $lw; wlim=$1; wfree=$2; wcpu=$3
  eq "live: memory limit equals the direct read of the chain ($olim)" "$wlim" "$olim"
  eq "live: cpu equals the direct read of the chain ($ocpu)" "$wcpu" "$ocpu"
  if [ "$olim" = max ]; then xt=$ototal; else xt=$(_hc_min "$ototal" "$olim"); fi
  eq "live: hc_measure_mem_total_kb = min(MemTotal, chain limit)" "$lt" "$xt"
  if [ "$ocpu" = max ]; then xc=$(nproc); else xc=$(_hc_min "$(nproc)" "$ocpu"); fi
  eq "live: hc_measure_cores = min(nproc, chain cpu)" "$lc" "$xc"
  if [ "$wlim" != max ]; then ge "live: free >= 0" "$wfree" 0; le "live: free <= limit" "$wfree" "$wlim"; fi
else
  bad "live memory/cpu oracle unavailable (python3 missing or the chain unmeasurable)"
fi
lb=$(hc_derive_pids_binding "${lc:-1}" "${lp:-x}"); case "$lb" in max|[0-9]*" "[0-9]*" "[0-9]*) ok ;; *) bad "live pids binding '$lb'" ;; esac   # host-limit: test-fixture assertion default that makes a missing measurement fail the check
lj=$(hc_jobs $GIB_KB); ge "live jobs >= 1" "$lj" 1; le "live jobs <= cores" "$lj" "${lc:-0}"   # host-limit: test-fixture assertion default that makes a missing measurement fail the check
lto=$(hc_timeout 10); ge "live scaled timeout >= base" "$lto" 10

# ---- review r8 F2: the REAL measuring commands on controlled REAL inputs (no function stub of the command) -----------
# The r7 table stubs ps/awk/df by name, so the ARGUMENTS of the measurement never ran (mutants: load x10 instead of x100,
# `ps -L` -> `ps`, `df --output=avail` -> `size` all survived). Here the real command runs and the VALUE is asserted.
r8d=$(mktemp -d) && [ -d "$r8d" ] || { bad "r8: no sandbox"; r8d=''; }
if [ -n "$r8d" ]; then
  # load: the real awk on /proc/loadavg-shaped fixtures. 0.29 is the float trap (0.29*100 = 28.999999999999996).
  for r8c in "3.47:347" "0.29:29" "12.30:1230" "0.00:0" "0.05:5" "100.99:10099"; do
    printf '%s 2.00 1.00 1/2 3\n' "${r8c%%:*}" > "$r8d/la"
    eq "r8 load: loadavg ${r8c%%:*} -> ${r8c##*:} (real awk)" "$(hc_measure_load_x100 "$r8d/la")" "${r8c##*:}"
  done
  printf 'abc 1 2\n' > "$r8d/la"; hc_measure_load_x100 "$r8d/la" >/dev/null 2>&1; eq "r8 load: non-numeric loadavg -> rc 2" "$?" 2
  hc_measure_load_x100 "$r8d/absent" >/dev/null 2>&1; eq "r8 load: missing file -> rc 2" "$?" 2
  # the live /proc/loadavg value lies between two direct reads (control: the default path is the real file)
  if command -v python3 >/dev/null 2>&1; then
    lb=$(python3 -c 'print(int(float(open("/proc/loadavg").read().split()[0])*100+0.5))'); ll=$(hc_measure_load_x100)
    la2=$(python3 -c 'print(int(float(open("/proc/loadavg").read().split()[0])*100+0.5))')  # host-limit: test-fixture reads the live load average for a bracket
    ge "r8 load: live value >= the read before (-3 for a tick)" "$ll" $((lb - 3)); le "r8 load: live value <= the read after (+3)" "$ll" $((la2 + 3))
  fi
  # meminfo: the real awk on a fixture; a key that is only a PREFIX of another must not match
  printf 'MemTotalX:      9 kB\nMemTotal:       1234 kB\nMemAvailableY:  8 kB\nMemAvailable:    567 kB\n' > "$r8d/mi"
  eq "r8 meminfo: MemTotal" "$(_hc_meminfo MemTotal "$r8d/mi")" 1234
  eq "r8 meminfo: MemAvailable" "$(_hc_meminfo MemAvailable "$r8d/mi")" 567
  eq "r8 meminfo: absent key -> nothing" "$(_hc_meminfo MemFree "$r8d/mi")" ""
  # nproc limit: a REAL process with a lowered soft RLIMIT_NPROC (soft != hard so column 3 vs 4 is told apart)
  if command -v prlimit >/dev/null 2>&1; then
    eq "r8 nproc limit: real prlimit soft 4000 / hard 5000 -> 4000 (the soft limit)" \
      "$(prlimit --nproc=4000:5000 bash -c '. "$1"; hc_measure_nproc_limit' _ "$lib" 2>/dev/null)" 4000  # host-limit: test-fixture a fixed prlimit soft/hard pair to be read back
  fi
  # cores: nproc under a real affinity mask of one / two CPUs (no cgroup cpu limit below it assumed: compared with the walk)
  if command -v taskset >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    r8cpus=$(python3 -c 'import os;print(" ".join(map(str,sorted(os.sched_getaffinity(0)))))'); set -- $r8cpus
    eq "r8 cores: taskset one CPU -> 1" "$(taskset -c "$1" bash -c '. "$1"; hc_measure_cores' _ "$lib" 2>/dev/null)" 1
    if [ $# -ge 2 ]; then
      r8w=$(_hc_cg_live cpu); set -- $r8w; r8x=2; [ "$3" = max ] || r8x=$(_hc_min 2 "$3")
      r8cpus2=$(python3 -c 'import os;a=sorted(os.sched_getaffinity(0));print("%d,%d"%(a[0],a[1]))')
      eq "r8 cores: taskset two CPUs -> min(2, cgroup cpu)" "$(taskset -c "$r8cpus2" bash -c '. "$1"; hc_measure_cores' _ "$lib" 2>/dev/null)" "$r8x"
    fi
  fi
  # threads (§12.12 census): a REAL process with 200 threads must raise the count by ~200 (a `ps` without -L counts
  # processes: +1). Other sessions add noise, so the bound is loose (>= 150) and retried.
  if command -v python3 >/dev/null 2>&1; then
    r8best=0; r8try=0
    while [ "$r8try" -lt 3 ] && [ "$r8best" -lt 150 ]; do
      r8try=$((r8try+1)); rm -f "${r8d:?}/ready"
      t0=$(hc_measure_threads_used)
      r8n=200   # host-limit: test-fixture the thread count the census must see
      r8hold=8  # host-limit: test-fixture how long the sleeping threads live
      python3 -c '
import sys, threading, time
ts = [threading.Thread(target=time.sleep, args=(float(sys.argv[3]),)) for _ in range(int(sys.argv[2]))]
[t.start() for t in ts]
open(sys.argv[1], "w").close()
[t.join() for t in ts]' "$r8d/ready" "$r8n" "$r8hold" &
      r8pid=$!; r8i=0
      while [ ! -e "$r8d/ready" ] && [ "$r8i" -lt 100 ]; do sleep 0.1; r8i=$((r8i+1)); done  # host-limit: test-fixture a short poll for a child's ready marker
      t1=$(hc_measure_threads_used); wait "$r8pid"
      r8dl=$((t1 - t0)); [ "$r8dl" -gt "$r8best" ] && r8best=$r8dl
    done
    ge "r8 threads: 200 real threads raise the census by >= 150 (best of $r8try, delta $r8best)" "$r8best" 150  # host-limit: test-fixture the floor of the expected census delta
    le "r8 threads: the census is a count of threads of this uid (sane upper bound, 4M)" "$(hc_measure_threads_used)" 4000000
  fi
  # disk: a REAL tmpfs path holding a 64 MiB file: free and total are told apart and match statvfs
  if command -v python3 >/dev/null 2>&1 && [ -d /dev/shm ] && [ -w /dev/shm ]; then
    r8s=$(mktemp -d /dev/shm/hc_r8.XXXXXX) && [ -d "$r8s" ] && {
      dd if=/dev/zero of="$r8s/blob" bs=1M count=64 2>/dev/null
      r8o=$(python3 -c 'import os,sys;s=os.statvfs(sys.argv[1]);print(s.f_bavail*s.f_frsize, s.f_blocks*s.f_frsize)' "$r8s"); set -- $r8o
      r8f=$(hc_measure_disk_free_bytes "$r8s"); r8t=$(hc_measure_disk_total_bytes "$r8s")
      eq "r8 disk: total equals statvfs f_blocks*f_frsize" "$r8t" "$2"
      ge "r8 disk: free within 8 MiB of statvfs f_bavail*f_frsize (low)" $((r8f + 8388608)) "$1"; le "r8 disk: free within 8 MiB of statvfs (high)" "$r8f" $(($1 + 8388608))
      ge "r8 disk: total - free >= 32 MiB (free is NOT the size column)" $((r8t - r8f)) 33554432
      rm -f "${r8s:?}/blob"; rmdir "${r8s:?}"
    }
  fi
  # census of the measuring commands: every external measuring command named in the library code is one of the covered
  # ones. A new command (getconf, lscpu, stat, free...) fails here until it gets a success-value test of its own.
  r8code=$(grep -v '^[[:space:]]*#' "$lib" | sed 's/[[:space:]]#.*$//')
  r8found=''
  for r8cmd in nproc awk sed head tail cat ps df id grep tr getconf lscpu stat free uname sysctl cut wc date uptime vmstat zzzfake_needle; do
    printf '%s\n' "$r8code" | grep -Eq "(^|[^A-Za-z0-9_./-])$r8cmd( |\$)" && r8found="$r8found $r8cmd"
  done
  eq "r8 census (control needle: awk found, zzzfake_needle not): measuring commands of the library" "$r8found" " nproc awk sed head tail cat ps df id grep tr"
  rm -f "${r8d:?}/la" "${r8d:?}/mi" "${r8d:?}/ready"; rmdir "${r8d:?}"
fi

# review r8 F9: an invalid override is announced, a valid or empty one is not
r8n=$(mktemp -d) || exit 2
for r8v in abc 0 -3 1.5; do
  ( HELIX_JOBS=$r8v hc_jobs 1000 >/dev/null 2>"$r8n/e" ); grep -q "^host_capacity: NOTICE hc_jobs: HELIX_JOBS='$r8v' is not a decimal >= 1" "$r8n/e" && ok || bad "r8 F9 invalid HELIX_JOBS=$r8v ignored without a notice: $(cat "$r8n/e")"  # host-limit: test-fixture override value set to provoke the invalid-override notice
done
for r8v in abc 50 99; do   # host-limit: test-fixture values below the documented minimum of 100
  ( HELIX_TIMEOUT_SCALE=$r8v hc_timeout_scale_pct >/dev/null 2>"$r8n/e" ); grep -q "^host_capacity: NOTICE hc_timeout_scale_pct: HELIX_TIMEOUT_SCALE='$r8v' is not a decimal >= 100" "$r8n/e" && ok || bad "r8 F9 invalid HELIX_TIMEOUT_SCALE=$r8v ignored without a notice: $(cat "$r8n/e")"  # host-limit: test-fixture override value set to provoke the invalid-override notice
done
( HELIX_JOBS=2 hc_jobs 1000 >/dev/null 2>"$r8n/e" ); eq "r8 F9 a valid HELIX_JOBS prints no notice" "$(grep -c 'HELIX_JOBS=' "$r8n/e")" 0  # host-limit: test-fixture override value set to provoke the invalid-override notice
( HELIX_JOBS= HELIX_TIMEOUT_SCALE= hc_jobs 1000 >/dev/null 2>"$r8n/e"; HELIX_TIMEOUT_SCALE= hc_timeout_scale_pct >/dev/null 2>>"$r8n/e" ); eq "r8 F9 an empty override is 'unset', no notice" "$(grep -c 'is not a decimal' "$r8n/e")" 0  # host-limit: test-fixture override value set to provoke the invalid-override notice
( HELIX_TIMEOUT_SCALE=200 hc_timeout_scale_pct >/dev/null 2>"$r8n/e" ); eq "r8 F9 a valid HELIX_TIMEOUT_SCALE prints no notice" "$(grep -c 'HELIX_TIMEOUT_SCALE=' "$r8n/e")" 0  # host-limit: test-fixture override value set to provoke the invalid-override notice
rm -f "${r8n:?}/e"; rmdir "${r8n:?}"

# ---- review dynlim_r1 F1/F10: the class "a degenerate limit-file value is never read as no limit", all four files ----
# For EACH of memory.max, memory.high, pids.max and cpu.max: an empty file (zero bytes and newline-only), a zero, `max`
# and a malformed value each have an exact expected result. Empty and malformed are refused (rc=2, never a measurement);
# zero is a REAL limit and binds; `max` is no limit. Reviewer mutants R31-R34 (empty read as no limit, zero ignored) die here.
fz() {   # fz <file> <bytes>: rewrite one limit file of the fixture level /a, then walk it
  printf '%s' "$2" > "$fi_root/a/$1"; fi_walk none /a
}
for fz_f in memory.max memory.high pids.max cpu.max; do
  fi_make
  eq "r1 F1 $fz_f empty (zero bytes) -> exit 2, never no-limit" "$(fz "$fz_f" '')" "rc=2 out="
  eq "r1 F1 $fz_f newline only -> exit 2" "$(fz "$fz_f" "
")" "rc=2 out="
  eq "r1 F1 $fz_f malformed -> exit 2" "$(fz "$fz_f" 'garbage')" "rc=2 out="
  eq "r1 F1 $fz_f negative -> exit 2" "$(fz "$fz_f" '-5')" "rc=2 out="
  eq "r1 F1 $fz_f whitespace only -> exit 2" "$(fz "$fz_f" '   ')" "rc=2 out="
done
fi_make; eq "r1 F1 memory.max = 0 is a real limit: limit 0, free 0" "$(fz memory.max 0)" "rc=0 out=0 0 2 90:100"
fi_make; eq "r1 F1 memory.high = 0 (memory.max 4 GiB) is a real limit: limit 0, free 0" "$(fz memory.high 0)" "rc=0 out=0 0 2 90:100"   # host-limit: test-fixture description text names the fixture size
fi_make; eq "r1 F1 memory.max = max, memory.high = max -> no memory limit" "$(fz memory.max max)" "rc=0 out=max max 2 90:100"
fi_make; eq "r1 F1 memory.high = max (memory.max 4 GiB) -> the memory.max limit binds" "$(fz memory.high max)" "$fi_full"   # host-limit: test-fixture description text names the fixture size
fi_make; eq "r1 F1 pids.max = 0 is a real limit: free 0" "$(fz pids.max 0)" "rc=0 out=$((4*GIB_KB)) $((3*GIB_KB)) 2 0:0"
fi_make; eq "r1 F1 pids.max = max -> no pids limit" "$(fz pids.max max)" "rc=0 out=$((4*GIB_KB)) $((3*GIB_KB)) 2 max"
fi_make; eq "r1 F1 cpu.max quota 0 is a real limit floored at 1 CPU" "$(fz cpu.max '0 100000')" "rc=0 out=$((4*GIB_KB)) $((3*GIB_KB)) 1 90:100"
fi_make; eq "r1 F1 cpu.max = 'max 100000' -> no cpu limit" "$(fz cpu.max 'max 100000')" "rc=0 out=$((4*GIB_KB)) $((3*GIB_KB)) max 90:100"
# F10: a `max` quota with a malformed rest is refused like any other malformed line
for fz_v in 'max' 'max junk' 'max 100000 extra' 'max 0' 'max -1' '100000' '200000 0' '200000 100000 extra' 'a b'; do
  fi_make; eq "r1 F10 cpu.max '$fz_v' -> exit 2" "$(fz cpu.max "$fz_v")" "rc=2 out="
done
# the same degenerate values on an ANCESTOR level: a deeper valid level must not hide a malformed ancestor
fi_make; mkdir -p "$fi_root/p/q"; printf 'max\n' > "$fi_root/p/q/memory.max"; printf '' > "$fi_root/p/memory.max"
eq "r1 F1 an empty memory.max on an ANCESTOR level is refused too" "$(fi_walk none /p/q)" "rc=2 out="
fi_make; mkdir -p "$fi_root/p/q"; printf '' > "$fi_root/p/q/pids.max"
eq "r1 F1 an empty pids.max on the deepest level is refused" "$(fi_walk none /p/q)" "rc=2 out="
# property: every selector refuses its own empty file and ignores the other controllers' degenerate files
for fz_sel in memory:memory.max memory:memory.high cpu:cpu.max pids:pids.max; do
  fi_make; printf '' > "$fi_root/a/${fz_sel#*:}"
  o=$(bash -c '. "$1"; o=$(hc_cg_walk "$2" /a "$3"); echo "rc=$? out=$o"' _ "$lib" "$fi_root" "${fz_sel%%:*}" 2>/dev/null)
  eq "r1 F1 selector ${fz_sel%%:*} refuses an empty ${fz_sel#*:}" "$o" "rc=2 out="
  fi_make; printf '' > "$fi_root/a/${fz_sel#*:}"
  for fz_other in memory cpu pids; do
    [ "$fz_other" = "${fz_sel%%:*}" ] && continue
    o=$(bash -c '. "$1"; o=$(hc_cg_walk "$2" /a "$3"); echo "rc=$?"' _ "$lib" "$fi_root" "$fz_other" 2>/dev/null)
    eq "r1 F1 selector $fz_other ignores an empty ${fz_sel#*:} of another controller" "$o" "rc=0"
  done
done
# ---- review dynlim_r1 F9: an unresolvable own cgroup path / a `..` namespace path is unmeasurable, never "no limit" ----
fi_make
eq "r1 F9 the process's own level directory is absent -> exit 2 (it used to print max max)" "$(fi_walk none /missing)" "rc=2 out="
eq "r1 F9 the own level is absent under an existing ancestor -> exit 2" "$(fi_walk none /a/missing)" "rc=2 out="
eq "r1 F9 a path ending in /.. -> exit 2" "$(fi_walk none /a/..)" "rc=2 out="
eq "r1 F9 a path with a /../ segment -> exit 2" "$(fi_walk none /a/../a)" "rc=2 out="
eq "r1 F9 a namespace path /../../outside -> exit 2" "$(fi_walk none /../../outside)" "rc=2 out="
eq "r1 F9 a bare .. path -> exit 2" "$(fi_walk none /..)" "rc=2 out="
eq "r1 F9 control: the existing own level still walks" "$(fi_walk none /a)" "$fi_full"
eq "r1 F9 a . segment is refused too (it would double-count the level)" "$(fi_walk none /a/.)" "rc=2 out="
eq "r1 F9 control: the root itself is still measurable" "$(fi_walk none /)" "rc=0 out=max max max max"
fi_pf="$cg/fi_proc"
printf '0::/missing\n' > "$fi_pf"; eq "r1 F9 _hc_cg_live_at: a v2 path absent under the root -> exit 2" "$(fi_live "$fi_pf" "$fi_root")" " rc=2"
printf '0::/../../outside\n' > "$fi_pf"; eq "r1 F9 _hc_cg_live_at: a 0::/../.. namespace line -> exit 2" "$(fi_live "$fi_pf" "$fi_root")" " rc=2"
# D22 (derived mutant): a path without a leading slash is concatenated onto the root WITHOUT a separator, so it can name an
# unrelated sibling directory that does exist; it must be refused, not walked
cp -a "${fi_root:?}/a" "${fi_root:?}a"; printf '1000\n' > "${fi_root:?}a/memory.max"   # a complete level, so only the path rule can refuse it
eq "r1 F9 a relative own path (no leading slash) is refused even when root+path names a real sibling directory" "$(fi_walk none a)" "rc=2 out="
rm -rf "${fi_root:?}a"
printf '0::/a\n' > "$fi_pf"; eq "r1 F9 _hc_cg_live_at: control, an existing path walks" "$(fi_live "$fi_pf" "$fi_root")" "${fi_full#rc=0 out=} rc=0"
fz_n=$(fi_walk none /missing 2>&1 >/dev/null | head -c 0; bash -c '. "$1"; hc_cg_walk "$2" /missing 2>&1 >/dev/null' _ "$lib" "$fi_root")
case $fz_n in *"host_capacity: NOTICE"*"/missing"*) ok ;; *) bad "r1 F9 the refusal carries advice naming the path: '$fz_n'" ;; esac
# ---- review dynlim_r1 F3: the §12.6 60% boundary of hc_derive_mem_floor_kb, exact on both sides (R27, R35, R36) ----
fb() { o=$(hc_derive_mem_floor_kb "$1" "$2"); echo "$o rc=$?"; }   # fb <need> <total>: "<value> rc=<exit>"
eq "r1 F3 total 1000000 (ceiling 600000): need ceiling-1 passes unchanged" "$(fb 599999 1000000)" "599999 rc=0"   # host-limit: test-fixture §12.6 boundary values
eq "r1 F3 total 1000000: need == ceiling passes (equality is NOT over the ceiling)" "$(fb 600000 1000000)" "600000 rc=0"   # host-limit: test-fixture §12.6 boundary values
eq "r1 F3 total 1000000: need ceiling+1 KiB is capped at the ceiling, exit 3" "$(fb 600001 1000000)" "600000 rc=3"   # host-limit: test-fixture §12.6 boundary values
eq "r1 F3 total 1000000: need 62% (ceiling + 3%) is capped, exit 3" "$(fb 620000 1000000)" "600000 rc=3"   # host-limit: test-fixture §12.6 boundary values
eq "r1 F3 total 1000000: need 65% is capped, exit 3" "$(fb 650000 1000000)" "600000 rc=3"   # host-limit: test-fixture §12.6 boundary values
eq "r1 F3 total 1000000: need 66% (ceiling + 10%) is capped, exit 3" "$(fb 660000 1000000)" "600000 rc=3"   # host-limit: test-fixture §12.6 boundary values
eq "r1 F3 total 1000000: need 66% + 1 KiB is capped, exit 3" "$(fb 660001 1000000)" "600000 rc=3"   # host-limit: test-fixture §12.6 boundary values
eq "r1 F3 total 1000000: need == total is capped, exit 3" "$(fb 1000000 1000000)" "600000 rc=3"   # host-limit: test-fixture §12.6 boundary values
eq "r1 F3 total 1000000: need 0 passes" "$(fb 0 1000000)" "0 rc=0"   # host-limit: test-fixture §12.6 boundary values
# the same three-point boundary at several totals, including the ones that straddle 32 GiB (the old property loop never drew them)
for fb_t in 1 99 100 101 1000001 1666666 1666667 1666668 $((4*GIB_KB)) $((32*GIB_KB*100/60)) $((32*GIB_KB*100/60 + 1)) $((32*GIB_KB*100/60 - 1)) $((1024*GIB_KB)); do   # host-limit: test-fixture synthetic totals
  fb_c=$(hc_derive_ceiling_kb "$fb_t")
  le "r1 F3 total $fb_t: the ceiling is at most 60%" $((fb_c*100)) $((fb_t*60))
  ge "r1 F3 total $fb_t: the ceiling is within one KiB of 60%" $((fb_c*100 + 100)) $((fb_t*60))
  [ "$fb_c" -ge 1 ] && eq "r1 F3 total $fb_t: need ceiling-1 passes" "$(fb $((fb_c-1)) "$fb_t")" "$((fb_c-1)) rc=0"
  eq "r1 F3 total $fb_t: need == ceiling passes" "$(fb "$fb_c" "$fb_t")" "$fb_c rc=0"
  eq "r1 F3 total $fb_t: need ceiling+1 is capped" "$(fb $((fb_c+1)) "$fb_t")" "$fb_c rc=3"
  eq "r1 F3 total $fb_t: need ceiling+10% is capped (or +1 for a tiny ceiling)" "$(fb $((fb_c + fb_c/10 + 1)) "$fb_t")" "$fb_c rc=3"
done
echo "host_capacity: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
