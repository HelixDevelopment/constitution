# scripts/context/router.py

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
- [Residuals (honest list)](#residuals-honest-list)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Deterministic, dependency-free task-aware router of the context-efficiency plan (WP3). From a hook-shaped event (a prompt or a tool call) it selects which L2 cards (`should`) and which L3 full anchors (`must`, only for a risky action class) to include, driven by the generated trigger groups, the cards (`progressive/cards.json`) and four small hand-reviewed tables under `config/context/` (`action_classes.json`, `budgets.json`, `path_classes.json`, `governance_rules.json`). SHADOW mode only: it records what it would select to a log and never changes what is loaded. No hook calls it, no carrier is flipped, and `should_complete` is the constant `false`: the existing deny hooks stay the enforcing layer, so landing this tool makes nothing less safe.

This is the structural replacement of the first router (PR 152, a text deny-list scanner). That design was reviewed three times; each round found new shell spellings it did not list (file-then-run, a wrapper before unknown code, `$'..'` and comments desynchronising the quote scanner), and the third review concluded that a deny-list cannot close the class. The replacement inverts the default: **silence has to be earned**.

## Prerequisites
`python3` (standard library only). The sibling module `scripts/context/shell_allow.py` (loaded by path, because the router runs under `python3 -I`). If that module cannot be loaded every command is `unknown` (the safe direction).

## Usage examples
```bash
echo '{"tool_name":"Bash","tool_input":{"command":"git status"}}' > p.json
python3 -I scripts/context/router.py --event PreToolUse --payload p.json --window 1M --agent claude
python3 -I scripts/context/router.py --check-data
```

## Output and exit codes
One JSON object on stdout with sorted keys: `action_class`, `action_classes`, `must`, `should`, `pending`, `reasons`, `unresolved`, `fallback` (`bounded` or null), `fallback_classes`, `ids_omitted`, `layers`, `blocked`, `blocked_reason`, `truncated`, `budget_chars`, `catalog_sha256`, `mode` (always `shadow`), `event`, `agent`, `window`, `should_complete` (always false). Exit 0 normally; 2 when the catalog, a table or the payload is unreadable (the JSON is then the fail-closed result); with `--check-data` exit 0 clean, 1 table errors, 2 unreadable or malformed.

## Edge cases
A Bash command is SILENT (no class, no fallback, nothing unresolved) only when `shell_allow.analyse` returns `safe`. Otherwise:
- a simple command that matches an action class (recursive delete, push, merge to main, release, credential, governance edit, component removal) is a known risky action: its class is reported and `must` anchors are selected, no extra doubt;
- every other unsafe command carries `unresolved: command:not-allow-listed` and the bounded fallback (the L1 pointer plus the class names), never silence;
- text that cannot be parsed (an unsupported construct) carries `command:unparseable` and the fallback; text whose quote never closes AND that holds a class or a high-risk token is `blocked` (kept from the old design);
- a command longer than `max_command_chars` carries `command:truncated` and the fallback.
Empty input, no trigger group matched, non-Latin text, or any doubt gives the bounded fallback, never silently fewer rules. `should` is a ranked suggestion and is NOT complete; a rule missing from `should` does not mean it does not apply; WP4 and WP9 must not treat `none` with a null fallback as safe to act on without reading `shell_allow` status in the shadow log and keeping the enforcing hooks. The shadow log holds hashes only, never prompt or command text.

## Internal behaviour
`analyse_command` calls `shell_allow.analyse(command)`. Class detection stays regex based and additive: the class patterns of `action_classes.json` run over the command words of every parsed simple command (and over a best-effort split of the raw text when it does not parse), after git/gh global options are dropped (`git -C d push` reads as `git push`) and with every word suffix tried when the head is a wrapper (`sudo rm ...`). It only ever ADDS reporting: it can never turn an unsafe command into a silent one. `fail_closed_risky` (used when the tables cannot be read) blocks on length over the ceiling, on a built-in high-risk pattern in the raw or quote-stripped text, or in a parsed command, and on any analyser failure.

## Residuals (honest list)
The allow-list is a positive claim only for the commands it models. Known limits, none of which is closed:
1. **Expansion of globs.** `ls *` is safe by the text, but a file in the current directory named like an option (`--pre=x`) is an option after expansion. Only options of commands in `OPTION_SAFE` are tolerated this way; commands with flag tables (`rg`, `find`, `sed`, `git`) accept globs only as operands, but a hostile file name can still become an option of those.
2. **State outside the text.** A shell function, alias or PATH shim defined earlier in the calling shell, a changed `PATH`, `GIT_*`/`PAGER` environment variables, repository config (`diff.external`, a `core.pager`, hooks) are not visible. Gate scripts (`scripts/gates/<name>.sh` with no arguments) are the repository's own code and are trusted by name.
3. **Programs inside accepted words.** `jq`, `awk` and `sed` programs are accepted only in narrow, regex-checked forms (no `system`, `getline`, pipes, output redirection, `ENV`, `-f`, `-i`, `e`/`w` commands), but a regex is a model of those languages, not a parser.
4. **Variables.** `$NAME` and `${NAME}` (also inside double quotes) are allowed as arguments only of commands whose options cannot run or write anything (`OPTION_SAFE`); a variable that names a credential (`KEY`, `TOKEN`, `SECRET`, `PASS`, `CRED`, `AUTH`) is unknown. Whether an empty or option-like value is harmless is not checked.
5. **Class detection on the unknown path is best effort and over-detects.** It never lowers safety, but a report of "class push" for a quoted string that merely contains the words is possible.
6. **Intentionally unknown.** `git commit/merge/rebase/checkout/switch/stash/clone` (hooks and working-tree changes), every interpreter run (`python3 x.py`, `node`, `make`, `npm`, `go`, `cargo`, `bash x.sh`), every file write (`> out.txt`), heredocs, command substitution, subshells, control flow, wrappers (`env`, `sudo`, `nice`, `timeout`, `xargs`, `eval`, `exec`, `source`), package managers, `curl`, `ssh`. This is the false-unknown cost of the design; see the measured rates below.
7. **Scope of the proof.** The two fuzz oracles (below) prove that, for generated shapes, nothing outside the analyser's own allow-list ran and nothing was written; they do not run the real programs, so the per-verb flag tables are tested by known-answer cases and mutation, not by execution.

Measured false-unknown rate (2026-12-28, the benign commands reported by the reviewers and the project's ordinary-command corpus): see `docs/qa/ctx_wp3_allowlist/README.md`. The router returns the bounded fallback, which costs tokens, not correctness.

## Related scripts
[shell_allow](shell_allow.md), [cm_context_router](cm_context_router.md), [test_router](test_router.md), [router_golden](router_golden.md), [shell_allow_cases](shell_allow_cases.md), [shell_allow_fuzz](shell_allow_fuzz.md), [router_fuzz](router_fuzz.md), [test_shell_allow_mutation](test_shell_allow_mutation.md).

## Last verified
2026-12-28: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
