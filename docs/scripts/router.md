# scripts/context/router.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-27T22:00:00Z |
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

## Round 4 behaviour (PR 147 fourth review: deny-list on uncertainty)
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
- Class-level repair of the round-4 findings N1 to N7: the whole command segment is scanned for risk BEFORE any text is cut away. Redirect targets, wrapper and runner prefixes, shell/git/ssh/env options and heredoc bodies are scanned (`emit_dropped`); an exemption (plain print, reader, gate run script path, data heredoc) is meant to drop a hit only when it accounts for the text it removes; the exemption holds for the shapes the code lists (round 6 narrowed the gate-run and heredoc exemptions to exactly that), not for every input. Anything that runs unknown code (a shell or interpreter reading stdin, `bash <<< "$X"`, `curl | python3`, `sudo -s`) is the `SINK` marker; an option value that runs a program (`git -c core.pager=`, `ssh -o ProxyCommand=`, `env -S`, `bash --rcfile`) is the `OPTCODE` marker. Both give `unresolved` and the bounded fallback.
- Heredocs are cut by a quote-, comment- and arithmetic-aware scanner before anything else reads the command, so an apostrophe in a body cannot swallow later commands; a body is analysed as code for a shell, interpreter, runner or unknown receiver and is data only for known data receivers (unquoted-delimiter substitutions are still analysed).
- A "reader" that is known to write or run code is not exempt: `sort -o`, `sed` with a script that is not a plain print/delete/quit/`s///p`, `git diff --output`/`--ext-diff`/`--textconv`, `git grep -O`, `--compress-program`, `rg --pre`, and any unique prefix of those long options (`--outp`). The exemption is a list of known-safe shapes; an option it does not know is NOT proven to be data.
- File tools and search tools (`Read`, `Edit`, `Write`, `MultiEdit`, `NotebookEdit`, `Grep`, `Glob`) pass their path through the shared credential and governance boundary (`.netrc`, `id_ecdsa`, `*.PEM`, `.aws/config`, `.pgpass`, case-insensitive `claude.md`).
- Path text is normalised (`//`, `/./`, `..` by `posixpath.normpath`) for the file tools; for a Bash command only `//` and `/./` are collapsed, and a symlink, a relative path after `cd` or a variable is not resolved.
- Known residual gaps of round 5: superseded by the "Residual gaps" list in the round 6 section below (`uniq OUT` and `yq -i` are closed there).
- Evidence: `tests/context/router_struct.py` (every N1 to N7 shape, a benign silent set, fallback rate on ordinary commands) and `tests/context/router_fuzz.py` (real bash executes each generated case with the risky command replaced by a marker function; an executed case the router calls silent is a miss).

## Round 6 behaviour (PR 152 second review: S1 to S12 as classes)
Still a shadow, advisory classifier built as a deny-list with exemptions; it is NOT a default-deny and its silence (class `none`, fallback null) is not a safety statement (WP4 and WP9 must not read it as one).
- S1 heredoc bodies that can become code: a body given to a data receiver (`cat`, `tee`, `git commit`) is exempt only when the output is prose: it is piped on, written to a file whose name is not plainly prose (`.md .txt .log ...`, `/dev/null`), or used as an argument inside a command substitution that is not an argument of a prose command (`python3 -c "$(cat <<E ...)"`), then the body is analysed as shell (`cat > run.sh`, `tee .git/hooks/x`). A body for a non-shell receiver that holds a risk word is also kept as the plain string `<heredoc-body> ...`, so the reader exemption never applies to interpreter code (S7).
- S2 the heredoc delimiter is read as a shell word (`E'O'F`, `"E"OF`, `\EOF`, `$'EOF'`); an unreadable delimiter fails closed (the analyser raises, the router blocks or flags).
- S3 reader options: long options are matched by unique prefix (`--outp`), `sort`/`tree`/`less` `-o`/`-O`, `less`/`more` `+cmd`, `yq -i`, `uniq IN OUT`, `git grep -O`, `--textconv`, `--ext-diff`, `--compress-prog`, `--open-files-in-pager`, `--pager`, `rg --hostname-bin` are code or writers and make the reader a plain command.
- S4 a redirection glued to a separator (`;>o`, `&&</dev/null`, `|&>o`) is cut into a separator and a redirection token, and a command that starts with redirections is read from its verb.
- S5 the gate-run exemption covers the script path only; the arguments are classed and risk-scanned as a command of their own.
- S6 shells: `-o`/`-O`/`--rcfile` arguments are consumed, a version suffix is stripped (`python3.11`), `source`/`.` of `<(...)`, `/dev/...`, `-` or nothing, `python3 -c "$X"`, `bash <(...)`, `scp -S`, `sftp -o`, `tar --checkpoint-action` are unknown code (`SINK`/`OPTCODE`).
- S8 `Grep`/`Glob` `path`, `glob` and (Glob) `pattern` pass through the credential boundary, with brace expansion and a wildcard rule for file names that can name a credential file (`**/.e*`, `*.pem`, `id_*`); Edit/Write paths are checked in raw and normalised form. New credential names: `.docker/config.json`, `gh/hosts.yml`, `.htpasswd`, `.vault-token`, `*.kdbx`, `*.tfstate`, `/etc/shadow`, `/etc/gshadow`, `/etc/sudoers` (also added to `config/context/action_classes.json`; `router.py --check-data` keeps the two copies equal).
- S9 variables and options that name a program: a code-running environment variable (`GIT_SSH_COMMAND`, `GIT_PAGER`, `PAGER`, `BASH_ENV`, `LD_PRELOAD`, ...) with a value other than a known inert one (`true`, `cat`, `less`) is `OPTCODE` also after `export`; git `--upload-pack`, `--exec`, `rebase -x`, `bisect run`, `submodule foreach`, `clone -c`, `--attr-source`; `ssh -F` and `-o` with Include/Match/ProxyJump/Command/Exec.
- S12 labels: ordinary `sed -n '/a/,/b/p'` and `s///p` are readers (no `reader-runs-code`), `node -v` is not `shell-reads-stdin`.
- The timing checks of `router_cases.py` now measure the CPU seconds of the child (`resource.getrusage`), not wall-clock, so a loaded host cannot fail them.

### Residual gaps (known, not closed; the router is silent or only partly flags these)
- Verbs with no class and no risk token: `reboot`, `shutdown`, `systemctl suspend`, `dropdb`, `terraform destroy`, `docker volume rm`/`prune`, `kubectl delete`, `kill -9 -1`, `npm publish`, `glab mr merge`, `gh auth status --show-token`, `git checkout -B`/`branch -f`/`subtree push`, `tar --remove-files`, `make clean`.
- Programs run through a wrapper or an interpreter the router does not model: `busybox sh`, `awk 'BEGIN{system(..)}'`, `nohup`/`time`/`watch`/`script -c`, `perl -e 'unlink ..'` and `pathlib` deletes written without a listed risk word, a script written in one command and run by name in a later one (only the heredoc and `cat >` shapes above are read), `bash` reading a file the text does not show.
- Paths: relative paths after `cd`, symlinks, a variable holding a path, case variants outside the listed credential names, a glob whose file-name part has fewer than two literal characters (`**/.?`).
- Options of readers and tools not on the lists in S3 and S9; an option prefix that is also a prefix of a safe option (the prefix match is deliberately broad, so it over-flags `--p...` of a reader rather than under-flags).
- Fuzz and tests only cover the shapes they generate; the S-fragments are in `router_fuzz.py` (glued redirects, concatenated delimiters, source from stdin heredocs, leading redirects, env prefixes). Wrong-label risk: `reader-runs-code` and `option-runs-code` are reasons, not guarantees of the kind of code.
- The 4 mutants the reviewer found surviving (O2 `ssh -o` list, O6 `perl` as data receiver, O7 `--textconv`, O8 sed `w`) are adopted as `R2-O2`, `R2-O6`, `R2-O7`, `R2-O8` in `tests/context/test_router_mutation.sh` with the cases in `router_struct.py`; `R2-O7` is recorded equivalent as a single-line mutant (`--textconv` is also in the git sub-option list), so its behaviour is covered by cases, not by a killed mutant.
