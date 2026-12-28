# shell_allow_realprog.py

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
Third oracle of the allow-list (PR 161 review round 1, finding C1). The known-answer cases and the text fuzz do not run the real programs (the fuzz stubs them), so a wrong option table is invisible to them. This check builds commands from the real option tables of `shell_allow.py` (module constants for git, rg, grep, gh, the read-only option list; every ASCII letter as a short option; a list of dangerous long options) followed by a poison tail (`--output=victim`, `-o victim`, a new name, `--log=victim`, `--set=...`), keeps the commands the analyser calls `safe`, runs each in a throw-away git repository and fails when the directory differs afterwards, when an ssh/curl/wget/nc helper was started, or when the clock changed.

## Prerequisites
`python3`, `git`, a non-root user (`date --set` is among the poison tails). Programs that are absent are skipped and counted. When `unshare -rn` works the run has no network.

## Usage examples
```bash
python3 -I tests/context/shell_allow_realprog.py 600
SHELL_ALLOW=/path/to/other/shell_allow.py REALPROG_SEED=3 python3 -I tests/context/shell_allow_realprog.py 2000
```

## Output and exit codes
`analysed N, safe S, executed E, skipped K (program absent), violations V` and one `VIOLATION 'cmd': reason` line per violation. Exit 0 only when V is 0 and E is at least 200.

## Edge cases
Candidate generation takes about 20 seconds; each run about 0.07 seconds. The check covers the generated option set, not every option of every installed version; PATH shims record network helpers, they do not prove no connection was opened by another route (the network namespace does, when available).

## Internal behaviour
Work in a mktemp directory under `$TMPDIR` with a fake HOME, removed at the end with a guarded delete; snapshot of every file (path and content hash) outside `.git/index`, refs, hooks and config before and after each command.

## Related scripts
[shell_allow](shell_allow.md), [shell_allow_fuzz](shell_allow_fuzz.md), [shell_allow_cases](shell_allow_cases.md), [test_shell_allow_mutation](test_shell_allow_mutation.md), [test_router](test_router.md).

## Last verified
2026-12-28: red against the old module (`docs/qa/ctx_wp3_allowlist/red_realprog_old_module.txt`, 15 violations), green on the new one (see `docs/qa/ctx_wp3_allowlist/README.md`). PROVISIONAL: independent review owed.
