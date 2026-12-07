# cm_test_mock_pid_explicit_int_mutation_test.sh — the §1.1 proof that the BOB-126 mock-pid test bug fails and a never-read pid does not

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:14:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_test_mock_pid_explicit_int.sh` (`CM-TEST-MOCK-PID-EXPLICIT-INT`, §11.4.263(C)).
The gate asserts that a test mocking a process object sets `.pid` **explicitly to an int** rather than
letting the mock library's default flow into a signal call.

The forensic shape, stated exactly as the header does: an `AsyncMock`/`MagicMock`/`Mock` whose `.pid` is
read without ever being set to an int, so `MagicMock`'s default `__int__() == 1` reaches
`os.getpgid(1) == 1` → `os.killpg(1, SIGKILL)` → `kill(-1, SIGKILL)` — which signals **every process the
uid owns**. That is the incident that killed the operator's session seven times.

| Requirement | Fixture |
| --- | --- |
| MUST FAIL | the exact BOB-126 test-bug shape — `.pid` read but never set, for `AsyncMock`/`MagicMock`/`Mock` |
| MUST PASS | the anchor's own fix idiom — `mock.pid = <int>` set explicitly, **either** as a constructor kwarg **or** as a later attribute assignment, for **both** `AsyncMock` and `MagicMock` |
| MUST NOT fire | a mock whose `.pid` is **never read at all** — the §11.4.201 false-positive-refusal negative control |

The third row is the one a naive scanner gets wrong: flagging every mock in a test suite because it
*might* have a pid makes the gate unusable, and the first response to an unusable gate is to disable it.

## Prerequisites

`bash` and the sibling gate. Creates and removes a temp fixture dir under `$TMPDIR` (trap-cleaned). **No
mock or process is ever instantiated or executed** — every fixture is inert source text the gate's
scanner reads.

## Usage examples

```bash
bash scripts/gates/cm_test_mock_pid_explicit_int_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate FAILs on the mock-pid shape AND PASSes on the fix idiom AND does not fire on the never-read control |
| `1` | a fixture did not produce its expected verdict — bluff gate, or a false-positive refusal |
| `2` | environment error — the gate script is missing |

The gate is driven through `--root`, so the test carries no hardcoded project path (§11.4.28).

## What a FAIL means, and the top three causes

1. **The BOB-126 shape passed** — an unset mock pid is accepted, and the next such test can signal
   `kill(-1, …)`. Treat it as a live host-safety defect, not a lint miss.
2. **The never-read control failed** — every mock is being flagged. That over-refusal is what gets the
   gate deleted, restoring the original hazard.
3. **The fix idiom failed** — only one of the two legitimate assignment forms is recognised (constructor
   kwarg versus later attribute), so a correctly written test is refused.

## Related scripts

- `scripts/gates/cm_test_mock_pid_explicit_int.sh` — the gate.
- `scripts/gates/cm_killpg_pgid_guard_mutation_test.sh` — the runtime half of §11.4.263.
- `Constitution.md` §1.1, §11.4.263, §11.4.201(1), §11.4.28.

## Last verified

2026-12-05T05:14:00Z — read directly from
`scripts/gates/cm_test_mock_pid_explicit_int_mutation_test.sh` (lines 1–32 and the tail). Not executed here.
