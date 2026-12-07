# test_ruler_suite_discovery.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [The cases](#the-cases)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.116 / §11.4.201 / §11.4.287
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_ruler_suite_discovery.sh`

## Overview

The meta-test of the aggregator
[`test_multitrack_ruler_suite.sh`](test_multitrack_ruler_suite.md): which members
it discovers, which repository root it picks, and its exit and SKIP-reason
semantics.

Its own file name deliberately does **not** match `test_multitrack_*.sh`, so the
aggregator never discovers and re-runs this meta-test (which would recurse).

## Prerequisites

- `bash`, plus `safe_rm_rf` from `scripts/lib/safe_rm.sh` for cleanup (§11.4.287).
- Nothing else: each case copies the aggregator into a throw-away tree whose
  members are **stub tests with a known exit code**, and runs it under `env -i`.

## Usage

```text
bash scripts/multitrack/test_ruler_suite_discovery.sh [<aggregator>]
```

The optional positional argument overrides the aggregator under test (default: the
one next to this file).

## The cases

| Case | Fixture | Expectation |
| --- | --- | --- |
| C1 | standalone canon (not named `constitution`), one PASS + one SKIP | rc 0 |
| C2 | every member SKIPs with ONE shared reason | rc 77, last line names that reason |
| C2m | members SKIP with DIFFERENT reasons | rc 77, no single reason token, both listed |
| C3 | one member FAILs | rc 1 |
| C4 | vendored consumer reached by its physical path | 3 tests |
| C5 | the same consumer reached through a symlinked directory | 3 tests |
| C6 | standalone canon named `constitution`, parent not a git tree | the parent's device roster NOT included |
| C7 | standalone canon next to a sibling directory named `constitution` | its own members only |
| C8 | relative invocation from inside the canon | 3 tests |
| C9 | canon is its own nested repository inside the consumer | 3 tests |

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | every case passed |
| `1` | a case failed |
| `2` | setup error |

## Edge cases and failure modes

- **C5 is a real regression class**: the earlier vehicle found 2 members instead of
  3 because a symlinked consumer path was resolved differently. Any change to the
  aggregator's root selection must keep C5 at 3.
- **C2m is what makes the SKIP reason honest**: two different reasons must not be
  collapsed into one token.
- Cleanup uses `safe_rm_rf` (§11.4.287), so the throw-away tree cannot escape its
  own path.
- The aggregator is exercised under `env -i`, so a case that passes only because of
  ambient environment variables will fail here — that is intended.

## Related scripts

- [`test_multitrack_ruler_suite.sh`](test_multitrack_ruler_suite.md) — the
  aggregator under test.

## Last verified

2026-12-04 — the ten cases, the exit codes and the name-non-collision rule re-read
from the working tree.
