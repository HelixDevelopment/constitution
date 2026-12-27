# scripts/context/router.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T22:00:00Z |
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
Deterministic, dependency-free task-aware router of the context-efficiency plan (WP3). From a hook-shaped event (a prompt or a tool call) it selects which L2 cards (`should`) and which L3 full anchors (`must`, only for a risky action class) to include, driven by the generated trigger groups (`config/context/group_triggers.json` via `progressive/index.md`), the cards (`progressive/cards.json`) and four small hand-reviewed tables under `config/context/` (`action_classes.json`, `budgets.json`, `path_classes.json`, `governance_rules.json`). SHADOW mode only: it records what it would select to a log and never changes what is loaded. No hook is registered by this tool (WP10) and no carrier is flipped (WP9).

## Prerequisites
`python3` (standard library only), the WP1 layers under `progressive/`.

## Usage examples
```bash
echo '{"tool_name":"Bash","tool_input":{"command":"git push"}}' > p.json
python3 -I scripts/context/router.py --event PreToolUse --payload p.json --window 1M --agent claude
python3 -I scripts/context/router.py --check-data
```

## Output and exit codes
One JSON object on stdout with sorted keys: `action_class`, `action_classes`, `must`, `should`, `pending`, `reasons`, `unresolved`, `fallback` (`bounded` or null), `fallback_classes`, `ids_omitted`, `layers`, `blocked`, `blocked_reason`, `truncated`, `budget_chars`, `catalog_sha256`, `mode` (always `shadow`), `event`, `agent`, `window`. Exit 0 normally, 2 when the catalog or a table is unreadable (the JSON is then the fail-closed result and a risky raw command is still marked blocked); a malformed or empty table, a deeply nested payload or any internal error also gives exit 2 with the fail-closed JSON, never a traceback; with `--check-data` exit 0 clean, 1 table errors, 2 unreadable or malformed (an empty class table or catalog is rejected; the seven required classes must exist). The action class comes only from the command or the paths, never from prompt words; classes are listed in table order, which is risk priority (recursive-delete, push, merge-main, release, credential, governance-edit, component-removal). Limits: at most 4 `must`, 80,000 bytes of `must` bodies, a budget of 3,000 characters below a 200k window, 6,000 at 200k, 9,000 at 1M; a prompt is cut at 20,000 characters and a command at `max_command_chars` (`truncated`); at most `max_listed_ids` ids are listed, `must` kept whole, the rest counted in `ids_omitted`.

## Edge cases
Empty input, no trigger group matched, non-Latin text, or any doubt gives the bounded fallback: the L1 index plus the class names of the table (`fallback_classes`), never silently fewer rules. A low-confidence prompt (no pin hit and a best card-word overlap below 3), a command with a high-risk token that no class matched (`command:risk-token-unclassified`), an indirect command (xargs, eval, unknown wrappers: `command:indirect`), an unclassified tool and a path-less path tool all report `unresolved` and the fallback. An unparseable command that contains a high-risk token is `blocked`. `--declare` can only add anchors. `--mode` accepts only `shadow`. The shadow log (default `$HOME/.local/state/helix-context/router_shadow.jsonl`) holds hashes (salted with a random per-log salt, files mode 0600, directory 0700), never prompt, command or declaration text, logs fail-closed events too, and an unwritable log never changes the result. Sizes are bytes/4 token proxies, not tokenizer counts.

## Internal behaviour
Text is NFKC-normalised, format characters stripped and case-folded; terms match on word boundaries with plural and inflection suffixes (no bare substring). Selection is: action-class anchors, hand-reviewed pins, trigger groups, a ranked fill by card-token overlap (3 per group, 10 in total, prompt events only), path classes; the output never lists the same id in `must` and `should`. The command classifier splits on newlines, `;`, `&&`, `||`, pipes and `&`, descends into if/for/while/`{ }` bodies, strips wrappers with their options (sudo, env, nice, timeout, command, stdbuf and others, absolute verb paths), tolerates git global options and `gh -R`, looks into `bash -c`, heredocs, `$(...)`, backticks, eval and ssh, and matches classes against each simple command; credential and governance classes match any command naming such a file. The fail-closed path decodes the payload JSON before matching the built-in high-risk patterns (bounded quantifiers, so hostile input costs bounded time).

Disclosure: this file is a second selection engine next to `scripts/context/governance_subset.py`; plan section 2.2 said there would be no second selection engine. It is kept separate because the router is shadow-only and event-driven; unifying them is not done. Measured recall: the golden 1.0 is author-labelled and tuned; on the 56 prompts of the unseen reviewer set the recall is 0.3651 (23 of 63 labels; 19 prompts miss silently, 15 flag the fallback), see `router_unseen.md`. Plain-language prompts without a trigger word are largely not matched by this keyword router; that is a known limit, not a fixed one. No clock or random value reaches the output, so equal input gives byte-identical output.

## Round 3 behaviour (PR 147 third review)
- The risk check runs per simple command (`analyse_command`): a class matched by one command never silences a risky word in another (`cat CLAUDE.md; busybox rm -rf /x`). `echo`/`printf` only print, unless a shell reads the output (`echo '...' | bash`): a bare shell emits the `SINK` marker. Substitutions are found outside single quotes and inside double quotes; an apostrophe inside double quotes is a plain character. A command with more than 64 substitutions, or nesting beyond the depth limit, is `command:indirect` with the fallback.
- Two regex sets: `RISK_NARROW` (verbs with risky flags, cannot fire on `find . -name x` or `git tag -l`) classifies the working path; `BUILTIN_HIGH_RISK` (narrow plus broad plain verbs and carrier names) is used only when the tables or the command cannot be read (fail-closed), where a false block is the safe side. The fail-closed path blocks quoted verbs, git options, continuation lines and any text longer than the scan ceiling (100,000 characters, the rest was not read). Flag regexes are linear (no nested quantifiers): 20,000-character hostile inputs finish in about a second.
- The salt file is created through a private temp file and `os.link`, so parallel first runs share one complete salt and keep every log record; a salt shorter than 16 bytes is replaced atomically.
- `tests/context/router_shapes.py` adopts the 103 reviewer shapes (never a silent none: a class or `unresolved` plus the fallback), a masking matrix, the fail-closed pass over the same shapes and the ordinary-command rate; `router_ordinary.txt` is the ordinary-command corpus (fallback share must stay under 10 percent).
- **For WP4 and WP9:** `should` is a ranked suggestion that is NOT complete: a rule missing from `should` does not mean it does not apply. Neither work package may treat `should` as the full set of applicable rules, and neither may act on `action_class == "none"` without `fallback` being null.
- Unseen recall: the 56 prompts were used to choose the all-cards ranking after they were seen, so they are no longer strictly unseen; the 0.3651 figure (23 of 63) is reported as measured and is an optimistic proxy, not pinned or tuned against.

## Round 4 behaviour (PR 147 fourth review: default deny on uncertainty)
- The command classifier uses a token deny-list with exemptions (it does NOT deny every unknown command; uncertainty is flagged only for the listed shapes). A command is trusted for its words only when it is (a) one `echo` or `printf` and nothing else (`plain_print`: no pipe, redirect, process or command substitution, backtick, comment, newline, `$'`, brace group, semicolon or backslash outside single quotes), or (b) a known reader (`cat`, `grep`, `ls`, `head`, `tail`, `diff`, `wc`, `sed -n`, `git log/diff/show/status`, ...) or a run of a gate script, and writes nowhere (no redirect). Every other command that holds a risk token and matches no class is `command:risk-token-unclassified` with the bounded fallback.
- A shell that reads its script from stdin (`| bash -s`, `| sh -`, `/dev/stdin`, `ssh host`, `at now`, `batch`, a runner such as `podman exec c sh`) emits the `SINK` marker and the reason `command:shell-reads-stdin`: unknown code, always flagged.
- `preprocess` cuts unquoted `# comments` out (an apostrophe in a comment no longer opens a quote over the next lines) and decodes `$'...'`. Comment text is still scanned for risk words and is never trusted as inert.
- ONE case-insensitive credential and governance boundary (`CRED_SRC`, `SSH_SRC`, `CRED_SRC2`, `GOV_SRC`) is used by the class table, the healthy risk check and the fail-closed path; `--check-data` rejects a table row that differs from it. It covers `*`, `:`, `~` and bracket forms and mounts such as `-v ~/.ssh:/root/.ssh:ro`.
- The unreadable-catalog path blocks when the scan was cut short (node cap) and when the analyser itself fails. The last quadratic regex (`>` runs) is bounded: `x '>>>...'` at 20,000 characters takes well under a second.
- Every output carries the constant field `should_complete: false`. For WP4 and WP9: `none` with a null `fallback` is NOT safe to act on; act only on `should` together with an explicit class.
- Tests: `router_cases.py` section 9 (H1 to H8), `router_shapes.py` adds the 104 fresh reviewer shapes (each classed or flagged with the fallback, and blocked when the catalog is unreadable). Disclosed: unseen recall is unchanged at 0.3651; the ordinary-command fallback share is measured on the 154-command corpus (see `docs/qa/ctx_wp3/README.md`).

## Related scripts
[cm_context_router](cm_context_router.md), [test_router](test_router.md), [router_shapes](router_shapes.md), [router_golden](router_golden.md), [build_layers](build_layers.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3/README.md` for the captured runs. PROVISIONAL: independent review owed.

## Round 5 behaviour (structural replacement, item CON-PENDING-CTXOPT-WP3-STRUCT, supersedes PR 147)
- Honest scope: the router is a shadow, advisory classifier (`should_complete` is always false). It is a token deny-list with exemptions. It is NOT a general default-deny: a command outside the listed shapes can still yield `none` with a null fallback. WP4 and WP9 MUST NOT read router silence (class `none`, fallback null) as safe; the existing deny hooks stay the enforcing layer.
- Class-level repair of the round-4 findings N1 to N7: the whole command segment is scanned for risk BEFORE any text is cut away. Redirect targets, wrapper and runner prefixes, shell/git/ssh/env options and heredoc bodies are scanned (`emit_dropped`); an exemption (plain print, reader, gate run, data heredoc) drops a hit only when it accounts for ALL the text it removes. Anything that runs unknown code (a shell or interpreter reading stdin, `bash <<< "$X"`, `curl | python3`, `sudo -s`) is the `SINK` marker; an option value that runs a program (`git -c core.pager=`, `ssh -o ProxyCommand=`, `env -S`, `bash --rcfile`) is the `OPTCODE` marker. Both give `unresolved` and the bounded fallback.
- Heredocs are cut by a quote-, comment- and arithmetic-aware scanner before anything else reads the command, so an apostrophe in a body cannot swallow later commands; a body is analysed as code for a shell, interpreter, runner or unknown receiver and is data only for known data receivers (unquoted-delimiter substitutions are still analysed).
- A "reader" that can write or run code is no longer exempt: `sort -o`, `sed` with a non-print script, `git diff --output`/`--ext-diff`, `git grep -O`, `--compress-program`, `rg --pre`.
- File tools and search tools (`Read`, `Edit`, `Write`, `MultiEdit`, `NotebookEdit`, `Grep`, `Glob`) pass their path through the shared credential and governance boundary (`.netrc`, `id_ecdsa`, `*.PEM`, `.aws/config`, `.pgpass`, case-insensitive `claude.md`).
- Path text is normalised (`/./`, `//`) before the class tables run.
- Known residual gaps (outside the stated lists, not claimed closed): writers `uniq OUT`, `yq -i` on a gate file, relative paths after `cd`, `busybox sh`, interpreter file deletion (`perl unlink`, `pathlib`), `glab`, `git checkout -B`/`branch -f`/`subtree push`, `npm publish`, `systemctl suspend`, `kill -9 -1`, `kubectl delete`, `tar --remove-files`. The fuzz covers only the risky verbs it generates.
- Evidence: `tests/context/router_struct.py` (every N1 to N7 shape, a benign silent set, fallback rate on ordinary commands) and `tests/context/router_fuzz.py` (real bash executes each generated case with the risky command replaced by a marker function; an executed case the router calls silent is a miss).
