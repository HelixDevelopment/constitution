# gate_verdict_mutants.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-19 |
| Last modified | 2026-12-20T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
Derives mutants of a shell gate or engine MECHANICALLY, so the set is not chosen by hand (review gm_s5: each round's reviewer found a verdict branch no fixture pinned). Exit/return mode flips every `exit N` / `return N` line inside `--first`/`--last` (0 becomes 1, anything else becomes 0). Substitution mode (`--sub FROM TO`) replaces one occurrence per mutant. A mutant is KILLED when a test command exits non-zero. Exit 0 only when no mutant survives.

## Prerequisites
`bash`, `python3` (run with `-I`), `realpath`. The test commands must read the mutant path from the environment variable named by `--env`.

## Usage examples
```
tests/gates/gate_verdict_mutants.sh --file scripts/workable-items/source_hash.sh --env SOURCE_HASH_SCRIPT -- 'bash tests/gates/test_source_hash.sh'
tests/gates/gate_verdict_mutants.sh --file F --env VAR --sub '(\./)*' '(\./)?' --first 130 --last 160 --list
```

## Edge cases
The UNMUTATED file must pass every test first, else BLIND (exit 2). A survivor fails the run unless listed with `--equiv 'LINE[#K]|substring|reason'` (the substring must match that line; a shifted line is a setup error). Mutants run one at a time; nothing runs in parallel. Equivalent mutants (an `|| exit 2` on a command that cannot fail) must be listed with a reason, never ignored.

## Internal behaviour
A Python generator writes one mutated copy per occurrence into a temp directory, a manifest maps each copy to its line, then each test runs with the env var pointing at the copy. The original file is never written.

## Related scripts
`tests/test_gate_verdict_suite.sh`, `tests/gates/test_gate_ledger_verdict_rc.sh`, `tests/gates/test_source_hash.sh`.

## Bare mode

Run with no arguments it prints a usage line on stdout and exits 64 (EX_USAGE), reading, creating and running nothing. 64 is distinct from the verdict statuses (0 all killed, 1 survivor, 2 setup or blind). Pinned by `tests/gates/test_gate_tool_bare_modes.sh`, of which this tool is a `member` in `config/full_suite_manifest.tsv`.
