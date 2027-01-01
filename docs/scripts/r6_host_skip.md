# r6_host_skip.py and test_r6_host_skip_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-22 |
| Last modified | 2026-12-22T00:00:00Z |
| Status | active |

## Purpose

`scripts/fastcycle/tests/r6_host_skip.py` classifies one run of a mutant (or control) of
[test_fastcycle_r6_mutations.sh](test_fastcycle_r6_mutations.md) as CAUGHT, SKIPPED(host-topology) or SURVIVED
(§11.4.3 / §11.4.69). A mutant is SKIPPED only when ALL hold: the oracle exited 0; no cell of the wanted name ran
(`ok`/`NOT ok`); the oracle printed its own `SKIP [<cell>] ... [reason=topology_unsupported|hardware_not_present]` for the
wanted cell (combined groups like `[R12WALK-f755/-f1777/-fmid]` and globs like `[R14ACL-*]` are expanded); and the
UNMUTATED replica skips exactly the same cells. A timeout, crash, other failure, a ran-and-passed cell, an open reason
code, or a differing baseline is SURVIVED. Controls use `classify_control` (same cell rules, no baseline).

## Usage

Imported by the runner; never run alone. `test_r6_host_skip_red.sh` (no arguments, python3 only, exit 0 on success)
holds golden-true/golden-false cases, a glue test that loads the runner's real code path, and paired mutations of the
classifier. The runner exits 77 with `ALL-SKIPPED` when nothing but skips remain.
