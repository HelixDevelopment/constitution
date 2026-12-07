# test_gate_env_census_shell_child.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)


## Overview

Pins CON-035: a `(ba|z|da|k)sh -c '...'` child program is literal text to the OUTER shell, but the CHILD shell expands
`$NAME` inside it, so every such read is an ambient read of the containing file. `scripts/gates/lib/gate_env_census.py`
reported nothing for these shapes before the fix even though its docstring listed `bash -c '...$X'` as covered.

## Prerequisites

- `python3`, `mktemp`, `sed`; a checkout of this repository (the census is read from `scripts/gates/lib/`).
- No device, network or credentials.

## Usage examples

```bash
# the whole suite (exit 0 = all PASS, 1 = a FAIL, 2 = setup error)
bash tests/gates/test_gate_env_census_shell_child.sh
```

## Edge cases

- Golden-TRUE cases (must be reported): plain `bash -c`, a line continuation after a wrapper builtin (`builtin \` +
  newline + `bash -c`), a quote-spliced command word (`ba""sh`), `; sh -c`, and an `FOO=1 bash -c` wrapper run.
- Golden-FALSE carriers (must stay quiet): a string literal that merely mentions `bash -c`, a program that assigns the
  name for itself, a program with no read, and a quoted heredoc body (not a `sh -c` program string).
- Paired §1.1 mutation: the suite rewrites the census copy with the shell-child scan loop emptied and asserts the
  golden-TRUE case goes quiet, plus a control that the mutated instrument still reports a plain script-level read.
  If the loop's source line moves, the mutation anchor fails and the suite exits 2 rather than passing silently.
- Known false negatives, NOT covered: `sh -ec '...'` (combined flags) and a program held in a variable.

## Internal behaviour

Each case writes a one-file fixture into a `mktemp -d` sandbox, runs the real census on it (`python3
scripts/gates/lib/gate_env_census.py <fixture>`) and matches the `\t`-separated rows by variable name. Nothing in the
repository is modified; the mutation works on a copy of the census under the sandbox.

## Related scripts

- `scripts/gates/lib/gate_env_census.py` — the instrument under test.
- `tests/gates/test_gate_env_census_jq_regions.sh`, `tests/gates/test_gate_env_census_closure.sh` — the other census suites.
- `docs/scripts/gate_env_census.md` — the instrument's own guide.

## Last verified date

2026-12-06 (`bash tests/gates/test_gate_env_census_shell_child.sh` — 11 passed, 0 failed).
