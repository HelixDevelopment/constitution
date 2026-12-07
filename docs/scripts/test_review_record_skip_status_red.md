# test_review_record_skip_status_red.sh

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

CON-033 round 3, review R2-F3 (§11.4.3, §11.4.289(E)). A review_record suite whose proof legs could not run
on the host printed a `NOTE: … SKIPPED` line and exited **0**, so every runner that reads exit status counted
it as PASS. That is precisely what hid R2-F2: the R4-CAP legs skip without `podman` and an all-root-owned
chain, and the reviewer mutant RVM-B survived every suite while reporting green.

After the fix: a suite that skips a proof leg names it on a `SKIP: <leg> -- <why>` line and exits **77**
(SKIP); the mutation runner and the sub-clause sweep accept a 77 control, say which suites skipped, and count
a mutant as killed only when a suite's status **DIFFERS** from the control's — exiting 77 (SKIP, not PASS)
when every mutant is killed but the control skipped legs.

This suite is the meta-test of that whole mechanism.

## Prerequisites

- `bash`, `python3`, and the sibling suites it drives: `test_review_record_gate_authority_r4_regression.sh`,
  `test_review_record_subclause_cases.sh`, `test_review_record_gate_authority_r2_regression.sh`, and the
  runner `test_review_record_gate_authority_mutations.sh`.
- A deliberately failing `podman` and `setfacl` placed first on `PATH` for the K cases — the suite builds
  them itself; no real `podman` is needed.
- The file declares `fastcycle-timeout-s: 600` in its header (the runner reads it) because K1–K3 each re-run
  a full sibling suite.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_skip_status_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check passed. |
| `1` | A check failed. |
| `2` | Setup error. |

The `77` values appear only **inside** the suite's assertions (children exiting 77), never as this file's own
status. That distinction is the point: this suite asserts that 77 is produced and correctly interpreted; it
does not itself skip.

## Internal behaviour

| Case | Drives | Expected |
| --- | --- | --- |
| **K1** | r4 with `podman` unavailable | exits `77`, names `R4-CAP-needle` and `R4-CAP1..R4-CAP7` on SKIP lines, fails no check, ends with `SKIP reason=proof_legs_skipped` |
| **K2** | subclause_cases with `setfacl` refused | exits `77`, names `G-T-LEAF-NO-ACL` and `G-T-DIR-NO-ACL` |
| **K3** | r2 with `setfacl` refused | exits `77`, names `T-ACL` |
| **K4** | the full-suite runner's judge | reads that exit as SKIP with reason `proof_legs_skipped`, never PASS |
| **M1** | mutation runner over stand-in suites (one always 77) | exit `77`, every mutation KILLED, the skipping suite named |
| **M2** | same, but no suite tells a mutant apart | the mutant SURVIVED — exit `1` (a 77 is not a kill) |
| **M3** | a control suite exiting `1` | `control mirror is RED`, exit `1` |
| **M4** | every stand-in green on control, `1` on mutant | exit `0` |

The M cases drive the REAL runner in a scratch copy of the tests tree whose suites are replaced by stand-ins
— allowed because this is a test of the runner's own control logic (§11.4.289(C)(2)). The K cases run the
REAL suites.

## Edge cases

- The K cases assume the sibling suites honour the SKIP convention; if one is edited to exit `0` on a skip,
  this suite fails while that suite still looks green — which is the desired direction.
- Placing a fake `podman`/`setfacl` first on `PATH` is a process-wide effect for the child only; a suite that
  hard-codes an absolute tool path would not be affected and the corresponding K case would fail.
- The suite does not cover the sweep's own 77 handling; that is `test_sweep_review_record_subclauses_red.sh`
  (its S6/S7 cases).

## Related scripts

- `test_review_record_gate_authority_mutations.sh` — the runner whose control logic M1–M4 test.
- `test_sweep_review_record_subclauses_red.sh` — the sweep's counterpart (S6, S7).
- `test_review_record_gate_authority_r4_regression.sh`, `test_review_record_subclause_cases.sh`,
  `test_review_record_gate_authority_r2_regression.sh` — the suites whose real SKIP behaviour K1–K3 assert.
