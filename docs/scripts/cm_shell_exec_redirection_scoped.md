# cm_shell_exec_redirection_scoped.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Declared NOT-CHECKED](#declared-not-checked)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The `CM-SHELL-EXEC-REDIRECTION-SCOPED` gate for **§11.4.67(6)**, which the anchor states verbatim: a command-less
`exec` *"applies EVERY redirection on its line to the CURRENT shell PERMANENTLY"*, so *"a bare `exec N>file ...
2>/dev/null` in sourced code is a review defect + greppable gate class"*. The incident it records: a sourced lock
helper silenced the operator's interactive-shell stderr for the shell's lifetime, so one provider launch left the
terminal unable to print any error.

The gate decides that class mechanically — a line whose command word is `exec` with **no command and no argument**
(all remaining words are redirections), carrying a stderr **discard** (`2>/dev/null`), and **not** brace-scoped
(`{ exec …; } 2>/dev/null`) and **not** subshell-scoped.

| Id | Asserts |
| --- | --- |
| `C0` | control needle: one bare discard is flagged; brace-scoped, exec-with-command and stdout-only forms are not |
| `C1` | a non-empty shell file set was enumerated (zero files ⇒ BLIND) |
| `C2` | no in-scope file carries the bare-discard shape |

## Prerequisites
- `bash`, `python3`, `git` (optional — used for `ls-files` when the root is a work tree), `mktemp`.

## Usage examples
```bash
scripts/gates/cm_shell_exec_redirection_scoped.sh                  # the repository
scripts/gates/cm_shell_exec_redirection_scoped.sh --root /path/to/project --quiet
```

## Edge cases
- **A tree that is not a git repository** (the mutation harness's scratch trees) — files are enumerated with `find`,
  so the same verdict applies without an index.
- **Empty tree** — BLIND (exit 2), never a vacuous PASS.
- **A brace-scoped single-line form** — skipped before tokenisation, so the fix is always accepted.
- **`exec <command> 2>/dev/null`** — out of class: the redirections belong to the new process.

## Internal behaviour
Python tokenises just enough shell to decide the shape: every word after `exec` must be a redirection, at least one
must be `2>/dev/null`, and the line must not open with `{` or `(`. Read-only; the needle tree is a `mktemp -d`.

## Declared NOT-CHECKED
1. `2>&1` combined with `> /dev/null` — the reversible save/restore idiom (the corpus's `scripts/forge/lib/credentials.sh`
   saves fd 4 and restores it). Deciding whether a restore exists needs data-flow analysis across functions, which a
   line scanner cannot honestly claim; it stays a §11.4.142 review obligation.
2. `exec` with a command word, and stdout-only redirection — deliberately out of the class.

## Related scripts
- `cm_shell_exec_redirection_scoped_mutation_test.sh` — the paired §1.1 mutation test (9 cases).
- `cm_script_target_shell_parseable.sh` — the neighbouring §11.4.67 shell-quality gate (parse cleanliness).

## Last verified
2026-12-07 — gate PASS over 1854 tracked shell files (0 hits); mutation test 9/9 GREEN.
