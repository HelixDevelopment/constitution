# test_prefix_cache_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T106 RED test (SpecKit-004 "fast-dev-cycles", User Story 4 / Phase E) for T115's `context/dispatch_prefix.py`.
The task line names the three cases, and they are unusual enough to quote:

> two consecutive same-class dispatches show a cache read on the second; **golden-bad: a per-item timestamp
> placed before the subset shows no read**; when the harness exposes no subagent cache metric the test
> **records the U-12 limitation and does not claim a hit**. (`plan.md` T-E03; FR-013, SC-005)

That third case is the one most suites lack: the test is required to be able to say *"I cannot see this"*
rather than assume a cache hit. A prompt-prefix cache metric that the harness does not expose cannot be
measured, and asserting a hit anyway would be the §11.4.6 guess the rest of the repository forbids.

`common-conventions.md`'s own "no contract exists yet" table lists `$FC/context/dispatch_prefix.py (T-E03)`
explicitly among the tools whose *"interface, output and RED fixtures are fixed by the plan task text until a
contract is written"* — this file is what fixes that interface, mirroring `test_governance_subset_red.sh`
(T104) and `test_tool_deferral_red.sh` (T107), its two cited sibling precedents.

## Prerequisites

- `bash`, `python3`.
- The current working tree — the gap was verified directly on 2026-09-29 **both** in the outer worktree and
  inside the constitution submodule, which matters because the two can resolve different tool roots.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_prefix_cache_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held — `[ "$FAIL" -eq 0 ] && exit 0`. |
| `1` | Any FAIL. |
| `2` | Early exit: `cannot create temp dir (TMPDIR unusable)`. |
| `130` | The `INT` trap: `rm -rf "$TMP"; exit 130`. |
| `143` | The `TERM` trap: `rm -rf "$TMP"; exit 143`. |

`130`/`143` are conventional signal-derived statuses, **outside C-001's `0..4`** closure. The final verdict is
the compact ternary `[ "$FAIL" -eq 0 ] && exit 0 || exit 1`, with a `SUMMARY pass=$((N - FAIL)) fail=$FAIL
total=$N` line computed from a **total counter** — so the summary distinguishes "0 failures out of 40" from
"0 failures out of 3", which most files in this family do not.

## Internal behaviour

- **The prefix-cache premise.** A prompt prefix is only cacheable when the stable part comes first; placing a
  **per-item timestamp before the subset** changes the prefix on every dispatch and produces no read. That is
  the golden-bad fixture, and it is a *design* mistake rather than a plumbing one — the test pins the ordering
  requirement, not merely "a cache exists".
- **Two consecutive same-class dispatches** are required before a read can be observed, so the assertion is on
  the second dispatch's behaviour with the first as its setup.
- **U-12 limitation recording.** When the harness exposes no subagent cache metric, the test records the
  limitation and **does not claim a hit**. This is the honest-skip path, and it is why a green run here does
  not always mean "the cache worked" — read the pass line.

## Edge cases

- **Harness without a cache metric.** The U-12 path; the suite passes while explicitly not claiming a hit. A
  reader who skims only the exit code will over-read the result.
- **A timestamp moved before the subset.** Produces no read — the golden-bad case; if the tool reports a hit
  anyway, the metric is not measuring what it claims.
- **Worktree vs submodule resolution.** The gap was verified in both; a run in only one context could miss a
  tool-root difference.
- **Signal exits.** See the Exit-codes note.
- **The tool does not exist yet.** A green run means the fixture contract and the limitation recording are
  sound, not that `dispatch_prefix.py` works.

## Related scripts

- `docs/scripts/dispatch_prefix.md` — the tool this baseline predicates (if a guide exists).
- `docs/scripts/test_governance_subset_red.md` — T104, the cited precedent for fixing an interface in a RED
  file.
- `docs/scripts/test_tool_deferral_red.md` — T107, the second precedent.
- `docs/scripts/fc_common.md` — the C-001 vocabulary this file's signal exits sit outside.
