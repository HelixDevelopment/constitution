# scripts/gates/cm_context_hooks_registered.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-29 |
| Last modified | 2026-12-29T14:00:00Z |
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
Gate `CM-CONTEXT-HOOKS-REGISTERED`. Asserts that the tracked `.claude/settings.json` registers exactly the hooks of `config/ctx_hook_commands.tsv`: event, matcher, command, timeout, `onFailure: block` on PreToolUse, a command path that resolves to a real script, no other hook, the env mode row (`dual`), the file tracked, the ignore rule allowing exactly `.claude/settings.json`, and no second tracked file under `.claude/`.

## Prerequisites
`python3`, `git`.

## Usage examples
```bash
bash scripts/gates/cm_context_hooks_registered.sh [PROJECT_ROOT]
```

## Output and exit codes
One finding line per problem, then `VERDICT<TAB>PASS|FAIL|BLIND`. Exit 0 PASS, 1 FAIL, 2 BLIND (table, file or python unreadable, or a control needle failed).

## Edge cases
Two control needles run first (known-good document passes, the same with one hook dropped or without `onFailure` fails); a blind checker reports BLIND, never PASS. Outside a git work tree the tracked and ignore checks are skipped with a note.

## Internal behaviour
Read-only; git is only queried (`ls-files`, `check-ignore --no-index`).

## Related scripts
[install_context_hooks](install_context_hooks.md), [cm_context_hooks_registered_mutation_test](cm_context_hooks_registered_mutation_test.md).

## Last verified
2026-12-29: PASS on the worktree. Registration is necessary, not sufficient.
