# cm_jev_bootstrap_idempotent_mutation_test.sh — the §1.1 proof that the Jev bootstrap is wired, idempotent, and cannot recurse

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:30:00Z |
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

The paired mutation for `cm_jev_bootstrap_idempotent.sh` (`CM-JEV-BOOTSTRAP-IDEMPOTENT`, §11.4.281).
The gate asserts three things about `scripts/jev/bootstrap.sh` and its post-update wiring: it is
**invoked** from the hook, a second run is a byte-stable no-op, and a nested start is refused.

Four mutations, each with its own recorded failure message:

| Id | Mutation | What it proves |
| --- | --- | --- |
| `A` | delete the invocation marker block from a sandboxed copy of `post_update_hook.sh` | the gate really requires the hook wiring — `MUTATION A SURVIVED: hook invocation block deleted yet gate passed — bluff gate` |
| `B` | corrupt one marker-guarded file between the two fixture runs | digest discrimination is real: the gate compares digests, and a deliberately non-idempotent stub run must be detectable by the same mechanism |
| `C1` | start the gate with `JEV_BOOTSTRAP_NESTED` set | a nested start must exit `2` "nested" and **never run bootstrap** (the run count is asserted, not just the exit code) |
| `D` | a no-op bootstrap | a bootstrap that does nothing is not accepted as idempotent success |

`C1` is the recursion guard, and it is checked by counting invocations in `"$SBX/c1.count"` rather
than trusting the exit status — the difference between "it said no" and "it did nothing".

`D` is the subtle one: an idempotent second run and a bootstrap that never does anything produce the
same observable output, so the gate must distinguish them.

## Prerequisites

`bash`, `jq`, `python3`, `mktemp`, the gate, `scripts/jev/bootstrap.sh` and
`scripts/post_update_hook.sh`. `jq`/`python3`/`mktemp` are preflighted: an absent one is
`cannot determine` (`rc 2`), never a pass or a false RED. A GREEN run on the genuine state is required
first — otherwise `SETUP FAILURE: gate not GREEN on genuine state`, exit `2`.

## Usage examples

```bash
bash scripts/gates/cm_jev_bootstrap_idempotent_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `PASS: cm_jev_bootstrap_idempotent.sh genuinely discriminates (GREEN genuine / RED mutated)` |
| `1` | `FAIL: mutation test detected a bluff gate` — a `MUTATION X SURVIVED` line above names which |
| `2` | cannot determine: a required tool is missing, or the gate was not GREEN on the genuine state |

House convention including `2`, and note the double duty: `2` is both "missing tool" and "baseline was
not green", and both mean *cannot determine* rather than evidence either way.

## What a FAIL means, and the top three causes

1. **`A` survived** — the hook wiring is gone but the gate passes, so a fresh clone never bootstraps
   the decision layer and nothing notices. This is the §11.4.281 `configured ≠ in use` gap.
2. **`C1` survived** — a nested start runs the bootstrap anyway. Recursion here means a hook that
   triggers a pull that triggers the hook; the invocation count is the only place that shows.
3. **`D` survived** — a no-op bootstrap is accepted. Idempotence then proves nothing about the first
   run actually doing work.

## Related scripts

- `scripts/gates/cm_jev_bootstrap_idempotent.sh` — the gate.
- `scripts/jev/bootstrap.sh`, `scripts/post_update_hook.sh` — the bootstrap and its wiring seam.
- `scripts/gates/cm_jev_detection_mutation_test.sh`, `cm_jev_wiring_mutation_test.sh`, `cm_jev_token_reduction_mutation_test.sh` — the rest of the Jev family.
- `Constitution.md` §1.1, §11.4.281, §11.4.279.

## Last verified

2026-12-05T04:30:00Z — read directly from `scripts/gates/cm_jev_bootstrap_idempotent_mutation_test.sh`
(lines 1–25 and the tail). Not executed here.
