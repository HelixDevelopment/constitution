# Host-dependent limits: enumeration and classification

| Field | Value |
| --- | --- |
| Revision | 5 |
| Last modified | 2026-12-15 |
| Created | 2026-12-09 |
| Status | enumeration complete; fixes partial (see "Remaining") |

Operator mandate (2026-12-09, relayed): every host-dependent limit must be derived from capacity measured
at run time (§12.11, §11.4.6), never a literal tuned to one host.

## Instrument

`scripts/host_limits/scan_host_literals.py --tsv docs/host_limits/enumeration.tsv` over every tracked file in
the scanned directories (`scripts/ tests/ progressive/ actions/ plugins/ mcp/ upstreams/ skills/ templates/` and the
repository top level; submodules excluded). Control needles: 20 positive, 3 negative, 2 comment, 0 failed. A corpus
control needle (`host-limit-control-needle`, in `scripts/gates/cm_host_limits_derived.sh`) must be found through
the same tracked-file walk, or the gate is BLIND. Corpus (2026-12-09, round 2): 3152 files, 2868 hits, 79 listed
gaps, 0 unreadable. Columns: `path:line kind value class code_or_comment direction text`.

### Listed gaps (never counted as clean)

- 75 lines longer than 600 characters: only the first 600 are scanned; each is printed as a `GAP truncated` line.
- 2 files larger than the size cap and 2 tracked symbolic links: not read, printed as `GAP oversize` / `GAP symlink`.
- 383 tracked code files outside the scanned directories are not scanned at all: `docs/qa` 345, `docs/research` 20,
  `.specify/scripts` 6, `docs/mission` 4, `.pi/extensions` 2, others 6 (measured with `git ls-files` against the
  scanner's own `DIRS`/`EXTS`). Widening the scope is owed work.
- Indirection is not followed: a literal assigned to a variable that is used as a limit elsewhere is counted only
  where the literal is written, and moving a literal into a variable is not a derivation.
- `derived` is decided per statement (review r2 F-C): a measured-capacity token counts only in the literal's own
  statement, or through a variable an earlier statement of the SAME line assigned from a derivation. A derivation on
  another line is not credited (the literal is then baselined or annotated).

`direction` is `breaks-on-weaker` (timeouts, sleeps, floors: too tight on a slow or small host),
`wastes-on-stronger` (job counts, batch sizes: too small on a large host) or `both`.

## Counts (final scan, after the fixes of this change)

| Class | Code, production | Code, test | Comment |
| --- | ---: | ---: | ---: |
| derived | 6 | 184 | 22 |
| override (env / flag) | 40 | 59 | — |
| annotated `host-limit:` | 6 | 8 | 1 |
| literal | 552 | 1850 | 101 |

Production literal-in-code by kind: timeout 363, sleep 104, memory 36, load-psi 15 (mostly false positives such as
`*_LOADED=1`), parallelism 13, retry 8, disk 4, batch 4, mem-fraction 3, threads 1, heap 1.

The ratchet baseline `config/host_limits/baseline.tsv` is a multiset (`path<TAB>kind<TAB>text<TAB>count`): 2251
keys, 2471 occurrences. Against round 1 (2185 keys, a set), 72 keys were added and 6 removed. The additions are
existing lines that the stricter round-2 classifier no longer accepts as derived or overridden (for example a
`${x:-}` elsewhere on the line, or a derivation token inside a string), plus test-fixture and mutation-table lines
that cannot carry an annotation; no new literal was written to get them in. The gate `CM-HOST-LIMITS-DERIVED`
(see `docs/scripts/cm_host_limits_derived.md`) fails on a new literal, on an extra copy of a baselined line, on a
stale baseline row, and on any baseline growth against the merge-base with `main`. The table above is from
round 1; the current per-kind counts are the `COUNT` lines of `--summary`.

## Classification of the reviewed production candidates

| Location | Value | Class | Verdict |
| --- | --- | --- | --- |
| `scripts/codegraph/codegraph_safe.sh` memory floor | 32 GiB MemAvailable | literal-without-override (defect) | FIXED: derived from the measured total, which is min(MemTotal, the process's cgroup `memory.max`/`memory.high` walked up to the root); available memory is the minimum of MemAvailable and each cgroup's headroom. An unreadable value fails the preflight. The floor model itself (ledger-based) is owned by the cg-limits vehicle; see the hand-back. |
| `scripts/codegraph/codegraph_safe.sh` heap floor | 8192 MiB | literal (defect on small hosts) | FIXED: clamp(25% MemTotal, 512, 8192) |
| `scripts/codegraph/codegraph_safe.sh` disk floor | fixed GiB | literal (defect) | FIXED: the indexer's own tripwire (`--tripwire-min-gib`, default 20 GiB) plus `hc_derive_disk_floor_bytes(volume, db size)`, so the floor is never below the tripwire |
| `scripts/codegraph/codegraph_safe.sh` thread headroom | 1024 | literal-with-override | FIXED default: `hc_derive_thread_reserve` = min(max(1024, 64 × cores, 5% of RLIMIT_NPROC), RLIMIT_NPROC / 2), never below the old 1024 where the limit allows |
| `scripts/fastcycle/review/lib/precheck_pack_run.py` | 8192 MiB mem cap | literal (exceeds 60% on ≤ 13 GiB hosts) | FIXED: min(8192, 60% of min(MemTotal, cgroup limit)); fallback 1024 MiB when unreadable; also used by the CLI ceiling and `precheck_pack_build_run.py` |
| `scripts/fastcycle/consumers/_enumerate_impl.py:74` `WORKERS=12` | 12 | legitimate constant | network/API-bound, not CPU-bound |
| `scripts/gates/cm_mermaid_renders.sh:122` `JOBS=4` | 4 | literal-with-override (`MERMAID_JOBS`, `--jobs`) | default should be `hc_jobs` — OWED |
| `scripts/fastcycle/cycle/baseline_replay.sh:392` `DEFAULT_MIN_FREE_KB` / `_OBJECTS` | 67 GiB / 18 GiB | literal-with-override (flag) | should derive from measured repo size — OWED |
| `scripts/sonarqube/compose/docker-compose.sonarqube.yml:51,68` `mem_limit` | 4g / 1g | literal-without-override | 4g is all of a 4 GiB host; needs env override — OWED |
| `credscan` `MemoryMax=1G` | 1 GiB | legitimate constant | bounded scan, caps not floors |
| `host_guard` 60/100 | 60% | legitimate constant | the §12.6 ceiling itself |
| many `max_bytes` caps | — | legitimate constant | output-size caps, not host capacity |

Doc/code mismatch found: the `host_guard.sh` header says "agent cap 30" while the code uses 6 (OWED).

## The capacity library: which limits it respects

`scripts/lib/host_capacity.sh` (companion: `docs/scripts/host_capacity.md`) is the one deriver. On cgroup v2 it walks
the process's own cgroup and every ancestor and takes the binding value of each controller limit. Each measurement
walks only its own controller, so a malformed file of one controller (for example `pids.max`) never hides the
measurement of another (review r3 CM4):

| Controller | Files read | Used for |
| --- | --- | --- |
| memory | `memory.max`, `memory.high` (the lower one per level), `memory.current`, `memory.stat` (`inactive_file`) | total = min(MemTotal, limit); available = min(MemAvailable, headroom) |
| cpu | `cpu.max` (ceil(quota / period)) | cores = min(affinity `nproc`, quota) |
| pids | `pids.max`, `pids.current` | every limited level is kept as free:limit; the binding level is the one with the LEAST SLACK, slack = free − max(thread reserve of that level's own limit, `CG_SAFE_MIN_THREAD_HEADROOM`), over every level; ties keep the deepest level. The level with the least raw headroom is not necessarily the binding one, because the reserve grows with the limit (review r3 R3-A: scope 1500 free of 6000, slice 2000 free of 40000 → the slice binds). One function, `hc_derive_pids_binding`, decides this for both the job count and the codegraph preflight. RLIMIT_NPROC − uid threads keeps its own reserve (review r2 F-A) |

Not read (honest boundary, review r2 P-2): **cgroup v1 and hybrid hosts.** Without a unified `0::` line in
`/proc/self/cgroup`, or without the v2 files, the walk reports `max` for every field and only the host-wide
measurements (MemTotal, MemAvailable, `nproc`, RLIMIT_NPROC) bind. A v1 `memory.limit_in_bytes`, `cpu.cfs_quota_us`
or `pids.max` under a v1 hierarchy is therefore ignored. Other v2 controls that can stall work but are not limits on
a count or a size (`io.max`, `memory.swap.max`, `cpuset.cpus` beyond the affinity `nproc` already reflects, `hugetlb`)
are not read either. Supporting v1 is owed work.

Evidence of review round 4 (RED before the fix, GREEN after, two final runs of every suite):
[`evidence/r4_2026-12-15/`](evidence/r4_2026-12-15/).
Evidence of review round 5 (same shape, with SHA256SUMS): [`evidence/r5_2026-12-15/`](evidence/r5_2026-12-15/).

## Remaining (by blast radius)

1. ~363 production timeouts and ~104 sleeps are still literal. The helper offers `hc_timeout <base>`; converting them
   is mechanical batch work, still owed. Hits in files owned by in-flight vehicles (jev calibration, Pi harness reap,
   live harness and matrices, lumen wait, upstream-fork register, id allocator) were left untouched by instruction.
2. mermaid job default, baseline_replay floors, sonarqube mem_limit (above).
3. `CG_SAFE_TEST_MEMTOTAL_KB` is a test hook that may only make the host look SCARCER: it can lower the heap cap,
   never raise it, and it never lowers a safety floor (the floors are derived from the measured total only).
   Pinned by U72.
4. UNCONFIRMED (review r1 F2): no live, supervised bulk index run on a 30 GiB-class host (or under a capped agent
   slice) has been recorded with the derived floors. The derivation now reads the effective cgroup limit (on the
   reference host the session's chain resolves to a 16 GiB limit, so the derived floor is 8 GiB and the heap cap
   follows the same total), but OOM-safety of the floor is not proven until such a run is recorded.
5. The CLI shellcheck memory ceiling is checked by a source match (`test_precheck_mem_cap_host_adaptive.py`, mutation 5),
   not by driving the CLI; the `precheck_pack_build_run.py` readiness ceiling has no test of its own (owed).
6. `CM-HOST-LIMITS-DERIVED` is not in the §11.4.32 sweep: it takes about two minutes, over the sweep's per-check
   bound (registered as `too-slow-for-sweep` in `config/constitution_rules_sweep_unregistered.tsv`). An incremental
   mode (scan changed files only) is owed before it can join the sweep; until then it protects nothing unless run.
7. Integration with the parallel `vehicle/cg-writer-limits`: its tracked `config/index/writer_limits.yaml`
   (`min_mem_avail_gib: 20`) is a host-tuned literal floor. With the cgroup-aware total it can never pass on a host whose
   effective limit is below about 20 GiB, and its "16 GiB lower bound" wording assumes the old fixed 8 GiB heap floor.
