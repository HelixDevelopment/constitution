# tests/context/test_session_usage_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T18:28:09Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Mutants](#mutants)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Paired mutations for `session_usage.py`: each mutant must make `test_session_usage.sh` fail, otherwise the test is
decoration. A clean copy is run first as the control, so a "killed" result cannot come from a broken harness.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash tests/context/test_session_usage_mutation.sh
```

## Mutants
Count cache reads as zero; fill a missing usage field with zero; accept a transcript with no usage; count a repeated
message id twice; floor the token estimate; report an absent item as zero bytes; drop the controls from the record;
ignore `@path` imports; accept a duplicate probe id; ignore a freeze mismatch; allow a model statement as oracle; let
`compare` ignore a model mismatch; let `compare` drop the delta. Round 2 adds the guards a review found unproven:
`compare` ignoring the CLI version, accepting a non-usage record, matching unknown models or a record with a missing
field; a write error not exiting 2; a failed control needle ignored; differing runs ignored; the first turn taken from
the last; the repeated-id rule weakened (min, last wins); imports outside the root allowed or not noted; code-span
imports counted; skipped lines not counted; synthetic rows or zero turns kept; the sandbox check, the per-kind
minimum, the model-statement check and the carrier-anchor check removed; a duplicate `--item` accepted; extras counted
in every platform; `Constitution.md` counted as loaded.

## Output and exit codes
`KILLED` or `SURVIVED` per mutant and `RESULT killed=N survived=M`. Exit 0 only when the control passes and none
survive. A mutant whose anchor text is not found exactly once is reported `BROKEN` and counts as survived.

## Edge cases
The mutants are applied to a copy in a temporary directory; the real tool is never edited.

## Internal behaviour
Each mutant is one exact-string replacement checked to occur once. The test is pointed at the copy with `SESSION_USAGE`.

## Related scripts
[session_usage](session_usage.md), [test_session_usage](test_session_usage.md).

## Last verified
2026-12-24: round 2: 36 of 36 mutants killed, 96 test cases pass.
2026-12-24: round 3: 44 of 44 mutants killed (8 added), 114 test cases pass.
