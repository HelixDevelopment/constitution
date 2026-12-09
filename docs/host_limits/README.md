# Host-dependent limits: enumeration and classification

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Status | enumeration complete; fixes partial (see "Remaining") |

Operator mandate (2026-12-09, relayed): every host-dependent limit must be derived from capacity measured
at run time (§12.11, §11.4.6), never a literal tuned to one host.

## Instrument

`scripts/host_limits/scan_host_literals.py --tsv docs/host_limits/enumeration.tsv` over every tracked file in
the owned trees (submodules excluded). Control needles: 9 positive, 3 negative, 0 failed. Corpus: 3151 files,
2829 hits. Columns: `path:line kind value class code_or_comment direction text`.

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

All 2185 distinct literal-in-code keys are in the ratchet baseline `config/host_limits/baseline.tsv`; the gate
`CM-HOST-LIMITS-DERIVED` (see `docs/scripts/cm_host_limits_derived.md`) fails on any new one.

## Classification of the reviewed production candidates

| Location | Value | Class | Verdict |
| --- | --- | --- | --- |
| `scripts/codegraph/codegraph_safe.sh` memory floor | 32 GiB MemAvailable | literal-without-override (defect) | FIXED: derived from MemTotal; 30 GiB host → 15 GiB |
| `scripts/codegraph/codegraph_safe.sh` heap floor | 8192 MiB | literal (defect on small hosts) | FIXED: clamp(25% MemTotal, 512, 8192) |
| `scripts/codegraph/codegraph_safe.sh` disk floor | fixed GiB | literal (defect) | FIXED: `hc_derive_disk_floor_bytes` |
| `scripts/codegraph/codegraph_safe.sh` thread headroom | fixed | literal-with-override | FIXED default: `hc_derive_thread_reserve` |
| `scripts/fastcycle/review/lib/precheck_pack_run.py` | 8192 MiB mem cap | literal (exceeds 60% on ≤ 13 GiB hosts) | FIXED: min(8192, 60% MemTotal) |
| `scripts/fastcycle/consumers/_enumerate_impl.py:74` `WORKERS=12` | 12 | legitimate constant | network/API-bound, not CPU-bound |
| `scripts/gates/cm_mermaid_renders.sh:122` `JOBS=4` | 4 | literal-with-override (`MERMAID_JOBS`, `--jobs`) | default should be `hc_jobs` — OWED |
| `scripts/fastcycle/cycle/baseline_replay.sh:392` `DEFAULT_MIN_FREE_KB` / `_OBJECTS` | 67 GiB / 18 GiB | literal-with-override (flag) | should derive from measured repo size — OWED |
| `scripts/sonarqube/compose/docker-compose.sonarqube.yml:51,68` `mem_limit` | 4g / 1g | literal-without-override | 4g is all of a 4 GiB host; needs env override — OWED |
| `credscan` `MemoryMax=1G` | 1 GiB | legitimate constant | bounded scan, caps not floors |
| `host_guard` 60/100 | 60% | legitimate constant | the §12.6 ceiling itself |
| many `max_bytes` caps | — | legitimate constant | output-size caps, not host capacity |

Doc/code mismatch found: the `host_guard.sh` header says "agent cap 30" while the code uses 6 (OWED).

## Remaining (by blast radius)

1. ~363 production timeouts and ~104 sleeps are still literal. The helper offers `hc_timeout <base>`; converting them
   is mechanical batch work, still owed. Hits in files owned by in-flight vehicles (jev calibration, Pi harness reap,
   live harness and matrices, lumen wait, upstream-fork register, id allocator) were left untouched by instruction.
2. mermaid job default, baseline_replay floors, sonarqube mem_limit (above).
3. `CG_SAFE_TEST_MEMTOTAL_KB` is honoured unguarded and can raise the heap cap (pre-existing).
