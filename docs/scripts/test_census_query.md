# mechanical/tests/test_census_query.sh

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
The test suite for `scripts/mechanical/census_query.sh` — the control-needled census (§11.4.273). It exists to pin
two **measured, non-hypothetical** traps that the anchor names and that a hand-rolled census keeps re-introducing:

1. **An out-of-scope positive control.** A needle present in the tree but outside the query's own `--include` scope
   fails, and reads as a broken instrument when the instrument is fine. The refusal must say **which** of the two it
   is, or it sends the reader hunting a defect that does not exist.
2. **A single needle for a multi-member criterion** (§11.4.273(f)). Searching a two-literal denylist with one literal
   passes both controls while the answer is wrong — the most dangerous recorded failure mode, because both controls
   are green.

11 test cases, 31 assertions.

## Prerequisites
- `bash`, `grep`, `scripts/mechanical/tests/lib/assert.sh`.
- **Hermetic** (§11.4.98): the suite builds its own fixture tree per case, touches no consuming project, needs no
  network and no credentials.

## Usage examples
```bash
bash scripts/mechanical/tests/test_census_query.sh
bash scripts/mechanical/tests/run_all.sh
```

No arguments.

## Cases it asserts
- The tool exists and is **executable** (a missing execute bit must fail here, not silently pass).
- Both controls satisfied → the result is emitted, exit `0`.
- An **absent** positive needle → the result is **refused**, exit `2` (`CANNOT_RUN`).
- A **found** negative needle → the result is refused, exit `2`.
- A **genuine zero is reportable** — "found nothing" is not "could not look". This is the §11.4.201(1)
  false-positive guard: the tool must not refuse a correct clean answer.
- **Both** controls are mandatory; omitting either is exit `2`.
- Controls are **repeatable and ALL must hold** (§11.4.273(f)).
- An **out-of-scope** positive control is distinguished from a blind instrument (different refusal message).
- `--expect-count` mismatch is a **finding** (exit `1`) — not a pass and not an error.
- A missing tree is exit `2`, never an empty result.
- The verdict line records that **both** controls were actually checked (`positive=<held>/<total>
  negative=<found>/<total>`).

## Output and exit codes
`[PASS]`/`[FAIL]` per assertion, then `31 passed, 0 failed` → exit `0`; any failure → exit `1` with a `Failures:`
block.

## Edge cases
- **The "genuine zero is reportable" case is the one a reader most often omits when re-implementing this tool.** A
  census that refuses *every* zero has replaced a false-null with a dead instrument, which §11.4.201(1) forbids just
  as firmly. Both directions are asserted here.
- **`--expect-count` producing exit `1` is deliberate.** Folding it into `2` would make "the number is wrong" and
  "the instrument cannot see" the same fact in a caller.
- **Needles are ERE at the tool boundary**; the suite's fixtures therefore use needles that are inert as regexes, and
  a needle needing metacharacters must be escaped by the caller.
- Counted by the §11.4.18 ratchet under the guide name `test_census_query`.

## Internal behaviour
1. Sources `lib/assert.sh`; builds a `mktemp -d` fixture tree with known-present and known-absent content.
2. Per case: `it "<name>"`, `assert_rc <code> bash "$TOOL" …`, then `assert_contains "$LAST_OUT" …` on the refusal
   or verdict text.
3. `summary` provides the exit status.

## Related scripts
- `scripts/mechanical/census_query.sh` — the tool (see `docs/scripts/census_query.md`).
- `scripts/mechanical/anchor_census.sh`, `scripts/mechanical/residue_scan.sh` — the two positive-needle-only tools
  whose gap this suite specifies.
- `scripts/mechanical/tests/lib/assert.sh`, `scripts/mechanical/tests/run_all.sh`.
- `Constitution.md` §11.4.98, §11.4.201, §11.4.273.

## Last verified
2026-12-05T09:00:00Z — `31 passed, 0 failed`, exit `0`, via
`bash scripts/mechanical/tests/run_all.sh` (`test_census_query.sh rc=0 31 passed 0 failed`).
