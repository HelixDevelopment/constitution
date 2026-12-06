# `scripts/label-sync/render/tests/a4_precondition.sh` — the A4b host-saturation decision

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:30:00Z |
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

`test_render.sh` case **A4b** measures the statusline renderer's user-facing wall-clock latency (20
invocations, average under 100 ms — the product claim, because the failure mode of a statusline hook is
latency, not incorrectness). Wall-clock latency on a shared host is dominated by scheduling delay, so the
claim may only be judged when the host is not saturated. This script is that decision, isolated so it can
be proved on golden values instead of only being observed on whatever host ran the suite
(CON-668 / CON-661 D16).

It answers exactly one question and prints exactly one word:

| stdout   | meaning                                                                        |
|----------|--------------------------------------------------------------------------------|
| `assert` | load ≤ ceiling: a newly spawned process is not queued, so the claim IS judged    |
| `skip`   | load > ceiling: per-process latency is noise, so the claim is NOT judged here    |

Exit is `0` for both answers and `2` for a malformed argument, so a programming error can never be read
as one of the two verdicts.

## Prerequisites

- `bash`, `awk`. No host access: the caller measures the load and passes it in, which is what makes the
  decision testable off-host.

## Usage examples

```bash
bash scripts/label-sync/render/tests/a4_precondition.sh 0.42 16     # -> assert
bash scripts/label-sync/render/tests/a4_precondition.sh 33.01 16    # -> skip
bash scripts/label-sync/render/tests/a4_precondition.sh 16.00 16    # -> assert (inclusive boundary)
bash scripts/label-sync/render/tests/a4_precondition.sh nope 16; echo $?   # -> 2, no verdict word
```

`test_render.sh` calls it as
`a4_precondition.sh "$(awk '{print $1}' /proc/loadavg)" "${LABEL_SYNC_RENDER_LOAD_MAX:-$(nproc)}"`.

## Edge cases

- **Exact boundary** (`load == ceiling`) is `assert`: the comparison is `<=`, and its proof pins that so
  the boundary cannot drift by an off-by-one.
- **Decimal loads** are compared in hundredths (`awk`), so no floating-point tool is needed and
  `16.01` is correctly over a ceiling of `16`.
- **Non-numeric load, an empty argument, a non-integer ceiling, or a ceiling of `0`** all exit `2` and
  print no verdict word.
- A ceiling of `0` is refused rather than answered, because it would make every host look saturated.

## Internal behaviour

1. Validate both arguments with shell pattern matches (no `[` arithmetic on unvalidated input).
2. Convert the decimal load to hundredths with one `awk` call.
3. Compare against `ceiling * 100` and print the single verdict word.

## Related scripts

- `scripts/label-sync/render/tests/test_render.sh` — the suite whose A4/A4b cases this decision gates.
- `scripts/label-sync/render/tests/prove_a4_precondition.sh` — the golden-good / golden-bad /
  negative-control proof of this decision and of the comparison it guards.
- `scripts/label-sync/render/statusline.sh` — the renderer being measured.

## Last verified

2026-12-05 — `prove_a4_precondition.sh` 8/8 PASS: quiet host, saturated host, boundary, just-over,
malformed-load refusal, zero-ceiling refusal, and a 300 ms stub renderer rejected by the same `< 100`
comparison A4b applies.
