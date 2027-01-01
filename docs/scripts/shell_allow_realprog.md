# shell_allow_realprog.py

**Revision:** 1
**Last modified:** 2026-12-30T00:00:00Z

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
Third oracle of the allow-list (PR 161 review rounds 1 and 2). The known-answer cases and the text fuzz do not run the real programs (the fuzz stubs them), so a wrong option table is invisible to them. This check builds commands from the real option tables of `shell_allow.py` (module constants for git, rg, grep, gh, the read-only option list; every ASCII letter and digit as a short option; a list of dangerous long options) followed by a poison tail (a new name, `--output=victim`, `-o victim`, `--log=victim`, `--set=...`, a glob, a tilde, two file names, a bare 8 or 12 digit number), keeps the commands the analyser calls `safe`, runs them in a throw-away git repository and fails when the repository or the home directory differs afterwards, when an ssh/curl/wget/nc helper was started, or when the clock changed.

Sampling is STRATIFIED: the safe candidates are grouped by (verb, sub-command, first option) and taken one per group in a shuffled order, then a second per group, so a default run of 300 touches every verb and most options (round 2 of the review showed a global shuffle misses 12 of 15 table mutants). A list of PINNED effect shapes (a branch or tag name, `--output=`, `config`, `remote add`, `stash`, `touch`, `find -delete`, sed `w`/`e`, `uniq IN OUT`, awk `system`, redirects, `date` with a number, `ps -auxe`, globs for writers, ...) is run whenever the analyser calls one safe, so a rule that wrongly admits one fails the default run. `git diff --ext-diff` runs with `GIT_EXTERNAL_DIFF` pointing at a script that touches a file.

## Prerequisites
`python3`, `git`, a non-root user (`date --set` is among the poison tails). Programs that are absent are skipped and counted.

## Usage examples
```bash
python3 -I tests/context/shell_allow_realprog.py 300
SHELL_ALLOW=/path/to/other/shell_allow.py REALPROG_SEED=3 python3 -I tests/context/shell_allow_realprog.py 3000
```

## Output and exit codes
`network isolation: ...`, `pinned effect shapes the analyser called safe (each was run): P`, then `analysed N, safe S, executed E, skipped K (program absent), violations V` and one `VIOLATION 'cmd': reason` line per violation. Exit 0 only when V is 0 and E is at least 200.

## Edge cases
- Network: when `unshare -rn` works the run has no network. When it is denied (as on some hosts) the verbs `gh pip pip3 systemctl docker podman npm npx` are NOT run (counted as skipped, the first output line says so), because running them could open a real connection. Those verbs are then covered by the cases only.
- The index file `.git/index` is excluded from the comparison: `git status` and `git diff` may refresh it.
- A real finding of this check: any `go` run writes telemetry counters under the home directory, so `go` is no longer a version tool.
- It covers the generated option set, not every option of every installed version, and it cannot see an effect that needs a repository configuration (a diff driver, a textconv, a pager) or a signed commit.
- Candidate generation takes about 40 seconds; each run about 0.07 seconds.

## Internal behaviour
Work in a mktemp directory under `$TMPDIR`; the repository and a `home` directory are both snapshotted (path and content hash) before and after each command; cleanup by `shutil.rmtree` of the directory this process created.

## Related scripts
[shell_allow](shell_allow.md), [shell_allow_fuzz](shell_allow_fuzz.md), [shell_allow_cases](shell_allow_cases.md), [test_shell_allow_mutation](test_shell_allow_mutation.md), [test_router](test_router.md).

## Last verified
2026-12-28: see `docs/qa/ctx_wp3_allowlist/README.md`. PROVISIONAL: independent review owed.
