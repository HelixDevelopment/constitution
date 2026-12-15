# Dynamic host limits, review r2 — owed items not yet filed (UNFILED - owed), 2026-12-15

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Status | UNFILED - owed (no tracker row yet; file each when the id allocator is available on this vehicle) |

Found while fixing the NO-GO review r2 of `vehicle/dynamic-limits` (§11.4.302: recorded, not dropped). Review r2's
own pre-existing item P-1 (`CG_SAFE_MIN_THREAD_HEADROOM` could lower the thread headroom to 0) was FIXED in the same
change (raise-only; test U77, mutant H14) and is not listed here.

| # | Item | Class | Evidence |
| --- | --- | --- | --- |
| 1 | `HELIX_HOST_RESERVE_CORES` was documented as a consumer override in the header of `scripts/lib/host_capacity.sh`, but no code reads it (`grep -rn HELIX_HOST_RESERVE_CORES` finds only the header and the companion doc). The header now says NOT IMPLEMENTED. Implement it (scarcer-only: may only RAISE the reserve) or drop it. | process-doc / missing override | grep result, 2026-12-15 |
| 2 | cgroup v1 and hybrid hosts are not read by `hc_cg_walk`: the v1 memory, cpu and pids limits are ignored and only host-wide values bind. Stated in `docs/host_limits/README.md` (review r2 P-2). Supporting v1 is owed. | host-safety, honest boundary | review r2 P-2 |
| 3 | FIXED in review round 4 (review r3 CM4), kept here for the record. Was: the `codegraph_safe.sh` preflight branch `cgroup pids budget unreadable` could not be reached by a fixture, because the memory measurement walked the same chain first and failed closed on a malformed pids file. Each cgroup measurement now walks only its own controller (`hc_cg_walk ... memory\|cpu\|pids`); U76 case 3 asserts `PREFLIGHT FAIL threads: cgroup pids budget unreadable` and mutant H17 (branch emptied) is killed. Side effect, deliberate: an unreadable core count is now its own `PREFLIGHT FAIL threads: core count unreadable` (U80, mutant H20) instead of a fallback. | test-instrumentation (fixed) | `docs/host_limits/evidence/r4_2026-12-15/` |
| 4 | Single-level cgroup reader (inventory of review round 4): `scripts/fastcycle/host/host_report.py` `_read_cpu_stat_path()` defaults to `/sys/fs/cgroup/cpu.stat`, the ROOT of the hierarchy. The root has no `cpu.max`, so its `nr_throttled` stays 0 whatever the process's own scope does; `measure_cpu_throttle_telemetry` can therefore report no throttling while the scope or an ancestor slice is throttled — a §11.4.225 / §11.4.201(6) false null. Owed: read `cpu.stat` of the process's own cgroup (`/proc/self/cgroup`, `0::` line) and of every ancestor with a `cpu.max`, report the level with the most throttled periods, and control-needle the zero. | host-safety / measurement | `host_report.py` lines 1218-1229, read 2026-12-15 |
| 5 | Single-level cgroup reader: `scripts/hooks/test_label_sync_hooks.sh` section 8 helper `throttled()` reads `nr_throttled` of the test's OWN cgroup only. Throttling imposed by an ancestor slice's `cpu.max` (the case of an agent `app.slice`) does not raise the leaf's counter, so the load-aware latency bound can stay strict on a throttled host (a false FAIL, not a false PASS: the bound only relaxes when throttling is seen). Owed: sum or max `nr_throttled` over the chain. | test-instrumentation | `test_label_sync_hooks.sh` lines 349-350, read 2026-12-15 |

Readers checked and NOT single-level (inventory of review round 4, 2026-12-15): `scripts/lib/host_capacity.sh` (every
controller walks the chain), `scripts/fastcycle/precheck_pack_run.py` `_cgroup_mem_limit_kb` and
`scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh` (both walk the chain). Other hits of `/sys/fs/cgroup`
in the tree read no limit (paths in prose, fixtures of the walk tests).
