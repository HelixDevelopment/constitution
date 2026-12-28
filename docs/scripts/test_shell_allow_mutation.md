# tests/context/test_shell_allow_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28T12:00:00Z |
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
Paired mutations of `shell_allow.py`: each mutant weakens one rule or table entry in a scratch copy (variable and secret-path checks, path collapsing, version words, gate script arguments and `cd`, option-value shapes, `/dev/tcp`, `ps` environment words, recursive grep, `rg --hidden`, `touch`, `find -delete`, redirects, comments, braces, `sed -i`, `OPTION_SAFE` widening, and the table rules the PR 161 round-1 reviewer showed survive: git branch/tag NAME, awk getline and SYMTAB, jq/gh env, `gh pr merge`, git config/remote/stash sub-commands, `git log --output`, `uniq IN OUT`, `git diff --ext-diff`, sed `s///e` and `s///w`). The known-answer cases or the safe-text fuzz must fail on each; the unmutated control must pass. 69 mutants plus control in the round-3 run (16 of them also killed by the real-program check; four are killed by cases only because they need a network namespace, have no observable effect, leak information only, or need root: ro-option-names-a-host, sed-subst-write-flag, ps-any-argument, date-numeric-operand) (`docs/qa/ctx_wp3_allowlist/shell_allow_mutation_run.txt`).

## Prerequisites
`bash`, `python3`; mktemp directory, fake HOME.

## Usage examples
```bash
bash tests/context/test_shell_allow_mutation.sh
bash tests/context/test_shell_allow_mutation.sh brace-expansion-allowed
```

## Output and exit codes
`ok control`, one `KILLED`/`SURVIVED` line per mutant, a summary. Exit 0 only when the control passes and every mutant is killed.

## Edge cases
Names on the command line select mutants (one takes a few seconds). A mutation pattern that no longer matches exactly once is a FAIL, not a skip.

## Internal behaviour
Applies a one-substring replacement to a copy, runs `shell_allow_cases.py` and a 2,500-case fuzz against the copy via `SHELL_ALLOW`.

## Related scripts
[shell_allow](shell_allow.md), [shell_allow_cases](shell_allow_cases.md), [shell_allow_fuzz](shell_allow_fuzz.md).

## Last verified
2026-12-28: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
