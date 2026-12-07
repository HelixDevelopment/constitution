# batch_bisect.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:42:00Z |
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

`batch_bisect.py` takes a **batch of related changes**, applies them together, and determines which change is
responsible for a gate failure — by bisection where the failure is monotone, by exhaustive isolation where it
is not.

It exists because validating a batch and then validating each change one at a time in a fixed order wastes
gate invocations: with `n` changes, bisection finds the same culprit in `O(log n)` gate runs rather than `n`.
Because the tool's output is a *batch outcome*, the exit code reports that outcome — never whether bisection
itself ran correctly. A `FAIL` batch still writes its full result: the per-change verdicts and the culprit
list are exactly what an operator needs after a failure.

Plan.md T-C06; tasks.md T072; SC-002, FR-005. Guard: `tests/test_batch_bisect_red.sh` (T056), whose header
is the authoritative wire format (no `contracts/*.md` file names T-C06).

## Prerequisites

- `python3`, a git-usable filesystem, a `--base-tree` (an unpatched copy at the batch's base), a `--patches`
  directory with one patch file per change, and a `--gate` script with the house
  `sh gate.sh <target>` → exit `0` PASS / `1` FAIL convention.
- A `batch.json`: `{"batch_id": ..., "changes": [{"change_id", "target_file", "patch"}, ...]}`.

## Usage examples

```bash
python3 scripts/fastcycle/gates/batch_bisect.py run \
  --batch batch.json --base-tree tree/ --patches patches/ \
  --gate gate.sh --out result.json
```

## Exit codes

| Code | Meaning | `result.json`? |
| --- | --- | --- |
| `0` | `batch_verdict: PASS`. | written |
| `1` | `batch_verdict: FAIL` — and bisection still ran, so `culprits` is populated. Also a `--determinism-check` mismatch. | written on FAIL |
| `2` | Usage/config error: bad `--batch` JSON, missing `--base-tree`/`--patches`/`--gate`, a duplicate `change_id`, or a change naming a patch absent from `--patches`. | **not** written |
| `3` | Self-test failed — the **control needle** did not hold: the *unpatched* base tree must itself PASS the gate, and it did not, so the gate/corpus combination is untrustworthy this run. | **not** written |
| `4` | `BLIND` — the disposable tree could not be built or read (filesystem failure). | **not** written |

The row to internalise: **`3` is not "the batch is broken".** `3` says *the instrument is broken* — a gate
that fails on an unpatched tree is catching something other than the batch, and every per-change verdict it
would produce is noise. Reporting `3` as a failing batch misattributes a gate defect to the changes.

## Internal behaviour

- **The algorithm is deliberately not the reference bisector's.** The fixture oracle
  (`tests/lib/bb_ref_bisect.py`) isolates culprits exhaustively, which is right for proving fixtures and
  irrelevant for search efficiency; the real tool bisects and falls back to exhaustive only when the failure
  is not monotone, recording which mode it used in `bisection_mode`.
- The base tree is disposable: each trial builds a fresh tree from `--base-tree` plus a subset of patches, so
  one trial cannot contaminate the next.
- `gate_invocations` is reported, which is the measurement that makes "bisection saved work" checkable
  rather than asserted.
- `--determinism-check` re-runs and diffs the canonical body; the mismatch reuses exit `1` exactly as the
  sibling `catchset_compare.py` does.

## Edge cases

- **One change in the batch** — bisection degenerates to a single trial; the result still records
  `bisection_mode`.
- **A patch that does not apply to the base tree** is a usage error (`2`), because no honest subset exists.
- **A non-monotone failure** (apply A+B fails, A alone passes, B alone passes) falls back to exhaustive and
  reports the combination rather than pinning one change.
- **Two changes sharing a `target_file`** are legal; they are applied as a set like any other subset.

## Related scripts

- `catchset_compare.py` — the sibling gate-configuration harness; same `1`-on-finding convention, and CS-003
  plays the same baseline-sanity-needle role there as this tool's control needle.
- `gate_audit.py` — decides whether a gate being removed actually had coverage to lose.
- `scripts/fastcycle/lib/triple_harness.sh` — the runner the guard test uses.
