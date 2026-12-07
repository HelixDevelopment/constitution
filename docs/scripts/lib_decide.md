# lib_decide — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:20:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/lib_decide.sh` (547 lines).
Tests: `tests/jev/`; shared by [`bootstrap`](bootstrap.md) stage 3 and gate
`scripts/gates/cm_jev_detection.sh` clause 7.

## Overview

**ONE** definition of "which llmctl decision infrastructure counts as usable", shared by the
detection bootstrap and the detection gate, "so the two can never disagree about an empty record"
(review r2 I-new-2). That sentence is the entire justification: two implementations of the same
classification always diverge, and the divergence shows up as a gate that passes a record the
bootstrap considers empty.

Classification rules (header lines 4-7):

| Rule | Effect |
| --- | --- |
| a registry service is classified by its **profile** (`labels.profile`, else its name) | the service name is not the identity |
| a profile whose capacity protocol is `jev-verdict` has **no driver** and is **NOT** usable decision capacity | a configured-but-undrivable profile is not capacity |
| a profile whose protocol is **unknown** counts as usable | conservative: it may be live |

The third rule is a deliberate asymmetry. Unknown is treated as possibly-usable so the layer does
not discard real capacity on an unrecognised protocol string; the gate and the bootstrap then agree
on that treatment, which is the point of a single definition.

## Prerequisites

- `bash`, `jq` (a hard dependency; a parse failure prints nothing and returns `1`).
- Sourced, not executed. [`lib_keys`](lib_keys.md) is sourced lazily for `jev_url_host_class`.

## Usage

```sh
. scripts/jev/lib_decide.sh
# functions print TSV on stdout and nothing else
```

## Exit codes / failure contract

Functions return `0` on success and `1` on a parse failure, and on failure they print **nothing**.
That combination is the contract: a caller that sees empty output with `rc 1` knows the answer is
unknown, while a caller that saw empty output with `rc 0` would read it as "no capacity" — a
false-null.

## Edge cases

- Output is TSV on stdout only. Any diagnostic must go to stderr; a function that prints a warning
  to stdout corrupts the parse of every caller.
- A profile whose protocol is unknown is counted usable **by design**. Tightening this to
  "unknown ⇒ unusable" would make the layer discard capacity whenever a protocol string changes;
  the safer direction is to count it and let the live probe decide reachability.
- `jev-verdict` is the exception in the other direction: it has no driver, so no probe can rescue it.

## Internal behaviour

Read the llmctl registry JSON → for each service resolve the profile (label, else name) → look the
protocol up → emit one TSV row per service with the usable flag. No state, no writes.

## Related scripts

- [`lib_keys`](lib_keys.md) — the host-class helper this sources.
- [`bootstrap`](bootstrap.md) — consumer (stage 3 detect-models).
- [`jev-place`](jev-place.md) — consumer (candidate selection).
- `scripts/gates/cm_jev_detection.sh` — the gate that must agree with the bootstrap.

## Last verified date

2026-12-05 — header rules and the empty-output-on-failure contract read at this revision. Not
executed.
