# `scripts/lib/host_capacity.sh` — measure host capacity and derive host-dependent limits

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-15 |
| Last modified | 2026-12-16 (review r7: caller IFS, fallback notices, override pins, error and fallback branch table, mutation count) |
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
Each subshell starts with `unset IFS`, so a caller that sourced the library under an empty or unusual `IFS` (for
example `IFS=` or `IFS=,`) still gets the same results; the caller's own `IFS` is never changed (review r7 N2: under
`IFS=` the cgroup walk and the pids list were read as one word and the derived values changed).

## Functions

| Group | Functions | Behaviour |
| --- | --- | --- |
| measure | `hc_measure_cores`, `hc_measure_mem_total_kb`, `hc_measure_mem_avail_kb`, `hc_measure_nproc_limit`, `hc_measure_threads_used`, `hc_measure_pids_headroom`, `hc_measure_load_x100`, `hc_measure_disk_free_bytes`, `hc_measure_disk_total_bytes` | read the live host; print a decimal, `unlimited` (nproc limit), `max` (no cgroup limit), the pids level list (`hc_measure_pids_headroom`: every limited level as `free:limit`, deepest first, comma-separated) or nothing with exit 2 when a value cannot be read. Nothing is guessed. Each cgroup measurement walks only its own controller, so a malformed file of another controller cannot make it unreadable (review r3 CM4). |
| cgroup | `hc_cg_walk <root> <rel> [all\|memory\|cpu\|pids]` | pure walk of a cgroup v2 tree from `<rel>` up to `<root>`; prints `<mem_limit_kb> <mem_free_kb> <cpus> <pids_levels>` (each `max` when no level limits it; `pids_levels` = every limited level as `free:limit`, deepest first). With a controller argument only that controller's files are read and the other fields print `-`. Exit 2 on an unreadable or malformed limit file of a selected controller, and (review r7 table) on a read error of `memory.current` or `pids.current`: a read that fails after printing digits is refused, never used. A failed or malformed `inactive_file` read of `memory.stat` adds nothing (free = limit - current) |
| cgroup | `_hc_cg_live_at <proc_cgroup_file> <cgroup_root> [controller]` | the walk for the process whose cgroup file is given (cgroup v2 line `0::<path>`); no readable file, no `0::` line, an empty path or no root directory print `max max max max` (exit 0: no limit found, only the host-wide values bind); fewer than two arguments is exit 2. `_hc_cg_live [controller]` is this function for `/proc/self/cgroup` and `/sys/fs/cgroup`. Pure (no fixed path), so a fixture drives every branch (review r7 table) |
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

## Fallbacks and notices (review r7 N9)

Three live-wrapper paths fall back to a documented value instead of failing. Each prints exactly one line on stderr,
`host_capacity: NOTICE <function>: <reason>; <what is used>`, so a fallback is never silent; the value printed on stdout
and the exit code are pinned by exact-value tests.

| Function | Condition | Value printed | Exit |
| --- | --- | --- | --- |
| `hc_timeout_scale_pct` | core count unmeasurable | `100` (the reference budget, unscaled) | 0 |
| `hc_timeout_scale_pct` | load unmeasurable | derived with load factor 1 (load taken as 0) | 0 |
| `hc_jobs` | cores, memory, RLIMIT_NPROC, threads used or cgroup pids unmeasurable | `1`, `HELIX_JOBS` not applied | 0 |

Every other unmeasurable value is exit 2 with nothing printed; the over-commit case of `hc_jobs` / `hc_derive_jobs`
prints `1` and returns 3 (table above). An override that is not used (see the next section) is ignored without a notice:
it is DATA the consumer wrote, and the derived value is printed instead.

The library has one production caller of a live wrapper today: `scripts/codegraph/codegraph_safe.sh` derives its
supervisor-exit wait with `hc_timeout 30` (review r7 N8). `hc_jobs` has NO production caller yet; it is exercised only by
its tests (an owed item, listed in `docs/findings/dynamic_limits_r2_unfiled_2026-12-15.md`).

## Error and fallback branch table (review r7)

Review r7 found that the dominant class of defects was an error, fallback or override branch with no test pinning it.
Every such branch of this library was enumerated with a control-needled instrument (a known branch must be found, a
fabricated token must not, else the run is BLIND) and mutated one spot at a time; a mutant must make
`scripts/lib/test_host_capacity.sh` fail.

The tests added for it (the "r7 table" block of `test_host_capacity.sh`) pin, for every measurement, the exact
answer when the source command fails, prints a value and then fails, prints nothing or prints a malformed value; for
every derive function, the exact refusal of each malformed or too-long (19-digit) argument and the exact value of
every fallback and saturation; for the cgroup walk, a read error of `memory.current` or `pids.current` (refused) and
of `memory.stat` (adds nothing). The 19-digit cases matter: a non-digit argument is also refused by a later `-ge`
test, so only an all-digit value that is too long proves the `_hc_isnum ... || return 2` guard itself.

The branch sweep of review r7 (round-2 fixer, 2026-12-16) mutated every error, fallback and override line this
vehicle adds to the library (90 lines, 174 spots: a refusal that falls through, a refusal rc changed to 0, a fallback
value changed, a notice dropped, an override bound moved by one) and ran `test_host_capacity.sh` against each copy.
Result: 169 killed, 0 hung, 0 broken, and 5 not killed, each argued unreachable (an argument, not a measurement):

| Line | Spot | Why no test can reach it |
| --- | --- | --- |
| `_r=$(hc_derive_thread_reserve "$_l" "$_c") \|\| return 2` in `hc_derive_pids_binding` | fall-through; rc 2 -> 0 | both arguments are normalised decimals >= 1, checked on the lines before; `hc_derive_thread_reserve` refuses only a non-decimal or a value < 1 |
| `[ -n "$_out" ] \|\| return 2` in `hc_derive_pids_binding` | fall-through; rc 2 -> 0 | an empty or comma-edged list is refused by the `case` before the loop, so the loop runs at least once; its first pass always sets `_out` (`_bs` is still empty) or returns 2 itself |
| `_mem_cap=$(hc_derive_jobs ... nocpu) \|\| _mem_cap=1` in `hc_jobs` | fallback 1 changed | the same call WITH the CPU bound already returned 0 on the line before (`_drc` 0); the `nocpu` call drops one bound and keeps the others, so 1 job that fit before still fits and the call returns 0 |

The one mutant of the first pass that a test could reach, the fall-through of `hc_timeout`'s `_hc_isnum "${1-}" ||
return 2` (the refusal still came from `hc_derive_scaled_timeout`, rc 2, but only after a scale measurement and its
NOTICE), got a test that keeps stderr ("a refused base never measures the scale"); a re-run of that line killed both
of its spots.

## Consumer overrides (§11.4.35)

| Variable | Effect |
| --- | --- |
| `HELIX_TIMEOUT_SCALE` | integer percent applied to every scaled timeout; used only when it is a decimal of at most 18 digits (leading zeros are decimal) and >= 100, capped at 1000; `99`, `0`, an empty value or a non-decimal is ignored and the derived scale is used |
| `HELIX_JOBS` | job count; used only when it is a decimal of at most 18 digits and >= 1; may exceed the CPU-reserve bound, never the memory, RLIMIT_NPROC or cgroup pids bound (it is capped by `hc_derive_jobs ... nocpu`); `0` or a non-decimal is ignored and the derived count is used |

The boundaries are pinned by exact-value tests (review r7 N6, mutants RH-5, RH-6, RH-17, RH-18): `HELIX_TIMEOUT_SCALE`
`50` and `099` are ignored, `0100` and `100` give 100, `300` gives 300, `5000` is capped to 1000, and a 19-digit value, an
empty value or `abc` is ignored; `HELIX_JOBS` `0`, `00`, `-2`, `abc`, an empty value and a 19-digit value are ignored,
`2`, `0002`, `007` and `4` are used, and `19` is capped to the memory bound (4 on the test fixture).

The core reserve has no override: it is always derived (review r6 dropped the `HELIX_HOST_RESERVE_CORES` knob that
round 1 listed and no code ever read).

## Honest boundary (§11.4.6)

- cgroup v1 and hybrid hosts are not read: the walk reports `max` and only the host-wide values bind.
- Controllers read: memory, cpu, pids. `io.max`, `memory.swap.max` and `hugetlb` are not read.
- A measurement is a point in time: another process can take the headroom a moment later.

## Tests

- `scripts/lib/test_host_capacity.sh`: weak / medium / strong / tiny-ulimit profiles, exact formula pins, a cgroup
  fixture tree (memory, cpu and pids on several levels), bad input, stubbed live wrappers, live control needles.
- `scripts/lib/test_host_capacity_mutation.sh`: paired §1.1 mutations, every one must be killed. Revision 5 (review
  r7): 119 mutants at the r7 tree (the harness now holds 135: 87 sed-style + 48 exact-text), of which the exact-text ones come from `scripts/lib/test_host_capacity_xmuts.py` (the reviewer's RH
  mutants adopted verbatim or adapted, and the round-7 R7-H mutants; R7-H15 to R7-H24 pin the fallback and error paths
  of the r7 branch table). Result on the r7 tree before commit (2026-12-16, 2899 s, bound 110 s per mutant): 119
  killed, 0 survived, 0 broken, 0 hung. Each mutant run is bounded by five times the slower of two timed runs of the
  unmutated suite; an exit of 124 or 137 from that bound is HUNG, never counted as killed (review r7 N10). Earlier
  counts: 59 at revision 3 (review round 5), 109 in the first r7 pass (before the branch table).

Evidence of review round 4: `docs/host_limits/evidence/r4_2026-12-15/`. Evidence of review round 5:
`docs/host_limits/evidence/r5_2026-12-15/`. The `evidence/r7_2026-12-16/` directory cited by round 7 was never committed (review r8 F6); evidence of review round 8: `docs/host_limits/evidence/r8_2026-12-16/`.

Cross-references: Constitution §12.6, §12.9, §12.11, §12.12, §11.4.6, §11.4.35, §11.4.201, §11.4.225;
`docs/host_limits/README.md`; gate `scripts/gates/cm_host_limits_derived.sh`.
