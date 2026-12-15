# `scripts/lib/host_capacity.sh` — measure host capacity and derive host-dependent limits

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15 |
| Status | active |

Companion document (§11.4.18) for the capacity library. Operator mandate of 2026-12-09: a host that runs this
constitution may be much weaker (2 cores, 4 GiB) or much stronger (128 cores, 1 TiB) than the host a number was
tuned on, so every host-dependent limit is derived from capacity measured at run time (§12.11, §11.4.6), never above
the §12.6 60%-of-RAM ceiling and never into the §12.12 thread reserve.

## How to use it

```sh
. scripts/lib/host_capacity.sh
jobs="$(hc_jobs 2097152 4)"        # parallel jobs for 2 GiB and 4 threads per job
t="$(hc_timeout 30)"               # a 30 s budget tuned on the 4-core reference host, scaled to this host
ceiling_kb="$(hc_ceiling_kb)"      # §12.6 ceiling for this host
```

The library is POSIX `sh`. Every multi-line function runs in a subshell, so it never changes a caller's variables.

## Functions

| Group | Functions | Behaviour |
| --- | --- | --- |
| measure | `hc_measure_cores`, `hc_measure_mem_total_kb`, `hc_measure_mem_avail_kb`, `hc_measure_nproc_limit`, `hc_measure_threads_used`, `hc_measure_pids_headroom`, `hc_measure_load_x100`, `hc_measure_disk_free_bytes`, `hc_measure_disk_total_bytes` | read the live host; print a decimal, `unlimited` (nproc limit), `max` (no cgroup limit), the pids level list (`hc_measure_pids_headroom`: every limited level as `free:limit`, deepest first, comma-separated) or nothing with exit 2 when a value cannot be read. Nothing is guessed. Each cgroup measurement walks only its own controller, so a malformed file of another controller cannot make it unreadable (review r3 CM4). |
| cgroup | `hc_cg_walk <root> <rel> [all\|memory\|cpu\|pids]` | pure walk of a cgroup v2 tree from `<rel>` up to `<root>`; prints `<mem_limit_kb> <mem_free_kb> <cpus> <pids_levels>` (each `max` when no level limits it; `pids_levels` = every limited level as `free:limit`, deepest first). With a controller argument only that controller's files are read and the other fields print `-`. Exit 2 on an unreadable or malformed limit file of a selected controller |
| derive | `hc_derive_ceiling_kb`, `hc_derive_reserve_cores`, `hc_derive_thread_reserve`, `hc_derive_pids_binding`, `hc_derive_jobs`, `hc_derive_timeout_scale_pct`, `hc_derive_scaled_timeout`, `hc_derive_mem_floor_kb`, `hc_derive_disk_floor_bytes` | pure: every input is an argument, so weak / medium / strong profiles are tested without an environment seam |
| live | `hc_jobs`, `hc_timeout`, `hc_timeout_scale_pct`, `hc_ceiling_kb` | measure + derive for this host, with the consumer overrides below |

The formulas are listed in the library header. The ones that bind safety:

- ceiling = 60% of the effective total (§12.6); effective total = min(MemTotal, the lowest `memory.max`/`memory.high`
  over the cgroup chain).
- thread reserve(limit, cores) = min(max(1024, 64 x cores, 5% of limit), limit / 2).
- jobs = max(1, min(cores - reserve_cores, min(avail, ceiling) / per_job_kb,
  (RLIMIT_NPROC - threads_used - reserve(RLIMIT_NPROC)) / threads_per_job,
  pids_slack / threads_per_job)). The last term applies when the cgroup chain has a `pids.max`
  (review r2 F-A: inside a scope, fork/clone fails at `pids.max` long before the per-uid RLIMIT_NPROC).
- pids_slack = min over EVERY limited level of (free - max(reserve(limit of that level), raise)); `raise` is 0 for the
  job count and `CG_SAFE_MIN_THREAD_HEADROOM` for the codegraph preflight. Each level is judged against the reserve of
  its OWN limit, so the level with the least raw headroom is not always the binding one (review r3 R3-A: a scope with
  1500 free of 6000 hid a slice with 2000 free of 40000 whose own reserve of 2000 was unmet).
  `hc_derive_pids_binding <cores> <pids_levels|max> [raise]` prints `<free> <limit> <reserve>` of the binding level
  (ties keep the deepest) or `max`; `hc_derive_jobs` and the codegraph preflight both call it, so the two cannot
  disagree (§11.4.274).

`hc_derive_jobs <cores> <mem_avail_kb> <mem_total_kb> <per_job_kb> <nproc_limit|unlimited> <threads_used>
[threads_per_job] [pids_levels|max] [nocpu]`: the 8th argument is the level list of `hc_measure_pids_headroom`; the 9th,
when present, must be exactly `nocpu` (anything else is exit 2) and drops only the CPU-reserve bound, which is how
`hc_jobs` caps a `HELIX_JOBS` override.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | value printed |
| 2 | bad input, or a value could not be measured |
| 3 | `hc_derive_jobs` / `hc_jobs`: even one job breaks the memory ceiling or a thread reserve; `1` is still printed so a caller may run serially, but it must report the over-commit. `hc_derive_mem_floor_kb`: the requirement exceeds the ceiling; the cap is printed. |

`hc_jobs` keeps the documented `1` under a caller's `set -e` (review r2 F-E).

## Consumer overrides (§11.4.35)

| Variable | Effect |
| --- | --- |
| `HELIX_TIMEOUT_SCALE` | integer percent applied to every scaled timeout; used only when >= 100, capped at 1000 |
| `HELIX_JOBS` | job count; may exceed the CPU-reserve bound, never the memory, RLIMIT_NPROC or cgroup pids bound |

The core reserve has no override: it is always derived (review r6 dropped the `HELIX_HOST_RESERVE_CORES` knob that
round 1 listed and no code ever read).

## Honest boundary (§11.4.6)

- cgroup v1 and hybrid hosts are not read: the walk reports `max` and only the host-wide values bind.
- Controllers read: memory, cpu, pids. `io.max`, `memory.swap.max` and `hugetlb` are not read.
- A measurement is a point in time: another process can take the headroom a moment later.

## Tests

- `scripts/lib/test_host_capacity.sh`: weak / medium / strong / tiny-ulimit profiles, exact formula pins, a cgroup
  fixture tree (memory, cpu and pids on several levels), bad input, stubbed live wrappers, live control needles.
- `scripts/lib/test_host_capacity_mutation.sh`: paired §1.1 mutations (59 at revision 3, review round 5); every one
  must be killed.

Evidence of review round 4: `docs/host_limits/evidence/r4_2026-12-15/`. Evidence of review round 5:
`docs/host_limits/evidence/r5_2026-12-15/`.

Cross-references: Constitution §12.6, §12.9, §12.11, §12.12, §11.4.6, §11.4.35, §11.4.201, §11.4.225;
`docs/host_limits/README.md`; gate `scripts/gates/cm_host_limits_derived.sh`.
