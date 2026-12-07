# test_fc_common_run_gate_reaped_r6_regression.sh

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

T085 US2 Round 6 remediation regression for **R5-I1 (IMPORTANT**, 2026-10-02) — the second round on
`fc_common.run_gate_reaped()`, and the round that found the Round 5 fix had been passing for the wrong reason.

The sibling `test_fc_common_run_gate_reaped_r5_regression.sh` and this file guard **one mechanism**; r6 exists because
r5's own fixture was too generous. The header states it precisely: the Round 5 reviewer reproduced, **5/5 runs**, that
`run_gate_reaped()` still leaked a **genuinely, immediately detaching** grandchild — "no artificial head start, unlike
this project's own pre-existing regression fixture … whose helper writes its detachment-confirmation files **BEFORE**
sleeping, giving the gate script's own 0.6 s sleep time to let it complete first".

The reviewer's exact reproduction, quoted verbatim in the header:

```text
(setsid sh -c "sleep 2; touch M" &); exit 0
```

…which wrote the marker file in **5 of 5 runs**.

**Root cause**, reproduced live *before* the code change: `run_gate_reaped()` used
`proc.communicate(timeout=timeout_s)` to detect "the direct child process is done" — but a grandchild forked
**without explicitly redirecting the stdout/stderr file descriptors it inherited** (the ordinary, naive way a shell
backgrounds a job) keeps that inherited write-end open. `communicate()` waits until **every** holder of the write end
closes it, so the "normal completion" path did not reap promptly at all — it silently **BLOCKED** for the grandchild's
entire natural lifetime (**measured: 2.034 s for a `sleep 2` grandchild**) and only *then* called
`safe_killpg()`/`cgroup.kill`, long after the grandchild had already finished on its own.

This is the §11.4.201(12) shell-instrument footgun in a Python guise: the tool's own completion detection was blocked
on a write-end nobody was draining, and every verdict it returned in the meantime was *correct* — only late.

**Fix**: stdout/stderr captured via **temporary FILES, never a PIPE** (a file write never requires a reader to drain
it, so no descendant holding an inherited fd can block anything); direct-child completion detected via a bare
**`proc.wait()`**; and **reaping runs immediately** the instant that call returns or raises — **strictly before**
the function reads any captured output.

## Prerequisites

- `/bin/sh`, `python3`, `mktemp`, and a `sh` with `setsid` semantics as used by the repro string.
- `lib/fc_common.py` importable from `$FC/lib`.
- The cgroup v2 mechanism from r5 **present and unchanged** — it is deliberately in *both* Section A and Section B,
  so the mutation isolates this round's fix rather than the reaping mechanism.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_fc_common_run_gate_reaped_r6_regression.sh
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held. |
| `1` | Any `FAIL` (`if [ "$FAIL" -gt 0 ]; then exit 1; fi`). |

Notes:

- Unit-level: only `0`/`1`; no C-001 document, no `2`/`3`/`4`, no `77`.
- **The 20-run loop is part of the exit contract in spirit**: Section A asserts the marker is never written "across
  **20 repeated runs** for confidence against a timing-sensitive race, not merely once". A single live failure in any
  of the 20 fails the run — the design accepts a longer runtime in exchange for not being luck-dependent, which is
  exactly the mistake r5 made.
- Section B is a **guard-viability mutation**: the same exploit is fed through the **old** `communicate()`-based shape
  reconstructed inline, and must still leak. If that mutation stops leaking, the file fails — because the evidence
  would no longer show that *this* fix is what closes the exploit.

## Internal behaviour

- **Section A** — the exploit is closed: the marker file is never written, across 20 repeated runs.
- **Section B** — the pre-fix shape, reconstructed inline, still leaks, proving the specific fix (file-capture +
  `wait()`-then-reap ordering) rather than "some unrelated layer (e.g. the cgroup mechanism itself, which is present
  and unchanged in both A and B)" is what closes the exploit. That sentence in the header is the methodological core:
  a control that changes two things at once proves nothing.
- **Section C** — normal stdout/stderr capture is unaffected, "no regression in the documented, everyday-use
  contract". Without C, the file could be satisfied by a fix that discarded output entirely.
- The suite drives the **REAL** `fc_common.run_gate_reaped()` function, never a mock, and uses the reviewer's own
  reproduction string verbatim rather than a paraphrase.
- Scratch under `mktemp -d`; `PASS:`/`FAIL:` per check with independent counters.

## Edge cases

- **Runtime is dominated by the 20-run loop and the `sleep 2` grandchildren** — a slow host lengthens the suite rather
  than risking a flake, by design.
- **The repro string depends on shell `sh` behaviour** for `(setsid … &); exit 0`; a shell that waits for background
  jobs on exit would make Section A vacuous, and the header does not state a control needle for that.
- **Section B's inline reconstruction is a copy of old code, not the old code.** If the pre-fix shape is reconstructed
  with a subtle difference, the mutation could leak for the wrong reason — the same class of risk the file's own
  methodology is designed to expose elsewhere.
- **Not covered:** the nine call-site migrations, and the cgroup-fallback behaviour (that is r5's subject, and r5
  documents that the process-group-only fallback still cannot reach a `setsid()` escape).
- No `77` skip: absent cgroup v2 changes which half of Section A is meaningful, but the file does not declare a skip.

## Related scripts

- `test_fc_common_run_gate_reaped_r5_regression.sh` — the previous round; same function, the fixture whose head start
  this file replaces, and the cgroup-v2-available-and-forced-unavailable pair.
- `test_fc_common_atomic_backup_collision_r5_regression.sh` — the other Round 5 `fc_common` regression.
- `scripts/fastcycle/lib/fc_common.py` — `run_gate_reaped()`, `safe_killpg()`, and the file-capture change.
- `docs/guides/shell_instrument_footguns.md` — the standing reference for the blocking-write-end class of defect this
  round hit inside Python.
