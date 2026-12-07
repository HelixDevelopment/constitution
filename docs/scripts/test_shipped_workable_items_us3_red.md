# test_shipped_workable_items_us3_red.sh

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

T103 round-1 review remediation (finding R1-I8, §11.4.108 SOURCE-green / ARTIFACT-absent). The US3 seam
subcommands `intake-match` (T098) and `closure-check` (T095/T097) landed in Go **source**, and every Go test
passed — but every one of those tests builds a FRESH binary (the BOB-188 lesson applied to tests), so none of
them exercised the **shipped, tracked, canonical binary**
`constitution/scripts/workable-items/bin/workable-items` that production callers resolve FIRST.

The shipped binary was last rebuilt at T044, before T095/T097/T098, so `intake-match` answered
`unknown subcommand` and `report_item.sh` **silently fell back** to a direct `add` for every Bug report —
minting a new id for every recurrence, the exact defect T098 exists to close, with nothing in the log saying
dedup was skipped. That is the canonical §11.4.108 ARTIFACT→RUNTIME gap: source green, artifact stale,
runtime silently degraded.

## Prerequisites

- `bash`, `grep`, and the tracked binaries:
  `constitution/scripts/workable-items/bin/workable-items` and
  `constitution/scripts/reporting/report_item.sh`.
- The binary must be executable; the suite exits `1` with `shipped binary missing/not executable` otherwise.
- Canonic root is resolved from this test's own location, three levels up (CON-097), never as
  `<consumer root>/constitution`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_shipped_workable_items_us3_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks hold: the shipped binary recognises both subcommands, and `report_item.sh` logs a greppable notice when `intake-match` is unavailable. |
| `1` | Any check failed, or the shipped binary is missing/not executable. |

Only two codes exist; there is no SKIP and no BLIND. Because a stale binary is the defect being guarded, a
missing binary is reported as `1` rather than an infrastructure error.

## Internal behaviour

- **Control needle (§11.4.273).** Before trusting the absence of `unknown subcommand` for `intake-match`, the
  suite invokes a deliberately bogus subcommand (`t103-no-such-subcommand-needle`) and requires the binary to
  print `unknown subcommand`. Without that, "no `unknown subcommand`" could mean the binary prints nothing at
  all.
- Check 1 asserts that `intake-match` produces either something other than `unknown subcommand` or a usage
  refusal naming `--report`. A usage refusal is the correct answer for a bare subcommand invocation, so the
  assertion accepts both shapes.
- Check 2 asserts `report_item.sh` logs an explicit, greppable notice when `intake-match` is unavailable or
  fails for a Bug report, instead of falling back silently.
- Both invocations are read-only: no report is created, so the real registry/db is not touched.

## Edge cases

- The suite proves the *shipped* binary's subcommand surface, not that `intake-match` dedups correctly — the
  behavioural contract lives in the Go tests and in the reporting path.
- If the canonical binary is a wrapper script rather than a compiled artifact, the check would pass even when
  the wrapped binary is stale. UNCONFIRMED: whether the tracked path can ever be a wrapper.
- `report_item.sh`'s notice wording is matched by a greppable pattern; a rewording that keeps the meaning would
  fail this suite until updated.

## Related scripts

- `test_sibling_search_check_red.sh` — the Go/shell pair for the other US3 seam subcommand (`closure-check`'s
  sibling artefact), following the same "shipped binary must know the subcommand" discipline.
- `run_all.sh` — executes this suite.
