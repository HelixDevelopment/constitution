# cm_test_mock_pid_explicit_int.sh — no mock `.pid` may be read without being set to an int

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Walks test source for `Mock()` / `MagicMock()` / `AsyncMock()` instantiations
whose `.pid` is read somewhere in the same file, and FAILs when that `.pid` was
never explicitly set to an **integer literal** — neither as a constructor kwarg
(`Mock(pid=1234)`) nor as a later assignment (`mock.pid = 1234`).

It ASSERTS §11.4.263 clause (C): a test that mocks a process object must pin
`.pid`, because `unittest.mock` auto-generates a child mock for any unset
attribute and `int()` of an unconfigured `MagicMock` falls back to the literal
`1`.

That is the BOB-126 mechanism, verbatim: unset `AsyncMock().pid` →
`os.getpgid(1) == 1` → `os.killpg(1, SIGKILL)` → `kill(-1, SIGKILL)` — the
disaster syscall that killed every process the operator owned, seven times in
48 hours. The gate exists so that shape cannot be re-introduced by a test.

## Prerequisites

- A scan root containing the test sources. Default resolution is
  `$MOCK_PID_GUARD_ROOT`, else the superproject when this gate is vendored as a
  submodule, else the canon repo itself.
- No third-party dependency; the scan is text-level.

## Usage examples

```bash
bash scripts/gates/cm_test_mock_pid_explicit_int.sh
bash scripts/gates/cm_test_mock_pid_explicit_int.sh --root /path/to/project --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | PASS — no risky mock found, **or** SKIP: no candidate test files in scope |
| `1` | FAIL — a `Mock`/`MagicMock`/`AsyncMock`'s `.pid` is read without ever being explicitly set to an int literal |
| `2` | environment / argument error |

Note the `0` row carefully: **SKIP is exit 0 here**, not a separate code. A
no-candidate-file run and a genuine pass are the same exit status, so a caller
that wants to distinguish them must read the output, not `$?`. That is a real
difference from the `4 = SKIP` convention some sibling gates use — see the
finding reported alongside this guide.

## What a FAIL means, and the top three causes

1. **`mock.pid` is read but the mock is bare.** Fix: `m = Mock(); m.pid = 1234`
   or `Mock(pid=1234)`. A string (`pid="1234"`) does not satisfy it — the check
   wants an int literal, because the failure mode is `int()` coercion.
2. **The pid is set on a different object than the one read.** The check is
   per-file and per-bind; a helper factory that returns a configured mock is
   fine only if the assignment is visible in the same file.
3. **A legitimate non-process mock happens to carry `.pid`.** If `.pid` is not a
   process id in your domain, rename the attribute — the check has no way to
   tell, and renaming keeps the guard strict for everyone else.

## How §1.1 proves it is not decoration

The paired mutation test plants a bare `Mock()` with a read `.pid` (must FAIL)
and a correctly-pinned mock (must PASS), plus a golden-FALSE carrier where the
word `pid` appears only in a comment or a unrelated attribute — which must not
fire, or the gate becomes a false-positive refusal (§11.4.201(1)). Run the pair;
a mutation that only deletes the literal `pid` string is a refused tautology.

## Control-needle aspect (§11.4.201(7)(b))

This is a scanner, and its dangerous zero is "0 risky mocks found" over a root
that contains no test files at all. If you point `--root` somewhere wrong, the
result is exit 0 — indistinguishable from a clean tree. Before believing a clean
run, confirm the run actually enumerated files (the per-file PASS lines, or drop
`--quiet`). Prefer an explicit `--root` to the environment default.

## Internal behaviour

Enumerates candidate test files, then per file collects mock instantiations and
`.pid` reads, and requires an `int` literal assignment to cover each read. It
reports per-file PASS lines (suppressed by `--quiet`) and always prints FAIL
lines.

## Related scripts

- `cm_killpg_pgid_guard_scope_selftest.sh` — the runtime half of §11.4.263 (no
  signal may be sent to `pgid <= 1`).
- `cm_installer_no_push_no_force.sh` — the sibling guard-hygiene gate for
  installer scripts.

## Last verified date

2026-12-04 (read against `scripts/gates/cm_test_mock_pid_explicit_int.sh`, 282 lines).
