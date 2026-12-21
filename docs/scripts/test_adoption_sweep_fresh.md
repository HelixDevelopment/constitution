# test_adoption_sweep_fresh.sh — the adoption gate produces its own fresh sweep result and refuses a stale or forged one

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-21 |
| Last modified | 2026-12-21T07:26:13Z |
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

`scripts/gates/wiring_sweep_result.tsv` used to be a tracked file. It is the measurement of ONE tree state, so it was stale as soon as
the tree moved and it never refreshed (the sweep writes nothing without `--result`). It is now untracked and ignored. This test proves
the replacement: `wiring_sweep_produce` (in `scripts/gates/lib/wiring_sweep_precondition.sh`) runs the real sweep into a scratch path and prints
its fingerprint, and the adoption gate (`cm_dependency_adoption_admitted.sh`) judges that fresh result, never a copy it finds lying around.

Checks: TA producer works; TB forged ALLOW with a wrong fingerprint refused; TC one-character-tampered fingerprint refused; TD ALLOW with no
fingerprint row refused; TE result with no verdict row refused; TF negative control (ALLOW plus the exact fingerprint admitted); TG the file is
untracked, ignored, and the adoption gate works with it absent and creates none; TH the producer fails closed (sweep exit 1, empty result, missing script).

## Prerequisites

`bash`, `git`, a tree with `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh` (the real sweep runs, about 35 s, so the member is heavy).

## Usage examples

```sh
sh scripts/gates/test_adoption_sweep_fresh.sh
```

## Exit-code contract

0 all checks PASS; 1 at least one FAIL; 2 the test cannot run.

## What a FAIL means, and the top three causes

1. TB to TE FAIL: `dr_adopt` admitted a result the current tree did not produce (the stale-result hole is back).
2. TG FAIL: the result file was added to the index again or the `.gitignore` entry was removed.
3. TA or TH FAIL: `wiring_sweep_produce` accepts a doubtful run (it must REFUSE on any doubt).

## How §1.1 proves it is not decoration

Written RED first: before the implementation TA failed with `wiring_sweep_produce: not found` and, with TA bypassed, TB to TE failed because the
register admitted forged, tampered, fingerprint-less and verdict-less results while TF (control) passed.

## Control-needle aspect (§11.4.201(7)(b))

TF is the positive control (a correct result is admitted), TB to TE the negatives, so a refusal is never read from an instrument that refuses everything.

## Internal behaviour

Everything runs against scratch files made with `mktemp -d`; the real tree is only read. The git environment variables are scrubbed first.

## Related scripts

`scripts/gates/lib/wiring_sweep_precondition.sh`, `scripts/gates/lib/dependency_register.sh`, `scripts/gates/cm_dependency_adoption_admitted.sh`,
`scripts/gates/cm_unreferenced_gate_bound_or_retired.sh`, `scripts/gates/test_wiring_sweep_precondition.sh`.

## Last verified date

See the round mainfix report (2026-12-21).
