# test_lumen_stdio_eof_wrapper.sh — tests for lumen_stdio_eof_wrapper.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Cases](#cases)
- [Mutation check](#mutation-check)
- [Usage](#usage)
- [Environment](#environment)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Live cases run the real lumen binary through the wrapper, once for each distinct binary found (the
`LUMEN_BIN` or `PATH` one and the newest plugin-cache one). A binary counts only if it carries
ory/lumen's Go build-info line (`path github.com/ory/lumen`) and answers `version`; another program
named `lumen` is reported with a `NOTE` line and not tested. A `BINARY` line records path, sha256
and version (§11.4.289(D)). Gate-logic cases use stub binaries and prove only the wrapper's
decisions; their output lines are tagged `[gate-logic]` and the summary reports
`live=N gate_logic=M`.

## Cases

| Case | Kind | Asserts |
| --- | --- | --- |
| T19 | gate-logic | precondition of every signal case: HUP/INT/TERM are not ignored when the wrapper starts (prints the SigIgn mask) |
| T05 | live | bare lumen exits 1 with the EOF line on an immediate close (defect reproduced; retried up to 40 times, it is a race) |
| T01 | live | through the wrapper: exit 0, stderr line passed through, stdout 0 bytes |
| T06 | live | answered session: exit 0, stdout has the result, stderr empty |
| T02 | live | `--bogus`: exit 1 preserved, stderr passed through |
| T03 | live | lumen killed by SIGKILL stays non-zero (137) |
| T08 / T09 / T11 | live | SIGTERM / SIGHUP / SIGINT to the wrapper: lumen gone, exit 143 / 129 / 130, scratch removed |
| T12 | live | SIGKILL of the wrapper after start-up stops lumen (pdeathsig) and leaves nothing; SKIP without setpriv |
| T04 | gate-logic | missing binary / a directory -> 4 |
| T07 | gate-logic | exit decision table (exact, unexpected EOF, suffix, rc 2, no stderr, two Error lines) |
| T10 | gate-logic | 200 runs on one contended core all exit 0 (tee wait) |
| T14 | gate-logic | two concurrent wrappers both succeed |
| T15 | gate-logic | unusable `$TMPDIR` -> exit 6 |
| T16 | gate-logic | 200 TERM/HUP/INT in rotation 5-40 ms after spawn: no hang, rc 143/129/130, no leaked process or scratch dir |
| T17 | gate-logic | `LUMEN_BIN` unset while a `lumen` is on PATH -> exit 4, that program never runs |
| T30 | gate-logic | signal before the fork (sent from a `mkfifo` hook) -> rc 128+n, the child never starts |
| T31 | gate-logic | signal after the pending check, before the fork (`setpriv` probe hook) -> rc 128+n or 41-43, no hang |
| T32 | gate-logic | the child ignores the first signal -> re-sent, child's rc 41-43, at least 2 deliveries |
| T33 | gate-logic | steady state -> child's rc 41-43, the signal recorded, no TERM recorded |
| T34 | gate-logic | signal during the child's own shutdown -> rc 9, the child's real status |
| T35 | gate-logic | USR1 (not forwarded) -> wrapper rc 138, the child receives TERM through pdeathsig |
| T18 | gate-logic | SIGKILL during `mkfifo` -> rc 137; the only leftover is one empty 0700 `lumen_eof.*` dir holding at most a 0-byte `err` and an empty `fifo` |
| T20 | gate-logic | the mutation check is INCONCLUSIVE (exit 2, no logs dir) when `LUMEN_BIN` is not ory/lumen and when no ory/lumen binary exists |
| T21 | gate-logic | the run classifier (KILLED / SURVIVED / INVALID) on an 11-row table |
| T22 | gate-logic | the mutation check end to end against a fake suite: survived -> 1, SKIP or unnamed failure -> 2, named failure -> 0 naming the case, baseline on another binary or failing baseline -> 2 with no mutant run |

T30-T35 run HUP, INT and TERM each on a recording stub that logs every signal it receives and exits
41/42/43 on HUP/INT/TERM. lumen's pdeathsig is TERM, so a recorded HUP or INT can only have been
forwarded by the wrapper.

## Mutation check

`--mutation-check` pins one ory/lumen binary by identity and sha256 (`LUMEN_BIN`, else the first
ory/lumen on PATH; none -> INCONCLUSIVE, exit 2). It runs a baseline of each suite in the same mode,
which must pass on the pinned sha, and then 27 mutants: 22 of the wrapper and 5 of `lumen_mcp.sh`
(the `lumen_mcp.sh` ones run `test_lumen_mcp.sh` with `MCP_GATE_ONLY=1`). A mutant counts as KILLED
only when the suite exits 1, names a failing case and its summary counts it. Exit 0 with `failed=0`
is SURVIVED. Anything else (SKIP, crash, timeout, an unnamed failure, a mutant that did not change
the file or does not parse) is INVALID-MUTANT. The last line is
`mutants= killed= survived= invalid= verdict=`; exit 0 all killed, 1 any survived, 2 any invalid or
an inconclusive pin or baseline. Per-run logs and mutant diffs are kept.

## Usage

```bash
bash scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh                  # all cases (a few minutes)
bash scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh --mutation-check # baselines + 27 mutants (long: run detached)
RUN_ONLY="19 30 31" bash scripts/lumen/tests/test_lumen_stdio_eof_wrapper.sh   # selected cases only
```

Exit: 0 all pass; 1 a case failed; 2 INCONCLUSIVE (`MUT_EXPECT_SHA` mismatch); 77 with the last line
`SKIP reason=topology_unsupported` when no ory/lumen binary exists (the gate cases still run, and a
gate failure makes it exit 1, never 77).

## Environment

| Variable | Meaning |
| --- | --- |
| `WRAP_UNDER_TEST` | wrapper path override |
| `LUMEN_BIN` | first binary (identity-checked) |
| `LUMEN_PLUGIN_BIN` | second binary; set it, even empty, to skip the plugin-cache search |
| `MUT_SINGLE_BIN=1` | test the first binary only |
| `MUT_EXPECT_SHA` | required sha256 of the first binary |
| `RUN_ONLY` | run only these cases (`live`, `16`, `30`, ...) |
| `MUT_ONLY` | run only these mutants |
| `MUT_LOG_DIR` | where the mutation logs go (else a printed mktemp dir) |
| `MUT_TIMEOUT` | per-run timeout in seconds (default 900) |
| `MUT_WSUITE` / `MUT_MSUITE` | suite overrides, used by the self-tests T20-T22 |
| `MUT_HARNESS_DEPTH` | set by the harness; a nested mutation check at depth 2 or more refuses (INCONCLUSIVE) |

## Edge cases

* The wrapper is started through `env --default-signal=HUP,INT,QUIT,TERM`. A test started as
  `cmd &` from a script inherits SIGINT/SIGQUIT ignored, and bash cannot reset a signal that was
  ignored when it started, so without it every INT case fails for a reason that is not the
  wrapper's (measured: a detached run gave T11 `wrapper_rc=999` with `SigIgn=0x6`). T19 checks the
  result and fails, naming the mask, if INT, HUP or TERM is still ignored.
* Every process the test starts is tracked and killed on exit; anything still holding a descriptor
  under the scratch tree is stopped too.
* Stub-backed cases prove the wrapper's decisions only (§11.4.289(C)(2)); they say nothing about lumen.

## Related scripts

* `scripts/lumen/lumen_stdio_eof_wrapper.sh` — the script under test.
* `scripts/lumen/tests/test_lumen_mcp.sh` — run by the mutation check for the `lumen_mcp.sh` mutants.

## Last verified

2026-12-08.
