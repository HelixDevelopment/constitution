# Dynamic host limits, review r2 — owed items not yet filed (UNFILED - owed), 2026-12-15

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Status | UNFILED - owed (no tracker row yet; file each when the id allocator is available on this vehicle) |

Found while fixing the NO-GO review r2 of `vehicle/dynamic-limits` (§11.4.302: recorded, not dropped). Review r2's
own pre-existing item P-1 (`CG_SAFE_MIN_THREAD_HEADROOM` could lower the thread headroom to 0) was FIXED in the same
change (raise-only; test U77, mutant H14) and is not listed here.

| # | Item | Class | Evidence |
| --- | --- | --- | --- |
| 1 | FIXED in review round 6 (dropped), kept here for the record. Was: `HELIX_HOST_RESERVE_CORES` was documented as a consumer override in the header of `scripts/lib/host_capacity.sh` and in `docs/scripts/host_capacity.md`, but no code read it. Both now say the core reserve has no override (always derived); `git grep HELIX_HOST_RESERVE_CORES` finds only this record and the header sentence that says it was dropped. | process-doc (fixed) | `git grep`, 2026-12-15 |
| 2 | cgroup v1 and hybrid hosts are not read by `hc_cg_walk`: the v1 memory, cpu and pids limits are ignored and only host-wide values bind. Stated in `docs/host_limits/README.md` (review r2 P-2). Supporting v1 is owed. | host-safety, honest boundary | review r2 P-2 |
| 3 | FIXED in review round 4 (review r3 CM4), kept here for the record. Was: the `codegraph_safe.sh` preflight branch `cgroup pids budget unreadable` could not be reached by a fixture, because the memory measurement walked the same chain first and failed closed on a malformed pids file. Each cgroup measurement now walks only its own controller (`hc_cg_walk ... memory\|cpu\|pids`); U76 case 3 asserts `PREFLIGHT FAIL threads: cgroup pids budget unreadable` and mutant H17 (branch emptied) is killed. Side effect, deliberate: an unreadable core count is now its own `PREFLIGHT FAIL threads: core count unreadable` (U80, mutant H20) instead of a fallback. | test-instrumentation (fixed) | `docs/host_limits/evidence/r4_2026-12-15/` |
| 4 | Single-level cgroup reader (inventory of review round 4): `scripts/fastcycle/host/host_report.py` `_read_cpu_stat_path()` defaults to `/sys/fs/cgroup/cpu.stat`, the ROOT of the hierarchy. The root has no `cpu.max`, so its `nr_throttled` stays 0 whatever the process's own scope does; `measure_cpu_throttle_telemetry` can therefore report no throttling while the scope or an ancestor slice is throttled — a §11.4.225 / §11.4.201(6) false null. Owed: read `cpu.stat` of the process's own cgroup (`/proc/self/cgroup`, `0::` line) and of every ancestor with a `cpu.max`, report the level with the most throttled periods, and control-needle the zero. | host-safety / measurement | `host_report.py` lines 1218-1229, read 2026-12-15 |
| 5 | Single-level cgroup reader: `scripts/hooks/test_label_sync_hooks.sh` section 8 helper `throttled()` reads `nr_throttled` of the test's OWN cgroup only. Throttling imposed by an ancestor slice's `cpu.max` (the case of an agent `app.slice`) does not raise the leaf's counter, so the load-aware latency bound can stay strict on a throttled host (a false FAIL, not a false PASS: the bound only relaxes when throttling is seen). Owed: sum or max `nr_throttled` over the chain. | test-instrumentation | `test_label_sync_hooks.sh` lines 349-350, read 2026-12-15 |
| 6 | Scanner false null (found in review round 6 while comparing the round-5 and round-6 scanners on the whole tree): a kind keyword glued to a string escape is not matched, because the keyword pattern needs a word boundary and `\n` + `sleep` has none. `tests/release/test_tag_and_release.sh` line 561 writes a wrapper with `printf '#!/bin/sh\nsleep 1.43; ...'`: neither scanner reports that `sleep 1.43`; both report only the copy in the trailing comment (round 5 labelled it `code`, round 6 correctly labels it `comment`, review r6 S-5). Owed: let a kind keyword also start after a backslash escape inside a string, with a positive and a negative needle, then regenerate the baseline. | measurement (scanner false null) | `scan_lines` on that file, 2026-12-15 |

Readers checked and NOT single-level (inventory of review round 4, 2026-12-15): `scripts/lib/host_capacity.sh` (every
controller walks the chain), `scripts/fastcycle/review/lib/precheck_pack_run.py` `_cgroup_mem_limit_kb` (walks the
chain for `memory.max` and `memory.high`) and `scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh` (sums the
`pids.events` / `memory.events` counters of its cgroup and every ancestor; it reads events, not limits).
(Review r6 corrected the path of the precheck file: an earlier revision named `scripts/fastcycle/precheck_pack_run.py`,
which does not exist.) Other hits of `/sys/fs/cgroup`
in the tree read no limit (paths in prose, fixtures of the walk tests).
