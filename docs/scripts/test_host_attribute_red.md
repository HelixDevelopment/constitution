# test_host_attribute_red.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T14:26:59Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
  - [The `77` environment-gap SKIP (CON-100)](#the-77-environment-gap-skip-con-100)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T142 RED test (SpecKit-004 "fast-dev-cycles", User Story 6, `plan.md` task T-F02, contract
`host-resource-attribution.md` **HR-001** / **HR-002**) for `host/host_report.py attribute`'s full per-consumer
report shape.

Three assertions, per `tasks.md` T142's own line:

1. **Golden-bad** — a **hand-entered figure is rejected by the schema**: a measured numeric value with no evidence
   object (or a malformed one) is refused by the tool's own `validate_attribution_doc()` validator. The contract's
   C-004 rule, quoted: *"Every numeric or classifying value cites an `EvidencePath` ... or is `UNMEASURED` with
   `missing_instrument`"*.
2. **Empty consumer → reported zero with its path** — never `UNMEASURED`, never silently omitted. A root that
   genuinely holds nothing is a **real zero** (HR-001), which is a different fact from "we could not measure it".
3. **Negative control** — a **measured** (non-empty) consumer passes the same validator cleanly.

**Producer ≠ Verifier (§11.4.240).** `validate_attribution_doc()` is exercised via **direct import** — a pure
function on an in-memory dict this test constructs itself. The test never depends on `host_report.py`'s own
`attribute` measurement pipeline to build the golden-bad / negative-control fixtures; **only assertion (2)** drives a
real `attribute` invocation. That split is deliberate: the validator can be judged without trusting the pipeline that
would feed it.

## Prerequisites

- `bash`, `python3`.
- `$FC/host/host_report.py` present — its absence is reported as `RED: host_report.py absent at <path>` followed by a
  failing assertion, **not** as a BLIND.
- A writable scratch directory (`mktemp -d`).
- Path depth: `HERE` → `FC_ROOT` → `REPO_ROOT` is resolved relative to the script's own location.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_host_attribute_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every assertion held; `SUMMARY pass=N fail=0 skip=0`. |
| `1` | At least one assertion failed; `SUMMARY pass=N fail=M skip=K`. |
| `77` | No assertion failed, but at least one `attribute` assertion could not be evaluated on this host because the **exclusive-bytes measurement instrument is absent** — the last non-empty line is `SKIP reason=hardware_not_present` and `SUMMARY` carries `skip=K` (a real SKIP, never a PASS: the needle never ran, so nothing was proved). |

There is **no `2`, `3` or `4`**, and `77` is only ever a SKIP, never a PASS. In particular the **tool's
absence is `exit 1`, not `4`** — a missing `host_report.py` is reported as a failing assertion
(`bad "host_report.py exists"`) rather than as BLIND. That is defensible for a RED baseline (the tool is
*expected* to be absent, and the RED assertion is precisely "it is not there yet"), but it means a genuinely broken
checkout and a correctly-absent tool produce the same status.

### The `77` environment-gap SKIP (CON-100)

`host_report.py attribute` runs its own exclusive-bytes **control needle** first and, when the needle cannot run at
all, refuses the whole run with `EXIT_NEEDLE(3)` and writes no result file (contract "Exit codes": *3 needle
failed (no result file)*). Two of those refusals describe the **host**, not this product:

- `btrfs_binary_unavailable` — the `btrfs` binary is not installed;
- `btrfs_filesystem_du_failed: ... not a btrfs filesystem` — the needle scratch volume is not btrfs.

Counting them `FAIL` (what CON-100 reported) makes a green suite impossible on such a host and asserts a defect that
does not exist — the **§11.4.201(1) false-positive refusal**, in the test rather than in a guard. They are therefore
a SKIP with a code from the closed **§11.4.69** set, reported through the runner's own SKIP status: the last
non-empty line is `SKIP reason=hardware_not_present` and the exit status is `77`, which
`scripts/run_full_suite.sh` and `scripts/fastcycle/tests/run_all.sh` both count on a separate line and never as a
PASS.

The class is deliberately **narrow** and is checked in **both directions** by a self-check assertion at the top of
the script: a needle that *ran and disagreed with itself* (`needle_mismatch_unshared`,
`needle_mismatch_reflinked`), `reflink_unsupported`, or any other needle failure stays a hard **FAIL**, so the skip
can never hide a real instrument or product defect (§11.4.201(1) and (2) are the same obligation). A `FAIL`
dominates a `SKIP`: `exit 1` is returned whenever any assertion failed, whatever else was skipped.

## Internal behaviour

- Assertions (1) and (3) run inside a **single `python3 - <dir> <<'PYEOF'` block** that imports `host_report` via
  `importlib.util` from the given `host` directory, then calls `validate_attribution_doc()` on dicts the test builds.
  Pairing them in one block is what makes the negative control meaningful: the same validator, the same process, two
  opposite verdicts.
- The **golden-bad** fixture is a numeric value with **no evidence object**, plus a **malformed** evidence object.
  The malformed variant matters — a validator that only checks for the *presence* of an `evidence` key would pass the
  second case.
- **Assertion (2)** is the only one driving the real pipeline: it runs `attribute` for an **empty consumer** and
  requires `exit 0` **plus an output file**, then that the reported value is **zero with its path**. Both halves are
  required — a zero with no path is an unlocated measurement.
- A later block (`T153 B4`) repeats the shape for an **absent root**, so "consumer exists but is empty" and "consumer
  root does not exist" are distinguished rather than collapsed into one zero.
- Every `attribute` assertion first consults `env_gap_code <stderr>`: an absent `btrfs` binary or a non-btrfs needle
  volume is an environment gap and is reported as the `77` SKIP (above); every other non-conforming result — wrong
  exit code, missing output file, a needle that ran and disagreed — stays a `FAIL`.

## Edge cases

- The absent-tool path is `exit 1`, so a gate cannot use this file to tell "T142 has not landed" from "the tool
  regressed". Only the `RED:` line distinguishes them.
- The empty-consumer case asserts a **real zero**. On a filesystem where the chosen root genuinely holds something
  (a shared temp dir, a root that later gains content), the assertion flips for an environmental reason — the fixture
  root must be one the test controls.
- `validate_attribution_doc()` is imported **by path**, so a refactor that moves the module or renames the function
  makes the import fail inside the Python block, and the failure surfaces as an import traceback rather than as a
  clean assertion.
- `UNCONFIRMED:` whether HR-002's evidence-object schema enumerates the permitted `EvidencePath` kinds; the
  golden-bad fixtures exercise presence and shape, not kind validation.
- The `T153 B4` block is a later addition inside a T142 file — a reader looking for T153 coverage should know it is
  here rather than in a `test_t153_*` file.

## Related scripts

- `scripts/fastcycle/host/host_report.py` — `attribute` and `validate_attribution_doc()`.
- `specs/004-fast-dev-cycles/contracts/host-resource-attribution.md` — HR-001, HR-002, and C-004's evidence rule.
- `scripts/fastcycle/tests/test_fc_timer_golden_output.sh` — the sibling RED baseline whose "instrumentation must not
  change a verdict" rule shares this file's evidence discipline.
