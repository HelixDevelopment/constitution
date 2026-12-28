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
python3 -I scripts/context/router.py --event PreToolUse --payload p.json --window 1000000 --agent claude
python3 -I scripts/context/router.py --check-data
```

## Output and exit codes
One JSON object on stdout with sorted keys: `action_class`, `action_classes`, `must`, `should`, `pending`, `reasons`, `unresolved`, `fallback` (`bounded` or null), `fallback_classes`, `ids_omitted`, `layers`, `blocked`, `blocked_reason`, `truncated`, `budget_chars`, `catalog_sha256`, `mode` (always `shadow`), `event`, `agent`, `window`, `should_complete` (always false). Exit 0 normally; 2 when the catalog, a table or the payload is unreadable (the JSON is then the fail-closed result); with `--check-data` exit 0 clean, 1 table errors, 2 unreadable or malformed.

## Edge cases
A Bash command is SILENT (no class, no fallback, nothing unresolved) only when `shell_allow.analyse` returns `safe`. Otherwise:
- a simple command that matches an action class (recursive delete, push, merge to main, release, credential, governance edit, component removal) is a known risky action: its class is reported and `must` anchors are selected, no extra doubt;
- every other unsafe command carries `unresolved: command:not-allow-listed` and the bounded fallback (the L1 pointer plus the class names), never silence;
- text outside the grammar (a heredoc, a substitution, a group, ...) is `unknown` and carries `command:not-allow-listed`; `command:unparseable` is reserved for text whose quote never closes, and that text, when it also holds a class or a high-risk token, is `blocked` (kept from the old design);
- a command longer than `max_command_chars` carries `command:truncated` and the fallback.
Empty input, no trigger group matched, non-Latin text, or any doubt gives the bounded fallback, never silently fewer rules. `should` is a ranked suggestion and is NOT complete; a rule missing from `should` does not mean it does not apply; WP4 and WP9 must not treat `none` with a null fallback as safe to act on: the shadow log has no field for the allow-list verdict, so a silent result cannot be told from a classified one there, and the enforcing hooks stay in charge. The shadow log holds hashes only, never prompt or command text.

## Internal behaviour
`analyse_command` calls `shell_allow.analyse(command)`. Class detection stays regex based and additive: the class patterns of `action_classes.json` run over the command words of every parsed simple command (and over a best-effort split of the raw text when it does not parse), after git/gh global options are dropped (`git -C d push` reads as `git push`) and with every word suffix tried when the head is a wrapper (`sudo rm ...`). It only ever ADDS reporting: it can never turn an unsafe command into a silent one. `fail_closed_risky` (used when the tables cannot be read) blocks on length over the ceiling, on a built-in high-risk pattern in the raw or quote-stripped text, or in a parsed command, and on any analyser failure.

## Residuals (honest list)
The allow-list is a positive claim only for the commands it models. Known limits, none of which is closed:
1. **Expansion of globs.** A word with an unquoted `*`, `?`, `[` or a leading `~` is unknown unless the verb is one of `echo ls wc du stat` (they list, count or print names and never write). A glob given to any other verb (`cat *`, `uniq *.txt`, `grep x src/*.py`) is unknown, because the expansion can produce option-like names, secret paths (`/pro?/self/enviro?`, `~/.s*/id_*`) or a second file name for a writer (`uniq a b` overwrites `b`). A hostile file name that a glob-safe verb reads as an option can still print more than intended.
2. **State outside the text.** A shell function, alias or PATH shim defined earlier in the calling shell, a changed `PATH`, `GIT_*`/`PAGER` environment variables, repository config (`diff.external`, a `core.pager`, hooks) are not visible. Gate scripts (`scripts/gates/<name>.sh` with no arguments) are the repository's own code and are trusted by name.
3. **Programs inside accepted words.** `jq` and `sed` programs are accepted only in narrow, regex-checked forms (`env`, `-f`, `-i`, `e`/`w` commands refused); `awk` only as one fixed shape (an optional `NR` comparison and `{ print $N, ... }`), because gawk can open `/inet` sockets, read `ENVIRON` and rewrite `ARGV`. A regex is a model of those languages, not a parser.
4. **Variables.** `$NAME` and `${NAME}` (also inside double quotes) are allowed as arguments only of commands whose options cannot run or write anything (`OPTION_SAFE`) and only for the names `HOME PWD OLDPWD USER LOGNAME SHELL LANG TERM HOSTNAME TMPDIR PATH`; every other name (`$_`, `$GITHUB_TOKEN`, `$X`) is unknown, because bash evaluates an array subscript in `printf`/`[`/`test` arguments and a variable may hold an option or a secret. `printf`, `[` and `test` take no variable at all. Whether an empty or option-like value of a listed name is harmless is not checked.
5. **Class detection on the unknown path is best effort and over-detects.** It never lowers safety, but a report of "class push" for a quoted string that merely contains the words is possible.
6. **Intentionally unknown.** `git commit/merge/rebase/checkout/switch/stash/clone/add/fetch/ls-remote` (hooks, working-tree and ref changes, network), `touch`, `mkdir`, `grep -r`, `diff -r`, `rg --hidden`, `kubectl`, `npx`, `go`, `npm` (its help writes a log under the home directory), `docker/podman top` (prints process environments), git `--sort` on branch, tag and for-each-ref (a `signature` key starts gpg), `pip list --outdated` (network), `git log --show-signature` and any git argument containing `%` (a `%G..`, `%+G..` or `%(signature)` placeholder starts gpg; no custom format is modelled), `printf -v` and printf conversions beyond a fixed list (`%n` assigns a variable), awk operands starting with `/` or containing `inet` (gawk opens sockets from `/inet/`, `/inet4/`, `/inet6/` file names), `file -z` (starts decompressors), `ps` outside an exact list (`ps -auxe` prints other processes' environments), `date` with a bare number (sets the clock), `docker`/`podman` outside a short read-only list, every interpreter run (`python3 x.py`, `node`, `make`, `npm`, `go`, `cargo`, `bash x.sh`; only a fixed version/help flag is safe), every file write (`> out.txt`), heredocs, command substitution, subshells, control flow, wrappers (`env`, `sudo`, `nice`, `timeout`, `xargs`, `eval`, `exec`, `source`), package managers, `curl`, `ssh`. This is the false-unknown cost of the design; see the measured rates below.
7. **Scope of the proof.** Three oracles: the two fuzz oracles show that, for generated shapes, nothing outside the analyser's own list ran and nothing was written (the fuzz stubs the allow-listed programs, but runs shell builtins for real); the real-program check (`shell_allow_realprog.py`) runs the real programs with poison tails (new names, `--output=`, glob and numeric operands) in a throw-away repository and compares directory, home directory, network-helper and clock effects. It takes a sample STRATIFIED by verb, sub-command and option plus a list of pinned effect shapes that it runs whenever the analyser calls them safe; it is a sample of about 300 runs by default, not a proof, and it cannot see an effect that needs a repository configuration or a signed commit. Where `unshare -rn` is denied the network verbs (`gh`, `pip`, `systemctl`, `docker`, `podman`, `npm`) are NOT run and the run says so.
8a. **Tool state.** A listed tool may still create its own first-use state files or start its own helpers: podman (a storage database under the home directory and the setuid `newuidmap`, even for `podman --version`), gh (a device-id file), java (`hsperfdata` under `/tmp`); "writes no file" means no file of the project and none named by the text, and these tool-state files are a documented residual, not modelled.
8. **Secret output.** `safe` says nothing about what the output holds (`rg -g '*' KEY` or `-g '*env'` prints a hidden `.env`, `git config --get http.extraheader` and `cat .envrc` print credentials, `rg -a KEY /dev/fd/..` prints rg's own environment): `git log -p`, `git show`, `cat` of a tracked `.env`, `ps -ef` arguments, unit or container output may print a secret into the context. Obvious secret paths (`/proc`, `environ`, `.env`, ssh/aws/gnupg/kube/docker directories, `*credentials*`, key files, dot-file globs) are unknown, but this is a name list, not a guarantee.
9. **Network.** `gh` (read sub-commands) and `systemctl status`-class reads may contact a network or a service; `--host`-style options are not in the tables, and `/dev/tcp` redirects are unknown.
10. **`cd`.** After a `cd` in the same text a relative gate script is unknown; other relative words are only checked by name, so `cd other; cat x` names another file than the router assumed.

Measured false-unknown rate (2026-12-28, the benign commands reported by the reviewers and the project's ordinary-command corpus): see `docs/qa/ctx_wp3_allowlist/README.md`. The router returns the bounded fallback, which costs tokens, not correctness.

## Related scripts
[shell_allow](shell_allow.md), [cm_context_router](cm_context_router.md), [test_router](test_router.md), [router_golden](router_golden.md), [shell_allow_cases](shell_allow_cases.md), [shell_allow_fuzz](shell_allow_fuzz.md), [router_fuzz](router_fuzz.md), [test_shell_allow_mutation](test_shell_allow_mutation.md).

## Last verified
2026-12-28: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
