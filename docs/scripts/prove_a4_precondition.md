# `scripts/label-sync/render/tests/prove_a4_precondition.sh` — proof that A4b's skip un-skips

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:31:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Case **A4b** in `test_render.sh` asserts the statusline's user-facing wall-clock latency (average under
100 ms) only when the host is not saturated; on a saturated host it prints
`SKIP  A4b ... (hardware_not_present: host saturated ...)` instead. A skip that can never clear would be a
disablement wearing a reason code, and a comparison that can never fail would make "A4b passes" meaningless.
This script proves both are real, on numbers instead of on the host:

1. **The decision works in both directions** — `a4_precondition.sh` answers `assert` on a quiet host and
   `skip` on a saturated one, including the exact boundary, and refuses to answer at all on a malformed
   argument (so a programming error cannot masquerade as a verdict).
2. **The comparison it guards is not vacuous** — a deliberately slow renderer (`sleep 0.25`) is measured
   over the 100 ms budget by the very same measurement logic and the very same `< 100` comparison A4b
   applies to the real statusline.

Why a separate proof instead of a case inside `test_render.sh`: the un-skip condition is the *host's* load,
which a suite cannot control without touching the machine it runs on. Feeding the decision golden load
values is the honest way to exercise both branches (§11.4.107(10) self-validated oracle).

## Prerequisites

- `bash`, `awk`, `python3` (the measurement helper), and `a4_precondition.sh` beside this file.
- No host state is modified; the only write is a `mktemp` directory, removed on exit.

## Usage examples

```bash
bash scripts/label-sync/render/tests/prove_a4_precondition.sh
# PASS  quiet host (load 0.42 <= 16) => assert: the wall-clock claim IS judged
# ...
# RESULT pass=8 fail=0
```

## Edge cases

- **Boundary** (`16.00` against a ceiling of `16`) must be `assert`; a `skip` there is reported as a failure
  so an off-by-one can never silently widen the skip.
- **Malformed input** must exit `2` with *no* verdict word — asserted explicitly, because an unanswerable
  input that read as `assert` would defeat the precondition.
- **The slow-renderer control** asserts both that the measurement can see a 300 ms renderer and that the
  `< 100` comparison rejects it. If the measurement ever collapsed to a constant, this control fails first.

## Internal behaviour

1. Six decision cases through the real `a4_precondition.sh` (quiet, saturated, boundary, just-over,
   two malformed-input refusals).
2. Writes the same wall/CPU measurement helper the suite uses into a temp dir, plus a stub statusline that
   sleeps 250 ms, and requires the measurement to report ≥ 100 ms and the comparison to reject it.
3. Prints `RESULT pass=<n> fail=<n>`; exit 0 only when nothing failed.

## Related scripts

- `scripts/label-sync/render/tests/a4_precondition.sh` — the decision being proved.
- `scripts/label-sync/render/tests/test_render.sh` — cases A4 (child-CPU work bound) and A4b (wall latency,
  preconditioned).

## Last verified

2026-12-05 — 8/8 PASS on a 16-core host at load ~22 (measured there: statusline 32 ms CPU / 55 ms wall per
invocation, bare `bash -c true` spawn 4 ms CPU / 11 ms wall).
