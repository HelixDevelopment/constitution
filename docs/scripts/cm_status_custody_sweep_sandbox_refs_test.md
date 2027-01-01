# cm_status_custody_sweep_sandbox_refs_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T23:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
  - [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview

Fault-injection test of the sandbox ref handling in
`scripts/gates/cm_status_custody_sweep_mutation_test.sh`. It extracts that unit's
sandbox-building block and runs it against tiny fixture repositories with a `git` shim on
`PATH`, one case per fault: normal branches (PASS), a repository with zero refs checked
out by SHA (PASS), a failing enumeration, a truncated enumeration with status 128, an empty
status-0 enumeration beside a symbolic HEAD, a partial fetch, a partial fetch with a
failing second listing, `show-ref` status 128 and 129 (all FAIL), and a ref deleted or
added once after the fetch (PASS, a race and not a defect).

## Prerequisites

`bash`, `git`, `awk`. No network.

## Usage examples

```bash
bash scripts/gates/cm_status_custody_sweep_sandbox_refs_test.sh
# replay on another revision of the unit
bash scripts/gates/cm_status_custody_sweep_sandbox_refs_test.sh /path/to/older_unit.sh
```

## Edge cases

- The optional argument is a copy of the unit; the block is cut from the line
  `BASE="$SB/base"` to the line before `mkdir -p "$BASE/scripts/gates"`. An empty cut
  stops the test.
- Limit: a silently empty status-0 enumeration of a repository that has refs and a
  detached HEAD is not detectable and is not tested.

## Internal behaviour

### Exit codes

- `0` every case as expected.
- `1` at least one case BAD, or a fixture could not be built.

## Related scripts

- [cm_status_custody_sweep_mutation_test](cm_status_custody_sweep_mutation_test.md)
