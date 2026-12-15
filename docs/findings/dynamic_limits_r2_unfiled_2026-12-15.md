# Dynamic host limits, review r2 — owed items not yet filed (UNFILED - owed), 2026-12-15

| Field | Value |
| --- | --- |
| Revision | 1 |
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
| 3 | `codegraph_safe.sh` preflight: the `cgroup pids budget unreadable` branch cannot be reached by a fixture, because the memory measurement walks the same chain first and already fails closed (`PREFLIGHT FAIL memory`, return 1) on a malformed pids file. U76 case 3 therefore proves fail-closed through the memory path, not through this branch. Defence-in-depth only; a split measurement would make it testable. | test-instrumentation | U76 r3 output, 2026-12-15 |
