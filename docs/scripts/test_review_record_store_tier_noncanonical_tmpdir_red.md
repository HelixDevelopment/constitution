# test_review_record_store_tier_noncanonical_tmpdir_red.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2027-01-01T10:32:29Z |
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

RED-first regression for CON-033 review R5-F2: the store-tier suite must give the **same verdicts** when
`TMPDIR` is a NON-canonical path (one containing a `"."` or `".."` component). Before the fix, the tier
reason string names the *resolved* path, so cases E2/E2b/L1/L2 of
`test_review_record_store_tier_all_entries_regression.sh` FAILED there — the tier said `capability` while the
reason pointed at a path the case never built.

This is the smallest suite in the group (about 24 lines) and is a **wrapper**: it sets an unusual `TMPDIR`
and re-runs the sibling suite, rather than testing the tier itself.

## Prerequisites

- `bash`, and the sibling suite `test_review_record_store_tier_all_entries_regression.sh` beside it.
- A writable temp base (`${TMPDIR:-/tmp}`); if the base is missing or unwritable the wrapper exits `77` with
  `SKIP reason=topology_unsupported` rather than failing.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_store_tier_noncanonical_tmpdir_red.sh
```

What it actually invokes:

```bash
out=$(TMPDIR="$W/sub/../." bash "$SUITE" 2>&1); rc=$?
```

i.e. the sibling suite is re-run with `TMPDIR` spelled through `sub/..` and a trailing `/.`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The sibling suite exited `0` under the non-canonical `TMPDIR` and printed no `FAIL` line. |
| `1` | It did not: either a non-zero rc or a `^FAIL` line (both reported in the message). |
| `2` | `mktemp -d` failed — scratch dir unusable inside the chosen base. |
| `77` | SKIP, two causes, both `reason=topology_unsupported`: the top-level temp base is missing or unwritable; or the sibling suite itself exited `77` AND printed its own line `SKIP: the chain above … reason=topology_unsupported` (the `TMPDIR` chain has a group/other-writable ancestor, so the capability controls cannot hold). |

Two things are checked, not one: the rc **and** the absence of a `^FAIL` line. The sibling suite ends with
`[ "$FAIL" -eq 0 ]`, so a `FAIL` line with a zero rc is possible only if the suite is edited — the belt-and-
braces check catches exactly that edit.

## Internal behaviour

- The wrapper creates `$W` with mode `0700`, `mkdir -m 0700 "$W/sub"`, then defines `NC="$W/sub/../."` and
  exports it as `TMPDIR` for the child. Nothing is mutated in the child's tree.
- Only the LAST THREE lines of the child's output are echoed (`| tail -3`), so a failure message from a deep
  case is visible while the full log is discarded. That makes a `1` result harder to diagnose than a direct
  run of the sibling suite.
- `chmod 0700 "$W"` matters: a world-readable temp base changes the tier's ACL answer for every case.

## Edge cases

- The non-canonical shape is exactly `..` plus `/.`; a symlinked `TMPDIR` (the other common non-canonical
  form, and the one a macOS `/var` → `/private/var` setup produces) is **not** exercised. Whether that shape
  regresses is UNCONFIRMED by this suite.
- Because it is a wrapper, a failure here always implicates the sibling suite; running that suite directly
  under the same `TMPDIR` is the diagnostic step.
- A child exit `77` is a SKIP of this wrapper only when the child also printed its own chain-skip line
  (`^SKIP: the chain above .* reason=topology_unsupported$`); any other `77` (no such line, a different cause) is a
  FAIL (`1`), never a SKIP. Covered by cases W1-W3 of `test_review_record_skip_status_red.sh`.

## Related scripts

- `test_review_record_store_tier_all_entries_regression.sh` — the suite this wrapper re-runs with a modified
  `TMPDIR`.
- `test_review_record_gate_authority_r4_regression.sh` — the `podman`-dependent tier suite with the same
  path-resolution assumptions.
