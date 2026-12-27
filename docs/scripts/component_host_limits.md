# scripts/host_limits — host-dependent literal scanner component

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Entry points](#entry-points)
- [Usage](#usage)
- [Inputs and outputs](#inputs-and-outputs)
- [Tests](#tests)
- [Honest limits](#honest-limits)
- [Related guides](#related-guides)

## Overview

`scripts/host_limits/` contains the scanner behind the `CM-HOST-LIMITS-DERIVED` gate. `scan_host_literals.py`
finds literals whose correct value depends on the host (memory floors, RAM fractions, heap sizes, worker and
thread counts, timeouts and sleeps, load and PSI thresholds, disk floors, retry counts, batch sizes) in
tracked first-party source. Submodules are not scanned and are reported as out of scope. Each hit is classed
`derived`, `override`, `annotated` or `literal` (the candidate defect); a number that stands in for a failed
measurement is a `fallback` kind.

## Entry points

| File | Role |
| --- | --- |
| `scan_host_literals.py` | the scanner and gate engine |
| `test_scan_host_literals_base.py` | unit test of its base-ref helpers (`legacy_keys`, `base_counts`) |
| `test_gate_sweep_seam.sh` | proves the gate is wired into the sweep |

The gate wrapper and its paired test are `scripts/gates/cm_host_limits_derived.sh` and
`scripts/gates/cm_host_limits_derived_mutation_test.sh` ([guide](cm_host_limits_derived.md)).

## Usage

```bash
scripts/host_limits/scan_host_literals.py [--root DIR] [--tsv OUT] [--summary] [--write-baseline OUT]
scripts/host_limits/scan_host_literals.py --gate --baseline FILE [--root DIR] [--base-ref REF]
scripts/host_limits/scan_host_literals.py --selftest
```

A line may be annotated with a comment `host-limit: <class> <reason>` where class is one of `derived`,
`override`, `constant`, `test-fixture` and the reason has at least two words.

## Inputs and outputs

- Input: the working tree; in gate mode a baseline multiset (`path`, `kind`, `text`, `count`) given with `--baseline`. The
  scanner has no default: `--gate` without `--baseline` gives BLIND (baseline missing), exit 2. The default
  `config/host_limits/baseline.tsv` belongs to the wrapper `scripts/gates/cm_host_limits_derived.sh`.
- Output: a table written to `--tsv`, a summary, or a gate verdict. Exit 0 PASS or table written, 1 FAIL
  (a new literal, a stale baseline row, a ratchet that grew, a literal not pre-existing at `--base-ref`, or a
  truncated line), 2 BLIND (a needle failed, the corpus is empty or unreadable, the baseline is missing),
  64 usage. It is read-only except for the files named by `--tsv` and `--write-baseline`; no network.

## Tests

`test_scan_host_literals_base.py` (unit; it uses a stub `git`, which is legal in a unit test) and
`test_gate_sweep_seam.sh` are `default` tier entries in `config/full_suite_manifest.tsv`. The integration layer
is the gate's mutation test, which runs real git repositories.

## Honest limits

- The scanner sees inline literal shapes. A literal moved into a variable (`PB=30; timeout "$PB"`) is not seen
  at its use, so a shrinking baseline is not by itself evidence of derivation.
- The scanner's header discloses its known false negatives (for example a `case` default arm and a default
  passed through a helper parameter) and that some rules over-report.
- No standalone guide yet exists for `scan_host_literals.py`; its module docstring is the full reference.

## Related guides

- [cm_host_limits_derived](cm_host_limits_derived.md), [Script guides index](README.md)
