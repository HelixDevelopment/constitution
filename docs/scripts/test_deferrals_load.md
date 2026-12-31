# test_deferrals_load.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases](#cases)
- [Related scripts](#related-scripts)

## Overview
Test of `scripts/gates/lib/deferrals_load.sh` (the deferral registry loader of speed wave S8) and of the four gates that read through it. It is executed, never sourced. Exit 0 only when every case holds.

## Prerequisites
bash, awk, find, sort, git, mktemp. All scratch is under one `mktemp -d` root removed on exit. The L12 cases copy `scripts/gates` (about 13 MB) into that root and run three gates there, `nice -n 15`.

## Usage examples
```bash
nice -n 15 tests/gates/test_deferrals_load.sh
```

## Cases
- L1-L3: byte-identity of the baseline, C-locale fragment order independent of creation order, comment and blank dropping, no fusing of a newline-less baseline.
- L4-L5: BLIND only without a baseline file and a fragment row; empty `deferrals.d` next to a baseline is exit 0.
- L6-L8: control needle, real tree, three paired mutations of a loader copy.
- L9: a two-branch merge conflicts on the shared file and merges clean as fragments.
- L10: header-only and empty baselines are legal (exit 0).
- L11: an unreadable or symlinked fragment gives exit 2 with a message on stderr.
- L12: with a symlinked fragment in a fixture copy of the gates, the ratchet, reconciled, unreferenced and antimess gates each exit 2 and show the loader message.
- L13: the `--fingerprint` of the unreferenced-gate sweep is identical across two runs.

## Related scripts
[`deferrals_load`](deferrals_load.md) · [`cm_gate_ledger_ratchet`](cm_gate_ledger_ratchet.md)
