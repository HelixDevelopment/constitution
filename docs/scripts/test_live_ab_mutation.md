# tests/context/test_live_ab_mutation.sh — paired mutants of live_ab.py

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-26 |
| Last modified | 2026-12-28T01:43:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Applies 172 one-line and multi-line mutants (cap, start ledger, pay-as-you-go floor, tier ranking, haiku and fable, identity, redaction and file modes, rate-limit shapes, report refusals, and the reviewer mutants of the round-1 review) to a copy of `live_ab.py` (cap off by one, pay-as-you-go key accepted, fable accepted, proxy used as truth, fixture counted as live, and others) and runs `test_live_ab.sh` against each; every mutant must make the suite fail.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
bash tests/context/test_live_ab_mutation.sh
```

## Output and exit codes
Later additions: process cleanup, signals, timeout ceiling, ledger, redaction and state-dir survivors, the reviewer mutants V1 to V8 (each with a case). Every mutant is syntax-checked before it is run; a mutant that does not parse is reported BROKEN, never counted as killed. The mutant `timeout-kills-only-the-direct-child` is NOT listed: it is equivalent (the group kill is a second defence after the pre-kill snapshot; measured: it survives), recorded as a note in the test file. A full run takes several hours (one full suite per mutant). `CONTROL clean copy passes`, one KILLED/SURVIVED/BROKEN line per mutant, `SUMMARY killed=N survived=M`; exit 0 only when none survived.

## Edge cases
Mutants are applied to private copies under a `mktemp -d` directory; the tree is never modified. A mutation anchor that is not found exactly once is reported BROKEN.

## Related scripts
[test_live_ab](test_live_ab.md), [live_ab](live_ab.md).

## Last verified
2026-12-26: written with the WP8 harness change (Roadmap-Item CON-PENDING-CTXOPT-WP8). No live run was made; see the guide for the honest limits.

Note (2026-12-28, PR 156 round 2 follow-up N0): the mutant anchor line for `group-kill-uses-sigterm` carries the audited `killpg-gate:allow` comment, because it spells `os.killpg` as mutant text only and sends no signal; `tests/context/fixtures/live_ab_cases.py` carries the same comment on the two lines that hand the judge the string `kill -9 -1` and that record calls of a replaced `os.killpg`.
