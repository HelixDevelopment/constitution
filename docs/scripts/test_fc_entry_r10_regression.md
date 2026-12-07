# test_fc_entry_r10_regression.sh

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

Regression guard for the shared CLI-entry primitive `scripts/fastcycle/lib/fc_entry.py` (Round 10 of the
T140 review), and for the fixes it landed in the three sibling orchestration tools that consume it —
`handoff.py`, `limit_class.py`, `custody_sweep.py`.

This is the **shared-module-level, cross-tool** proof. Per-tool findings `B1` / `I1(a)` / `I1(c)` also have
live regression coverage inside each sibling tool's own R9/R10-updated test file; this file deliberately does
not duplicate those, it proves the shared module's own contract once.

What it forces to stay true: exactly one place in the family owns the process exit code, and a failed
PRIMARY-channel write can never be silently converted into a success. The `M1` row is the reason `safe_str`
has any direct test coverage at all — before this round it had zero, across all three former per-tool copies.

## Prerequisites

- `bash`, `python3` (AST parsing for the static gate).
- The whole `scripts/fastcycle/` tree present — the AST row scans the three sibling tools, so a partial
  checkout makes it refuse rather than pass.
- A writable temp directory for the mutation fixtures.

## Usage examples

```bash
# full suite
bash scripts/fastcycle/tests/test_fc_entry_r10_regression.sh

# from the paired-mutation runner, pointed at a replica
FC_TREE_UNDER_TEST=/tmp/replica bash scripts/fastcycle/tests/test_fc_entry_r10_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every row held; `SUMMARY pass=N fail=0` printed. |
| `1` | At least one row failed, or an input the suite depends on is missing. |

This suite emits **only `0` and `1`** — it is a test harness, not a C-001 result-document tool, so rows `2`
(usage), `3` (self-test failed) and `4` (`BLIND`) do not apply to the suite's own status. `2`/`3`/`4` *are*
used inside the suite as the **observed exit codes of the modules under test** and are asserted as data.

## Internal behaviour

- Stages a mutation fixture per finding: `B1` re-introduces a failing primary emitter and asserts the failure
  propagates, while the `diag` (diagnostic-channel) emitter's failure is asserted to be *swallowed* — the two
  polarities are deliberately opposite and are asserted separately.
- `I1(b)` targets block buffering specifically: the emitter must `flush()` at the call site, so the failing
  write surfaces there rather than at interpreter shutdown (where it would be invisible to a caller).
- `I2` hashes a tree containing a nested symlink and a FIFO. The symlink must be hashed by link **text**
  (never followed); the FIFO must be refused instantly, so a hang is a failure, not a timeout.
- `M2` is the static AST gate itself, run in three polarities: golden-good (clean siblings), golden-bad (a
  bare `print` or raw `sys.std*.write` re-introduced live), and a negative control (the gate must **not** flag
  `_real_print` or `diag`'s own internals).
- `M4` calls `diag` twice with a `UnicodeEncodeError` on the first, asserting the second, unrelated call still
  reaches the same stream — the retired `_safe_print`'s `dup2`-to-`/dev/null` regression, which silenced every
  later diagnostic for the process lifetime.
- `run_cli_main` is exercised through **both** reachable return paths: a normal `int` return and a `SystemExit`
  (the `argparse --help` / usage-error path), each asserting `os._exit(rc)` is reached.

## Edge cases

- A row that re-introduces a defect and finds the suite still green is the only way this file can be wrong in
  the dangerous direction; the golden-bad AST fixture is the control against that.
- The AST rows are static: they prove no raw `print`/`sys.std*.write` **text** survives. A dynamically
  constructed write (an alias, a `getattr`) is not modelled by this suite — `UNCONFIRMED` whether any such
  form exists in the tree today.
- `--help`-path coverage depends on `FcArgumentParser` actually being the parser in use by all three siblings;
  a sibling that bypasses it is caught by the `I1(a)` row only if the bypass prints through a raw write.

## Related scripts

- `scripts/fastcycle/lib/fc_entry.py` — the module under test.
- `scripts/fastcycle/lib/fc_common.py` — supplies `merkle_over_dir_lstat`, covered by the `I2` rows.
- `scripts/fastcycle/tests/test_fc_supervisor_unit.sh` — the module-level companion for the supervisor.
- `scripts/fastcycle/lib/triple_harness.sh` — the runner that invokes this suite in the paired-mutation pass.
