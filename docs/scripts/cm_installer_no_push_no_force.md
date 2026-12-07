# cm_installer_no_push_no_force.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [(a) STRUCTURE — a real shell lexer, not a regex](#a-structure-a-real-shell-lexer-not-a-regex)
  - [(b) ALLOW-LIST OF EXTERNAL COMMANDS](#b-allow-list-of-external-commands)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-INSTALLER-NO-PUSH-NO-FORCE`.

The installer and the updater promise: **never push, never force, never rewrite history, never delete
recursively, never run dynamic code** (§11.4.113, §9.2, §11.4.287). A lexical denylist cannot be complete —
`git ${P}ush`, `$'\x70ush'`, `printf … | bash` and `p\ush` all hide the word — so the promise rests on an
**allow-list enforced at runtime** and on a ban of every way around it.

**Scanned by default:** `scripts/install_constitution.sh` and `scripts/update_constitution.sh`.

### (a) STRUCTURE — a real shell lexer, not a regex
A shell lexer (quotes, `$(…)`, backticks, `${…}`, `$'…'`, heredocs, arrays, case patterns, `[[ ]]`) finds every
simple command **also inside `$(…)` and backticks**, and fails on:

- `git` as a command anywhere outside the two exact permitted lines in `hi_gx` (including behind
  `command`/`env`/`timeout`/`xargs`/`nice`/`exec`/`hi_user_umask` …);
- a **dynamic** command word (`$var`, `"$@"`, `$(…)`, `` `…` ``, `$'…'`);
- `eval`; `source` / `.`;
- `bash`/`sh`/`zsh`/… other than the listed exact script runs (so no `-c`, no stdin, no pipe or here-string
  into a shell);
- `python -c` with a non-literal program, and a non-quoted heredoc feeding python;
- `perl` / `ruby` / `node` / `php` / `lua`;
- `find -exec` / `-delete`; a recursive `rm`; `alias`;
- a second definition of `hi_gx` / `hi_gx_check` / `hi_gx_refuse`, or a function named `git` / `command`;
- a git word inside an array literal;
- every `hi_gx` / `hi_git` / `hi_git_url` call whose subcommand is dynamic, unknown or not on the allow-list, or
  whose `-c` is not `protocol.file.allow=always`.

### (b) ALLOW-LIST OF EXTERNAL COMMANDS
Every command word that is not a function of the file, a shell builtin on the SAFE list, a git wrapper or a
handled form must be on the external allow-list **with its permitted argument shape**:

- read-only utilities (`cat`, `grep`, `tr`, … with no output-file option);
- file-changing ones (`remove`, `mkdir`, `rmdir`, `mktemp`, `chmod`, `kill`, `touch`, `cp`, `ln`, `mv`) only as
  an **exact `(function, command text)` pair**;
- `shopt` only as an exact pair (option list included) — it changes how bash parses and expands;
- `sed` and `awk` only with a **listed** program text (no `-i`, `-f`, `w`/`e`/`r` commands, `system()`,
  `getline`);
- `python` only with a literal program (`-c LITERAL`, or `-` with a quoted heredoc) passing an AST check
  (imports from a short list; no `open()` for writing, `exec`/`eval`/`compile`/`__import__`, no
  `os`/`subprocess`/…);
- a **git call that changes anything** (`add`, `rm`, `checkout`, `commit`, `init`, `clone`, `fetch`,
  `submodule`, config writes, `remote set-url`) only as an exact pair.

Anything else (`tar`, `patch`, `unlink`, `ex`, `ed`, `perl`, …) FAILs as *"not on the allow-list"*. This
**replaces a deny-list that every new command word could walk around**. Every listed pair, program text and
exemption must still be **used** by a scanned line — an unused exemption is itself a finding.

## Prerequisites
- `bash`, `python3`.
- The two installer scripts at their default paths, or `--file` overrides.

## Usage examples
```bash
# the default scope: install_constitution.sh + update_constitution.sh
bash scripts/gates/cm_installer_no_push_no_force.sh

# a specific file (how the mutation test aims the gate at a mutant)
bash scripts/gates/cm_installer_no_push_no_force.sh --file /tmp/mutant/install_constitution.sh

# several files
bash scripts/gates/cm_installer_no_push_no_force.sh --file a.sh --file b.sh
```
Flag: `--file <path>` (repeatable), `-h|--help`. Nothing else.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — no structural finding, and every command is on the allow-list. |
| `1` | **FAIL** — findings printed as `file:line`. |
| `2` | **BLIND** — a scanned file is unreadable, `python3` is missing, or the instrument's own self-check failed. |
| `64` | Usage error — `--file` without a value. |

The BLIND path matters more than usual here because the gate is **self-checked**: line 1461 records *"the
environment recorder saw no git call (blind)"* and the `MUST_FIND` / `MUST_PASS` suite (line 1621) asserts the
instrument can still detect each obfuscation shape while not flagging the sanctioned ones. If either fails, the
instrument is blind and the gate says **BLIND**, never PASS. So exit 2 means **the scanner, not your script, is
the problem** — a clean exit 0 is the only result that carries weight.

## Edge cases
- **Every obfuscation shape must be caught**: `${P}ush`, `$'\x70ush'`, `p\ush`, `x=pu; ${x}sh`, `$(printf pu)sh`,
  `-c alias…`, `--git-dir…` — each must return the failing verdict. The mutation test asserts exactly this set.
- **Exact pairs are fragile by design.** Editing a line that was exempted makes it a finding again. That is the
  intended behaviour: the exemption was granted to *that* command text, not to that command name.
- **An unused exemption is a finding.** Otherwise the allow-list accretes permissions nobody exercises.
- **`--file` is the isolation seam** — point it at a sandboxed copy so the real tree is never mutated
  (§11.4.84).
- **Honest scope (§11.4.6).** This gate proves the two installer scripts contain no permitted route to push,
  force, history-rewrite, recursive delete or dynamic execution **within the lexer's model of shell**. It is a
  strong allow-list, not a proof of program equivalence; §11.4.142 review and §11.4.287's runtime guard remain
  the other layers.

## Internal behaviour
Resolves the file list, guards readability of each and `python3` presence as BLIND (2), then runs an embedded
Python program containing the lexer and the allow-list tables (`hi_backup_dir`, `hi_lock`, `hi_restore`, … are
the exact pairs). It first runs the `MUST_FIND` / `MUST_PASS` self-checks; a self-check failure is BLIND. Only
then does it scan the real files and print findings as `file:line`. Read-only.

## Related scripts
- `scripts/gates/cm_installer_no_push_no_force_mutation_test.sh` — the paired §1.1 mutation test; it injects each
  obfuscation shape and proves the gate returns the failing verdict.
- `scripts/gates/cm_installer_script_modes.sh`, `cm_installer_snippets_consistent.sh`,
  `cm_installer_truncation_safe.sh` — the other installer-family gates.
- `scripts/hooks/guard-destructive-paths.py` — the §11.4.287 runtime guard.

## Last verified
2026-12-04 — the lexer scope, allow-list rules, self-check BLIND rule, flags and exit contract read from
`scripts/gates/cm_installer_no_push_no_force.sh` (1680 lines) in this worktree.
