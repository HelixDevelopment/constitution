# owed_accounted.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
Shared check: is a deferred gate of an anchor accounted for (§11.4.227(A))? Sourced; defines `owed_accounted <OWED-id> <deferrals-tsv> <canon-block-file> <root>` and `owed_token_in <CM-name> <file>`. `owed_accounted` exits 0 when exactly one row of the deferrals table carries the OWED id with a `CM-*` name that the canon block names as a whole token, or when no row exists and a retirement record points at an implemented gate plus its paired mutation test. `owed_token_in` is a whole-token match using the shared boundary of [`gate_name_boundary`](gate_name_boundary.md).

## Prerequisites
bash, awk, `grep -E`, sed. Read-only.

## Usage examples
```bash
. scripts/lib/owed_accounted.sh
owed_token_in CM-FOO scripts/gates/cm_foo.sh && echo named
owed_accounted OWED-GATE-150 scripts/gates/gate_ledger_deferrals.tsv /tmp/block.txt "$PWD" && echo accounted
```

## Edge cases
- A block naming only `CM-FOO-BAR` does not account for `CM-FOO` (the earlier `grep -F` substring bug).
- Two rows with one OWED id, or no row and no record, exit 1. A name outside `CM-[A-Z0-9][A-Z0-9-]*` never matches.
- A retirement record whose script or mutation test is missing exits 1.

## Internal behaviour
Sources `gate_name_boundary.sh`; uses `LC_ALL=C grep -E -q`. Test: `tests/gates/test_owed_accounted_lib.sh`.

## Related scripts
[`gate_name_boundary`](gate_name_boundary.md) · [`gate_ledger`](gate_ledger.md)
