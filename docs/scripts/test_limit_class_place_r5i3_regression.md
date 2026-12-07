# test_limit_class_place_r5i3_regression.sh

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

T140 Round 5 (batched Opus-xhigh independent review of SpecKit-004 "fast-dev-cycles" User Story 5) finding
**R5-I3** regression guard for `orchestration/limit_class.py`'s `place` subcommand.

The finding is an **exit-code collision**, quoted verbatim in the header:

> `limit_class.py`'s `cmd_place` crashes uncaught on malformed fixtures, and its crash exit code (1)
> COLLIDES with the tool's own intentional `EXIT_PLACE_REFUSED` code (also 1) — making a genuine crash
> indistinguishable from an intentional refusal to a caller reading only the exit code.

`derive_placement` already raised `KeyError`, cleanly caught by `cmd_place` as `EXIT_USAGE`, when a fixture
is **missing** `live_agents` / `aliases` / an alias entry's required keys. The uncaught gap was a field
whose **value has the wrong JSON type** — present, not missing.

## Prerequisites

- `bash`, `python3`.
- `scripts/fastcycle/orchestration/limit_class.py`.
- Pinned pre-fix copies of the tool for the load-bearing half of the proof (the guard reconstructs them).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_limit_class_place_r5i3_regression.sh
```

```bash
# the four malformed shapes the finding enumerated, as fixtures
# (A) []   (B) "x"   (C) 5   (D) [5]
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | Zero `NOT ok` lines — `=== R5-I3 REGRESSION GUARD: ALL CHECKS PASS ===`. |
| `N` | suite | **The exit status is the failure COUNT**, via the file-final `exit $fail`. |
| `0` | tool | `EXIT_OK`. |
| `1` | tool | `EXIT_PLACE_REFUSED` — an intentional refusal. |
| `2` | tool | `EXIT_USAGE` — the code every malformed fixture must now produce. |

**The `exit $fail` line is a contract deviation and is flagged as such.** Because the suite's exit status
is its own failure count, a run with two failures exits `2` (which C-001 reserves for usage/config error),
three failures exits `3` (C-001: self-test failed, no document written), and four exits `4` (C-001:
`BLIND`). A CI caller mapping statuses to meanings therefore reads a broken test run as a tool verdict.
Only `0` is unambiguous.

The tool-side distinction is the actual subject: `EXIT_USAGE (2)` must be genuinely distinct from
`EXIT_OK (0)` and `EXIT_PLACE_REFUSED (1)` on every malformed fixture, which is precisely what R5-I3 was
about.

## Internal behaviour

Four malformed fixtures, each a distinct Python exception, each reproduced live against the pinned
pre-R5-I3 copy **before** the fix (§11.4.199):

| Shape | Fixture | Crash it caused pre-fix |
| --- | --- | --- |
| A | top-level value is a JSON list (`[]`) | `list indices must be integers or slices, not str` at `fx["live_agents"]` |
| B | `live_agents` is a JSON string (`"x"`) | `unsupported operand type(s) for /: 'str' and 'int'` at `math.ceil(live_agents / m)` |
| C | `aliases` is a JSON integer (`5`) | `'int' object is not iterable` in the list-comprehension partitioning |
| D | `aliases` is a list of integers (`[5]`) | `'int' object is not subscriptable` at `a["operational"]` |

- Each malformed fixture must now exit `EXIT_USAGE (2)`.
- A **reused non-crashing negative-control fixture** (well-formed) is asserted to **still exit `0`** — the
  control needle that stops the fix from becoming "return 2 for everything".
- Every malformed fixture's own **pinned pre-fix copy** is independently re-confirmed to crash uncaught, so
  each guard is load-bearing rather than a tautology: the assertion would fail against the old code.

## Edge cases

- **Missing-but-required keys are out of scope.** Those already raised `KeyError` → `EXIT_USAGE`; the
  finding covered wrong-type values only. A future missing-key crash regression is not caught here.
- **`EXIT_PLACE_REFUSED` remains `1`.** The fix did not renumber it, so the tool still shares `1` with a
  generic Python crash. What changed is that the four known crash shapes no longer reach that path — an
  *unknown* future crash would collide again.
- **Lower blast radius, by design.** The header notes every fixture here is operator-authored, which is why
  this task's fixes to `orchestration/handoff.py` (R5-I1/R5-I2) are separate.
- **Suite exit status.** See the Exit-codes warning: a nonzero count is not a C-001 code.

## Related scripts

- `docs/scripts/limit_class.md` — the tool and its `place` subcommand.
- `docs/scripts/test_limit_class_red.md` — the RED suite for the same tool.
- `docs/scripts/test_limit_class_r6_regression.md` … `test_limit_class_r11_regression.md` — the later
  rounds in the same review chain.
