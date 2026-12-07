# suite_verdict_set_check.sh — validate a suite's VERDICT SET, not just its exit code

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves this check is not decoration](#how-11-proves-this-check-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Given a suite's captured stdout and its exit code, asserts that the suite's
reporting channel agrees with its exit status.

It ASSERTS: **the suite printed exactly the verdict lines its declared profile
requires, and the tally it printed matches `--rc`.** This exists because a suite
can be silenced through its own reporting channel — a mutation that makes a check
always pass also makes the `PASS:` line always print, and the exit code alone
cannot tell you whether the sub-checks actually ran.

Concretely, for `--profile covenant-gates` it requires exactly one
`PASS: (x)`, `PASS: (y)` and `PASS: (z)` line, a `PASS: (y) … (rc=0, n sub-checks
passed, 0 failed)` tally, no `(z)` line saying `NOT DEMONSTRATED`, and `--rc 0`.
This is the mechanical form of the repository's most expensive historical defect:
a run reading `PASS 0 / FAIL 5 / PENDING 56` as exit 0 "not blocked".

## Prerequisites

- The suite's combined stdout (`> out 2>&1`) and its exit code, captured
  separately. Do not pipe the suite into this tool without also passing `--rc`.
- `--profile` must be a declared profile; anything else is exit 2.

## Usage examples

```bash
# capture, then validate
bash scripts/gates/some_suite.sh > /tmp/out 2>&1; rc=$?
bash scripts/gates/suite_verdict_set_check.sh --profile covenant-gates --rc "$rc" --file /tmp/out

# or stream it
bash scripts/gates/some_suite.sh 2>&1 | bash scripts/gates/suite_verdict_set_check.sh \
    --profile credscan-suite --rc 0
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | VALID — verdict set complete, tally consistent, rc 0 |
| `1` | INVALID — a required verdict line is missing/duplicated/inconsistent, or rc was non-zero |
| `2` | usage error / unreadable input (bad `--profile`, non-integer `--rc`, unreadable `--file`) |

Note the shape: this tool uses `2` for usage errors, where several sibling gates
use `64`. If you are writing a wrapper, do not assume one convention across the
directory — read the guide for the specific tool.

## What a FAIL means, and the top three causes

`1` means the run is not trustworthy, even if `--rc` was 0.

1. **The suite exited non-zero (`R-RC`).** The check fails on `--rc != 0` before
   anything else, because a non-zero rc with clean-looking output is precisely
   the misreport being guarded.
2. **A verdict line is missing or duplicated (`S-Y`, `S-ZV`).** Two `PASS: (y)`
   lines means the run reported twice (a re-entered section, or a check run in a
   loop); zero means it never reported. Both are invalid.
3. **A `(z)` line says `NOT DEMONSTRATED` (`S-ZN`).** The suite admitted it
   demonstrated nothing and still printed a PASS. Treat this as a FAIL-bluff in
   the suite, not a formatting problem.

## How §1.1 proves this check is not decoration

The paired test supplies hand-built outputs: a missing `(y)` line, a duplicated
`(x)` line, a `NOT DEMONSTRATED` `(z)`, and a clean set — and requires
`invalid`/`VALID` respectively. A mutation that removes one of the `count` guards
must turn a previously-INVALID fixture into a false VALID; if it does not, the
guard is decoration. Run it and read the fixture list before trusting the tool's
own PASS.

## Control-needle aspect (§11.4.201(7)(b))

This is a text scanner over a captured file. If `--file` resolves to an empty
file, every `count` is 0 and the `expect exactly one` assertions catch it — so
the empty-input case fails closed rather than passing vacuously. Keep that
property if you extend it: any new "must NOT appear" assertion also needs a
companion "must appear" assertion, or a truncated log passes it.

## Internal behaviour

Reads the captured output once, provides a `count <regex>` helper, and validates
per-profile assertion blocks top to bottom; the first `invalid` call exits 1 with
a stable code (`R-RC`, `C-SUM`, `S-RCV`, `S-Y`, `S-ZV`, `S-ZN`) that a caller can
match on. On success it prints `VERDICT-SET: VALID — …` and exits 0.

## Related scripts

- `covenant_propagation_suite.sh` — the suite family this was built to validate.
- `cm_script_docs_ratchet.sh` — same house pattern of "measure the verdict, not
  the exit status".

## Last verified date

2026-12-04 (read against `scripts/gates/suite_verdict_set_check.sh`, 149 lines).
