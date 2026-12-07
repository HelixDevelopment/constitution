# mechanical/tests/test_residue_scan.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases it asserts](#cases-it-asserts)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The test suite for `scripts/mechanical/residue_scan.sh`. **Control needles are the point of this file.** A residue
scan that finds nothing is worthless unless the same scan, unchanged, provably finds a marker that **is** there — and
provably does not report one that is not. Both directions are asserted, and the self-reference case is exercised
against the **real** tool directory rather than a fixture.

15 test cases, 39 assertions.

## Prerequisites
- `bash`, `grep`, `find`, `file`, `scripts/mechanical/tests/lib/assert.sh`.
- A writable temp area for the fixture trees; read access to `scripts/mechanical/` for the self-reference case.

## Usage examples
```bash
bash scripts/mechanical/tests/test_residue_scan.sh
bash scripts/mechanical/tests/run_all.sh
```

No arguments.

## Cases it asserts
- **Negative control:** a clean tree reports no residue, exit `0`.
- **Negative control:** a **fabricated** marker is not reported by a scan looking for it (the too-broad half).
- **Positive control:** a planted marker **is** found, and **located** (file and line).
- **Each default marker is individually findable**, so the scan is not silently one-marker-wide.
- An allowlisted path is exempt while a non-allowlisted one is **still caught**.
- The in-tree `.mech-residue-allow` file is honoured.
- A **stale** allow pattern is reported, so an allowlist cannot quietly disable the scan.
- `--strict-allow` turns a stale pattern into a finding even when there is no residue.
- **THE FALSE-NULL GUARD:** a control needle the scan cannot find is `CANNOT_RUN`.
- A control needle that **is** present lets the clean result stand (the false-positive guard — refusing a correct
  clean scan is also a defect).
- **Binary files are skipped** rather than mis-reported as source residue.
- **SELF-REFERENCE:** the tool's own files are excluded when the tree contains them — run against the real
  `scripts/mechanical/` directory, not a fixture.
- **THE OTHER FALSE NULL:** a scan that examined **nothing** is `CANNOT_RUN`, not clean.
- A scan that examined files **reports how many**, so an empty result is auditable.
- Argument validation is `CANNOT_RUN`.

## Output and exit codes
`[PASS]`/`[FAIL]` per assertion, then `39 passed, 0 failed` → exit `0`; any failure → exit `1` with a `Failures:`
block.

## Edge cases
- **The self-reference case is the incident the tool was built from.** The scanner must contain every marker string in
  order to search for them, and it must therefore exclude itself — otherwise every run on its own directory reports
  permanent residue. Measured live on 2026-12-05:
  `residue_scan.sh --tree scripts/mechanical --control-needle 'mech_die'` → exit `2`,
  `scanned=17 examined=0 self_excluded=17 … control=found`, with
  `ERROR: every file was excluded … its empty result is not a clean result`.
- **That exit `2` is the second false-null guard doing its job, not a failure of the self-exclusion.** The needle was
  found (the instrument can see) and the scan still refused, because seeing a needle in an excluded file proves
  nothing about the residue question.
- **The same tool on a real tree exits `0`.** Measured 2026-12-05: `--tree docs/scripts --control-needle 'Exit
  codes'` → exit `0`, `scanned=381 examined=381 residue=0 stale_allow=0 control=found`.
- **A stale-allow warning is not a finding unless `--strict-allow` is set.** Do not wire `--strict-allow` into a
  pre-commit path without first clearing the existing stale patterns, or the scan will block on its own history.
- Counted by the §11.4.18 ratchet under the guide name `test_residue_scan`.

## Internal behaviour
1. Sources `lib/assert.sh`.
2. Builds per-case `mktemp -d` trees containing: nothing; a planted marker; a marker with the wrong case; an
   allowlisted copy; a stale allow pattern; a binary file containing the marker bytes.
3. Drives the real tool with `assert_rc`, then asserts on `LAST_OUT` for the location lines and the
   `scanned=/examined=/residue=/stale_allow=/control=` summary fields.
4. `summary` provides the exit status.

## Related scripts
- `scripts/mechanical/residue_scan.sh` — the tool (see `docs/scripts/residue_scan.md`).
- `scripts/mechanical/census_query.sh` — the tool that carries a **negative** needle as first-class input.
- `scripts/mechanical/tests/lib/assert.sh`, `scripts/mechanical/tests/run_all.sh`.
- `Constitution.md` §11.4.84, §11.4.201, §11.4.273.

## Last verified
2026-12-05T09:00:00Z — `39 passed, 0 failed`, exit `0`, via
`bash scripts/mechanical/tests/run_all.sh` (`test_residue_scan.sh rc=0 39 passed 0 failed`).
