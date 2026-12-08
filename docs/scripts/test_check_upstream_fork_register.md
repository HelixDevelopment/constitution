# test_check_upstream_fork_register.sh — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T15:00:00Z |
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
one), a fixture item database (with row bindings), a fixture register with its citation manifest, a
licence source and a fixture TSV, and runs the checker with `--offline`. No network is used and nothing
outside the scratch directory is touched; the scratch directory is created under `${TMPDIR:-/tmp}` and
removed on exit. A case's needle counts only on a line that is not an `ok` line, because a passing check
prints the same text as a failing one. A mutant whose setup fails is reported as a failed case, never run
against another tree. `CHECKER_UNDER_TEST=<path>` runs the cases against another copy of the checker
(used to record the RED run against the previous checker).

## Usage

```bash
bash scripts/upstream_forks/tests/test_check_upstream_fork_register.sh
```

## Cases

93 cases:

- Golden fixture: PASS-OFFLINE (exit 3, never 0), with the path and anchor controls reported.
- The round-1 reviewer's mutant: a fabricated row with a fabricated item and evidence path (exit 1).
- Evidence: bare file name, range beyond the file, hash differing from a `SHA256SUMS`, file present but
  not tracked, a `~` range (exit 1 each).
- The round-2 reviewer's data mutants D1-D12 (swapped items, an unbound item, a different surface, a
  changed file in a subdirectory, a tampered file with its `SHA256SUMS` line dropped, an undeclared TSV
  row, a deleted row, a moved range, a wrong licence, a reversed range, a glob matching nothing, a `..`
  path): exit 1 each.
- One case per behaviour the round-2 code mutants C1-C12 removed: shared item, duplicate row id, TSV item
  not in the database, field line naming no column, TSV item in the database but bound to no register row (added after the
  paired mutation run showed that check had no case), empty lifecycle state, both negative controls seeing
  a planted needle (BLIND, exit 2), duplicate TSV column, extra cell, Investigation and Reproduction
  mismatches.
- Manifest: an entry no row cites, a duplicate entry, no manifest (exit 1 each). Licence source missing
  for an upstream, `Fork pins` undeclared, a second table header (exit 1 each).
- TSV: a column without a field line, an anchor field not mapped, a lifecycle value outside the set, a
  `security-private` row, a wrong evidence sha256 (exit 1 each).
- Anchor: absent with everything else clean (BLIND, exit 2); absent with a local defect (FAIL, exit 1); a
  vocabulary in an unknown grammar (BLIND); a value only a later anchor version defines is refused by the
  older one (exit 1) and accepted by the newer shape (exit 3).
- Missing database (BLIND, exit 2).
- The round-3 reviewer's code mutants (K1-K21 where a fixture case was missing): a binding to another
  register, two items bound to one row, a NOASSERTION licence classified from its LICENSE text, two
  disagreeing licence sources, ranges starting at line 0 or ending one line past the end, an untracked or
  malformed manifest, a duplicate TSV field line, a one-member or duplicated anchor vocabulary (BLIND), a
  TSV evidence glob (many or one match), a non-github upstream, undeclared or ranged licence sources (a ranged source is not read as a source, K19b), a
  subdirectory file tampered with the manifest regenerated, a tracked file missing from the work tree.
- The round-3 reviewer's data mutants N3b-N15 and the round-4 class "every cited token, whole": fabricated
  `.log`, `.csv` and extended-name evidence items, free text and empty items in an Evidence cell, a
  tampered file whose `SHA256SUMS` line was dropped or written as `./name` or `*name` with the manifest
  regenerated, a TSV upstream that is not its row's upstream, a TSV evidence file without a manifest
  entry, a fork-pin count with a leading zero, a dual licence cell, prose citations (a changed file, a
  fabricated path with and without backticks, a bare file name, a fabricated directory, a dead relative
  link), a second fabricated upstream in a row (N15), an empty licence-source item, and a golden-FALSE
  case: a `SHA256SUMS` cited in prose is hashed and passes (exit 3).

## Exit codes

0 every case passed; 1 at least one case failed; 2 setup failed.

## Related files

- Checker guide: [check_upstream_fork_register.md](check_upstream_fork_register.md)
- Paired mutation run: `docs/qa/third_party_register_2026_12_07/tools/checker_mutations.py` and its
  round-4 output `docs/qa/third_party_register_2026_12_07/runs_round4/checker_mutations.txt` (each checker
  mutant must make this test fail). RED and GREEN of round 4: `runs_round4/red_hermetic_test_vs_round3_checker.txt`,
  `runs_round4/red_n15_hermetic_test_vs_round4_checker_before_n15.txt`, `runs_round4/green_hermetic_test.txt`.
