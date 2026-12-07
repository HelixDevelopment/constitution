# test_custody_sweep_r8_regression.sh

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

T140 Round 8 regression guard for `orchestration/custody_sweep.py`. It closes the "uncaught exception where an
error document belongs" family, and it is the round where the guard-viability **method** changed:

> every case carries "a guard-viability check constructed LIVE (a mutated copy that reverts JUST the relevant fix
> back to its pre-R8 shape -- never a checked-in pinned pre-R8-fix file, mirroring `test_handoff_r8_regression.sh`'s
> own documented rationale for the same choice)".

That is a direct answer to the maintenance hazard of r7's pinned copy: a checked-in intentionally-broken file ages,
while a live-constructed reversion cannot drift from the current source — it fails loudly if its anchor no longer
matches.

Findings covered:

- **R8-I1** — `main()`'s top-level dispatch boundary caught only `fc_common.SAFE_EXCEPTIONS`. Round 8's own live
  fuzzer proved `KeyError` / `IndexError` / `AttributeError` still escaped **uncaught**, proven **twice
  independently**: (1) reverting this round's own `propose_action_for` point fix (`entry.get(...)` back to
  `entry["entry_kind"]`) makes `propose` crash with an uncaught `KeyError`; (2) injecting a `KeyError` /
  `IndexError` / `AttributeError` at the very top of `cmd_verify_proposal` crashes uncaught too. Fixed by widening
  the boundary to bare `Exception` — and **never** `BaseException`, which would swallow `KeyboardInterrupt` and
  `SystemExit`.
- **R8-I1(c)** — the `except RuntimeError as exc:` branch, which is listed **before** the widened boundary as its
  own more-specific clause, wrote **no `--out` document at all**. Fixed to call the same minimal-error-doc writer
  the widened boundary uses.
- **R8-I1(d)** — `_write_dispatch_internal_error_doc`'s own best-effort write was `except OSError` alone; widened
  to `Exception`. A best-effort writer that itself throws is the classic "error path is the least-tested path"
  defect.

## Prerequisites

- `bash`, `python3`, real `git`, `mktemp`.
- The current tool, and enough source stability that the reversion anchors still match — a reversion whose anchor
  is missing fails the case rather than silently skipping.
- Nothing else; no fixtures are checked in for this round.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r8_regression.sh
```

No flags, no documented environment variables.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R8 REGRESSION GUARD (custody_sweep.py): ALL CHECKS PASS ===` — prints a closing line noting the live env-sanitization-revert mutation. |
| `1` | `=== R8 REGRESSION GUARD (custody_sweep.py): FAILURES ABOVE -- see 'NOT ok' lines. ===` |

Notes:

- The suite emits only `0`/`1`. Its assertions are about **whether an error document was written**, not about a
  particular numeric verdict — which is the point, since the pre-fix behaviour was "no document at all".
- A reversion that cannot be constructed (anchor missing) is a **failure**, not a skip: the case says so in its
  `NOT ok` text. A silent skip here would look exactly like a passing fix.
- The closing line distinguishes two classes of evidence in text rather than in status: the injected-fault cases
  and the live env-sanitization-revert mutation. A status-only reader loses that distinction.

## Internal behaviour

- Each case builds a mutated copy in a temp dir, reverts **just** the relevant fix, and re-runs the same scenario.
  The mutated copy must fail where the real tool passes; the real tool must also be shown to write its error
  document.
- `R8-I1` is proven from two directions on purpose: a **real** regression shape (`entry["entry_kind"]` after a
  producer stopped supplying the key) and a **synthetic** injection at the top of `cmd_verify_proposal`. A fix
  that catches only one of them would leave the other class open — the round's own live fuzzer is the reason both
  are here.
- The `except RuntimeError` clause is checked separately from the widened `Exception` boundary because clause
  **order** matters in Python: a more-specific `except` placed before a broader one wins. The `(c)` case therefore
  proves the specific path writes a document too, instead of being shadowed into "works because the broad clause
  never fires".
- `BaseException` is explicitly excluded; nothing in the suite asserts that `KeyboardInterrupt` propagates, so the
  exclusion is a stated design choice rather than a tested property.

## Edge cases

- **Live reversion is anchor-coupled.** A reformat of the dispatch boundary turns every case into "could not
  construct the mutation" — a failure, and a correct one, but it reads like a product regression.
- **Not covered:** the `SystemExit` and `KeyboardInterrupt` propagation the `BaseException` exclusion implies, and
  whether the minimal-error document is itself parseable by every downstream consumer.
- Round 9 later found that this tool's `main()` had "NO boundary at all" around `parse_args` — a different gap,
  handled by `test_custody_sweep_r9_regression.sh`, not here.
- The suite never touches this project's own repository, worktrees or stashes.

## Related scripts

- `test_custody_sweep_r7_regression.sh` — the previous round, whose checked-in pinned pre-fix copy this file's
  method deliberately replaces.
- `test_custody_sweep_r9_regression.sh` — adds `parse_args`/`__doc__` boundaries and `_safe_print`.
- `test_handoff_r8_regression.sh` — the sibling tool's suite whose live-mutation rationale this file mirrors.
- `scripts/fastcycle/lib/fc_common.py` — `SAFE_EXCEPTIONS`, the narrower tuple the boundary was widened past.
