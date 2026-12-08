# test_check_upstream_fork_register.sh — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T05:26:20Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Cases](#cases)
- [Exit codes](#exit-codes)
- [Related files](#related-files)

Source: `scripts/upstream_forks/tests/test_check_upstream_fork_register.sh`.

## Overview

Hermetic test of `scripts/upstream_forks/check_upstream_fork_register.py`. It builds a throw-away git
repository with a fixture anchor (a §11.4.305 block whose clause (F) uses the same grammar as the real
one), a fixture item database, a fixture register and a fixture TSV, and runs the checker with
`--offline`. No network is used and nothing outside the scratch directory is touched; the scratch
directory is created under `${TMPDIR:-/tmp}` and removed on exit.

## Usage

```bash
bash scripts/upstream_forks/tests/test_check_upstream_fork_register.sh
```

## Cases

- Golden fixture: PASS-OFFLINE (exit 3, never 0), with the path and anchor controls reported.
- The round-1 reviewer's mutant: a fabricated row with a fabricated item and evidence path (exit 1).
- Evidence defects: bare file name, line range beyond the file, hash differing from `SHA256SUMS`, file
  present but not tracked (exit 1 each).
- Register defects: a state differing from the database, a row naming two items (exit 1 each).
- TSV defects: a column without a field line, an anchor field not mapped, a lifecycle value outside the
  anchor's set, a `security-private` row, a wrong evidence sha256 (exit 1 each).
- Anchor: absent (BLIND, exit 2); a vocabulary in an unknown grammar (BLIND, exit 2); a value that only a
  later anchor version defines is refused by the older one (exit 1) and accepted by the newer shape with a
  second state group and a labelled field list (exit 3).
- Missing database (BLIND, exit 2).

## Exit codes

0 every case passed; 1 at least one case failed; 2 setup failed.

## Related files

- Checker guide: [check_upstream_fork_register.md](check_upstream_fork_register.md)
- Paired mutation run: `docs/qa/third_party_register_2026_12_07/tools/checker_mutations.py` and its output
  `docs/qa/third_party_register_2026_12_07/checker_test_mutations.txt` (each checker mutant must make
  this test fail).
