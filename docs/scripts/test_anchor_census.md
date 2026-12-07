# mechanical/tests/test_anchor_census.sh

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
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The test suite for `scripts/mechanical/anchor_census.sh`. It asserts the census's counting, exactly-once and
set-equality behaviour, and — because the census is a **measuring instrument** — it carries both control needles
required by §11.4.273: a known-present anchor id must be counted, and a fabricated id must not appear in the set.

The false-null case has its own test, because `"0 anchors in every carrier, all sets identical"` is the most
convincing wrong answer this tool could ever give: a drifted opener regex produces a perfectly consistent empty
census, and every downstream comparison then passes.

## Prerequisites
- `bash`, the assertion helpers at `scripts/mechanical/tests/lib/assert.sh`.
- A writable temp area: the suite builds its own carrier files per case and touches no project file.

## Usage examples
```bash
# run this suite alone
bash scripts/mechanical/tests/test_anchor_census.sh

# run it inside the whole mechanical library
bash scripts/mechanical/tests/run_all.sh

# the aggregate fan-out with a baseline comparison
bash scripts/mechanical/suite_fanout.sh --tree . \
  scripts/mechanical/tests/test_anchor_census.sh
```

Takes no arguments and no environment configuration.

## Output and exit codes
`[PASS]`/`[FAIL]` lines per assertion and a final `summary` line in the order-independent shape the mechanical tools
parse:

- `N passed, 0 failed` → exit `0`;
- `N failed, M passed` → exit `1`, followed by a `Failures:` block.

## Edge cases
- **The suite is hermetic.** It writes its own carrier fixtures under a `mktemp -d`, so it makes no claim about, and
  has no dependency on, the real `Constitution.md`. Running it never reads or writes a governance file.
- **The fabricated-id assertion is the negative half.** A census whose pattern is too *broad* would sweep a
  nonexistent id into the set; the suite asserts a fabricated id is absent, which is the check a
  positive-needle-only suite cannot make.
- **Zero anchors in a carrier must be `CANNOT_RUN`, not a pass.** Asserted as an exit-code check (`assert_rc 2 …`),
  not as a text match, so the assertion survives output-format changes.
- **A duplicate opener must produce exit `1`.** The exactly-once half and the set-drift half are exit `1`; the
  instrument-failure half is exit `2`. The suite asserts the specific code, which is the only way to keep the two
  facts apart in a caller.
- Counted by the §11.4.18 ratchet under the guide name `test_anchor_census`, so this page is the tool's only
  companion link.

## Internal behaviour
1. Sources `lib/assert.sh`, sets `HERE` from `BASH_SOURCE`.
2. Calls `it "<case>"` and then one or more `assert_rc` / `assert_contains` / `assert_not_contains` /
   `assert_eq` assertions. `assert_rc` captures each run's combined output into `LAST_OUT` for the following
   content assertions.
3. Ends with `summary`, whose exit status is the suite's.

## Related scripts
- `scripts/mechanical/anchor_census.sh` — the tool under test (see `docs/scripts/anchor_census.md`).
- `scripts/mechanical/tests/lib/assert.sh` — the assertion helpers.
- `scripts/mechanical/tests/run_all.sh` — the aggregator.
- `scripts/mechanical/census_query.sh` — the tool that *does* carry a negative needle as first-class input.
- `Constitution.md` §11.4.201, §11.4.227(B), §11.4.273.

## Last verified
2026-12-05T09:00:00Z — `34 passed, 0 failed`, exit `0`, as reported by
`bash scripts/mechanical/tests/run_all.sh`
(`test_anchor_census.sh rc=0 34 passed 0 failed`).
