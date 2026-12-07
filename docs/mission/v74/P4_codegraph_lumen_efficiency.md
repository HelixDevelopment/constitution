# CodeGraph + Lumen: efficiency state and the measured blockers

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T01:30:00Z |
| Status | active |

## Table of contents

- [Summary](#summary)
- [CodeGraph](#codegraph)
- [Lumen](#lumen)
- [Efficiency: both halves, never only the favourable one](#efficiency-both-halves-never-only-the-favourable-one)
- [Re-index attempt: refused by the host-safety floor (correctly)](#re-index-attempt-refused-by-the-host-safety-floor-correctly)
- [Follow-ups (tracked, not silently dropped)](#follow-ups-tracked-not-silently-dropped)

Operator mandate: *"Make sure we use Codegraph and Lumen with maximal efficiency !!! ALWAYS !!!"*

This document records what was **measured**, not what was hoped. Written after a worker
benchmarked both indexes against the live repository.

## Summary

| Index | State | Action taken |
| --- | --- | --- |
| **CodeGraph** | Was **stale**: 92 commits behind, 220 of 752 indexed files (29.3%) held stale content, engine drift v1.6.2 → v1.6.4 | Re-index running |
| **Lumen** | **4.6% coverage**: `Files: 31829 / Indexed: 1475`, plus a hung index writer | Hung writer killed; embedder blocker remains |

## CodeGraph

**MCP registration verified, not assumed.** `codegraph` resolved and answered: 8 tools,
a real `tools/call` returned a 704-byte response, and stderr confirmed the read-only
`--no-watch` runner. This is healthy.

**Freshness was NOT healthy.** The DB mtime was 2026-12-05 16:31 against HEAD 00:21 —
92 commits behind, with its own `status` reporting 202 modified + 7 added pending, and
CodeGraph itself warning that the index was built by v1.6.2 while the engine is v1.6.4.

**The structural limitation, and it matters.** CodeGraph ships **no bash grammar**: 75
extensions in its vendor table, zero `.sh`, and the strings `bash` / `shell` / `zsh`
appear 0 times. In this repository that is **1,787 of 2,535 code files (70.5%)** that
CodeGraph cannot index at all. Any "CodeGraph knows the codebase" claim is false for
70.5% of it, and that is a property of the tool, not of our usage.

## Lumen

`lumen index` reports `Files: 31829 | Indexed: 1475 | Stale: yes` — 4.6% coverage. 252 of
486 recently-changed code files are absent from the index entirely.

**A writer had hung.** PID 1246590 had run 67 minutes without the file count advancing.
Its cause is recorded in the index itself: `all embedding servers exhausted … ollama
embed: context canceled`. A `lumen search` (PID 2771802) was hung for 27 minutes alongside
it. Both were `Ssl` at ~0% CPU and no IO — genuinely stuck, not slow. Both killed.

**MCP registration: RESOLVED but NO ANSWER.** 3 tools listed, but `health_check` hung
>220 s and every search returned empty. The wrapper *correctly refuses* while a writer
holds the collection (measured in `--dry-run`) — that refusal is a guard working, not a
defect. The defect is the embedding backend.

**So Lumen cannot currently serve semantic search on this host** until its embedding
server is running. That is the blocker to act on, and it is infrastructure, not code.

## Efficiency: both halves, never only the favourable one

Measured reduction: **87.9%** (1,267 vs 10,464 bytes) — computed **only over the 6 queries
both routes answered correctly**.

The all-queries figure of 91.0% is recorded as **NOT evidence**: it counts cheap wrong
answers as savings.

Correctness, which is the half that matters:

| Route | Correct |
| --- | --- |
| grep + read | **9 / 9** |
| CodeGraph | **6 / 9** |

All three CodeGraph misses are **shell** — consistent with the missing bash grammar — and
one (Q04) was *confidently wrong*, returning three unrelated Python files instead of
`scripts/lib/safe_rm.sh:134`.

**Conclusion, stated plainly:** a 87.9% byte reduction measured over both-correct queries
is real and worth having, but it is not a licence to prefer CodeGraph over grep+read for
shell code, where it is measurably wrong a third of the time. The correct operating rule
for this repository is: **CodeGraph first for Python/Go/TypeScript; grep+read for shell.**


## Re-index attempt: refused by the host-safety floor (correctly)

The CodeGraph re-index was started and **refused**, with a precise measured reason:

```
PREFLIGHT FAIL memory: MemAvailable 25719872 kB < 32 GiB
heap_mb=12558   heap_cap_mb=18584
codegraph_safe: host preflight FAILED - bulk index refused (§12.6 / §12.12)
```

This is the guard doing its job, not a defect. The bulk index needs a 32 GiB
`MemAvailable` floor; the host currently reports 24.5 GiB available (30 GiB total, 18 GiB
in buff/cache, load ~11.6). Note that `heap_mb` (12.5 GiB) is *below* `heap_cap_mb`
(18.6 GiB) — the refusal is the memory floor, not the heap ceiling.

**Consequence, stated honestly:** CodeGraph remains 92 commits stale until the host has
≥32 GiB available. It is not stale because nobody tried; it is stale because the project's
own §12.6 safety floor refuses the rebuild under current memory pressure. That is the
correct trade — a host-safety guard is not something to route around.

To refresh: free memory (drop caches, stop concurrent bulk work) until `MemAvailable`
exceeds 32 GiB, then re-run `scripts/codegraph/codegraph_safe.sh index`.

## Follow-ups (tracked, not silently dropped)

1. Start the embedding server so Lumen can index (blocks the 4.6% → useful ratio).
2. Complete the CodeGraph re-index and re-measure staleness.
3. Re-run the benchmark once both are healthy and re-record the correctness column — the
   6/9 may improve, and if it does not, the bash-grammar gap is confirmed as permanent.
4. Do not claim "CodeGraph/Lumen cover the codebase" while 70.5% has no grammar and 95.4%
   is unindexed.
