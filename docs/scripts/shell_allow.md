# scripts/context/shell_allow.py

| Field | Value |
| --- | --- |
| Revision | 1 |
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
Allow-list classifier for one Bash command text. It answers one question: does this text parse fully under a small, strict grammar, and is every simple command an allow-listed verb with modelled arguments and only harmless redirects? If yes the status is `safe`; in every other case it is `unknown`. There is no third answer and no deny-list: anything not understood is unknown. It executes nothing.

## Prerequisites
`python3` (standard library only). Used by `scripts/context/router.py` (loaded by path) and by the tests under `tests/context/`.

## Usage examples
```bash
python3 -I scripts/context/shell_allow.py 'git log | head -20'
python3 -I scripts/context/shell_allow.py --json 'rm tmp.txt'
```

## Output and exit codes
`safe <reason empty>` or `unknown <reason>` on stdout (or one JSON object with `--json`: `status`, `kind` (`''`, `syntax`, `unsupported`, `command`), `reason`, `commands`: argv, redirects, allowed, why). Exit 0 safe, 1 unknown, 2 usage. `kind` `syntax` means a quote that never closes.

## Edge cases
Grammar: words of letters, digits and `_@%+=:,./~*?[]^!-`; single quotes (literal); double quotes holding only text and plain `$NAME`/`${NAME}`; unquoted `$NAME`; `#` comments; separators `;`, `&&`, `||`, `|`, `&`, newline; redirects `>`/`>>` only to `/dev/null`, `/dev/stderr`, `/dev/stdout`, `>&N`, `<&N`, and `<` from a plain relative or absolute path without `..`. Rejected as unsupported: heredocs, here-strings, process and command substitution, backticks, `$'..'`, `$((..))`, `${..:-..}`, backslash, braces, parentheses, `;;`, `&>`, `|&`, `>|`, `<>`, non-ASCII outside quotes, control characters, more than 20,000 characters, 200 commands, 2,000 words. Allow-listed verbs are listed in `ALLOW` (readers, printers, `git` and `gh` read-only sub-commands with flag whitelists, `find` without `-exec`/`-delete`/`-fprint`, `grep`/`rg` without `--pre`, `sed` with `p d q = s///` only, `awk` and `jq` in narrow forms, a fixed list of read-only sub-commands and options of docker/podman/systemctl/pip (no `--host`, `--log`, `show`, `logs`, `inspect`), `--version`/`--help` only (no bare `version`, no go, no npx) of build tools, a `scripts/gates/<name>.sh` with no arguments and no earlier `cd`). Left unknown on purpose: `touch`, `mkdir`, `git add/fetch/ls-remote`, `grep -r`, `kubectl`. A prefix assignment, an expansion as the command word, a variable outside `HOME PWD OLDPWD USER LOGNAME SHELL LANG TERM HOSTNAME TMPDIR PATH`, a variable argument to a command that has options with effects, and secret-looking paths (`/proc`, `environ`, `.env`, key and credential files, `/dev/tcp`, dot-file globs) are unknown. A value taken from the next word may not start with `-`. `ps` takes one word of an exact list, `awk` one fixed program shape (operands: plain relative files, nothing starting with `/`, nothing containing `inet`), `printf` a format with only `%s %d %i %o %u %x %X %c %f %e %E %g %G %%` conversions (no `-v`, no `%n`, no `%q`, no `%(..)T`), any git argument containing `%` is unknown (no custom format), `date` a fixed option list and a `+FORMAT` operand. A word with an unquoted glob character or a leading `~` is unknown unless the verb is `echo`, `ls`, `wc`, `du` or `stat`. Options are matched exactly (no abbreviations). "safe" is about programs run, files written and connections opened (the project files and the files the text names; A listed tool may still create its own first-use state files or start its own helpers: podman (a storage database under the home directory and the setuid `newuidmap`, even for `podman --version`), gh (a device-id file), java (`hsperfdata` under `/tmp`); the phrase "writes no file" means no file of the project and none named by the text, and these tool-state files are a documented residual, not modelled.), not about secrets in the output.

## Internal behaviour
`tokenize` -> `parse` (simple commands with redirects) -> `check_simple` per command (verb lookup, a per-verb validator built on the flag-model helper `scan`) -> `redirect_ok`. The first rejection decides `unknown`; there is no recovery from a parse error.

## Related scripts
[router](router.md), [shell_allow_cases](shell_allow_cases.md), [shell_allow_fuzz](shell_allow_fuzz.md), [test_shell_allow_mutation](test_shell_allow_mutation.md).

## Last verified
2026-12-28: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
