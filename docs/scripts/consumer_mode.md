# scripts/context/consumer_mode.sh — consumer import forms: check, pin-full, opt-in, undo (WP12)

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-25 |
| Last modified | 2026-12-27T11:32:38Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Manages how a consumer project imports the constitution. `check` is read-only and reports whether the consumer is safe when the constitution's carriers become thin; `pin-full` replaces the thin import with the pinned import of the full carrier under the heading `## INHERITED FROM <path>/CLAUDE.md`; `opt-in` returns to the thin import and is refused unless the hooks are registered and an attestation file is given; `undo` restores the backup. Both layouts (`submodules/constitution` and legacy `constitution`) are handled.

**What `check` calls unsafe (round 2).** A thin import (or setup's `> Base agent rules:` text pointer) is safe only when (a) the constitution's CLAUDE.md is non-empty while the carrier form is `full`, or (b) both SessionStart and PreToolUse in `.claude/settings.json` or `settings.local.json` run a hook command that names an EXISTING file under the marker (`HELIX_CTX_HOOK_MARKER`, default `scripts/context/hooks/`), outside a shell comment, with `disableAllHooks` not true in either file. A carrier form that cannot be read (unreadable table, no CLAUDE.md row, a value other than full/core/cards) is `unknown` = unsafe; an absent table is an old checkout = `full`. Import lines inside fenced code blocks never count; a trailing space or CR, `@./x` and an absolute `@<root>/x` are the same import (as setup accepts them); a symlinked CLAUDE.md is read through but never written. An empty or missing full text makes a pin unsafe. The printed fix command is shell-quoted; with no import line `check` does not suggest `pin-full`.

**Fences and hook commands (round 3, superseded in part by round 2 of the follow-up below).** Fence tracking follows CommonMark with a container stack: a fence opens with three or more backticks or tildes; the closing line uses the same character, at least as many characters, nothing after it; a backtick fence whose info string holds a backtick is not a fence; open list items (content columns, lazy continuation, empty items, tabs) decide where a list fence ends. Hooks: see the closed list below.

**Follow-up round (Roadmap-Item CON-PENDING-CTXOPT-WP12-FU, round 2): the hook recogniser is a closed list, not a shell parser.** A registered command counts only when it is (1) byte for byte the form declared for that event in the optional table `config/ctx_hook_commands.tsv` (rows `EVENT<TAB>COMMAND<TAB>FILE`; `{REL}` is the checkout path; FILE is relative, has no `..`, must exist under the constitution, and must appear in the command; CRLF and a missing final newline are read; a malformed row is ignored and reported once), or (2) a template: `[timeout N[smhd] ](bash|sh|python3|node) PATH`, one line, single spaces, no flags, with PATH `"$CLAUDE_PROJECT_DIR/rel"`, `$CLAUDE_PROJECT_DIR/rel` (also the `${...}` spelling; refused when the project root holds a character outside `[A-Za-z0-9_./:@%+,=-]`) or a project-root-relative `rel`; `rel` contains the marker, has no `..` or `//`, exists and is readable under the project root (a constitution-relative path exits 127 from there and is refused, F2), fits the interpreter (`.sh`/`.bash` for bash and sh, `.py` for python3, `.js`/`.mjs`/`.cjs` for node) and, when the table exists, is a file the table declares (a table with no valid row refuses templates). A command holding a line break or CR is skipped. **Refused on the safe side** (they may run the hook, but are not recognised): any flag (`bash -e`, `timeout -k`), `nice`, `env`, `nohup`, `ionice`, `sudo`, redirects, `|| true`, `; exit 0`, `&&` chains, `cd d && bash H`, `if [ -f H ]`, `. H`, `time`, `bash -o pipefail`, `bash -c`, `eval`, wrapper scripts, a path with a space. Fix: register `bash <project-relative hook>` or the declared form. *Fences (B2, F3, F4):* see the container-stack model above. *R4:* a heading inserted before a last-line import takes the file's CRLF. *R5:* the project root reaches `awk` through the environment.

**Write safety (F1).** Writes go to a temporary file in the same directory; every write status is checked (including the last command and the flush); the temporary file is verified before the rename (size = head + inserted + tail, the unchanged head and tail byte-compared with the original); the hash-verified backup is under `<git-dir>/helix-consumer-mode/` (directory 0700, files 0600) and the state row is written BEFORE the rename. A failed or short write never replaces CLAUDE.md (exit 2, original untouched, temporary file removed also on INT/TERM). After the rename the result is re-hashed and the import state re-checked; a failed post-check is restored through `undo` (exit 1), and if the restore itself fails the exit is 4 and the message prints the backup path to copy back. Mode, CRLF, a missing final newline and a BOM on the import line are kept byte for byte.

**`opt-in` evidence is an attestation, not proof (F6).** `--live-evidence <file>` must hold a line at column 1 `HELIX-CTX ACTIVE ts=<epoch seconds> project=<canonical project root>`; the project must equal this root, `ts` must be within `HELIX_CTX_EVIDENCE_WINDOW_S` (default 86400 s, future skew at most 300 s) and the file's own mtime must be within the same window. Anyone who can write a file can forge such a line; the residual (proof that a live agent session ran the hooks) is closed only by the live-session proof of WP9. `opt-in` does NOT register hooks (that is the operator's step; this deviates from the plan text that implied it) and on an already thin consumer it returns the result of `check`.

**Timeouts (F10).** Callers (`update.sh`, post-update STEP 4h, `setup.sh`) run `check` under `timeout -k 5 ${HELIX_CTX_CHECK_TIMEOUT:-60}` with stdin detached; a timeout is reported as a warning "check timed out and was skipped" and never fails the caller.

## Prerequisites

`bash`, `git`, `jq`, `sha256sum`, `stat`, `awk`.

## Usage examples

```bash
bash scripts/context/consumer_mode.sh check --root <project>
bash scripts/context/consumer_mode.sh pin-full --root <project>
bash scripts/context/consumer_mode.sh opt-in --root <project> --live-evidence <file>
bash scripts/context/consumer_mode.sh undo --root <project>
```

## Exit codes

`0` ok or done; `1` unsafe or refused, or the post-check failed and the original was restored (the message names the fix command); `2` usage error or an error with nothing changed (including a failed or short write); `3` not applicable (no constitution checkout under the root); `4` renamed in, post-check failed AND the restore failed (the message prints the backup path).

## Edge cases

Refuses `pin-full`/`opt-in`/`undo` writes through a symlinked `CLAUDE.md`, a missing or empty full text (never pins to a path that does not exist), no import line, and more than one import line. `undo` refuses when `CLAUDE.md` changed after the recorded operation or the backup hash differs, and is a no-op when the file already equals the backup. Honest boundary: the tests cover fixtures only (real ENOSPC on a size-limited tmpfs via `bwrap`, failing writers as PATH shims); no live agent session was run; whether Claude Code ignores imports in code fences was taken from its documented behaviour and not re-tested live; the inserted-bytes comparison is defense in depth that no mutation can isolate (the writer is a shell builtin); the post-check after `opt-in` is effectively unreachable defensive code.

## Related scripts

`scripts/setup.sh`, `scripts/install_constitution.sh`, `scripts/update.sh`, `scripts/post_update_hook.sh` (STEP 4h), `scripts/gates/cm_canonical_root_clarity.sh`, `docs/scripts/test_consumer_mode.md`, `docs/scripts/test_consumer_mode_safety.md`, `docs/scripts/test_consumer_hook_step.md`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.

**Follow-up round 3 (review of PR 149 round 2).** The awk fence reader now models paragraph state per container: a list marker or `>` line sets "paragraph" only when it ends in paragraph text (not an empty item, heading, thematic break, HTML-block start or fence start); setext underlines end a paragraph; a thematic break of one character repeated three or more times (`- ***`, `* - *`) is read before list markers (written without `{n,}` intervals, so it runs on mawk as well as gawk). Everything the reader cannot judge is refused, because a false refusal only asks for a manual `pin-full`, while a false "ok" would count an import that is inside code. **Refused on the safe side (documented, not bugs):** an import after an HTML block start or a raw-HTML start that is not closed on its line (`<pre>`, `<!--`, `<script>`, a type 6/7 block inside a list item or quote); a fence opened inside a block quote; an empty or non-`1` ordered marker after a quote paragraph (markdown-it ends the lazy continuation there, the CommonMark text does not); a quote inside a list item. Hook commands: `timeout N` must be a whole number of seconds (or `s|m|h|d` suffix) of at least 1 (`0`, `0.5`, `010x`, `10D` are refused); the unquoted `$CLAUDE_PROJECT_DIR/rel` form is refused when the project root (as given, logical, or after `pwd -P`) contains anything outside `A-Za-z0-9_./:@%+,=-`, for example a symlink whose name has a space; a command with a NUL byte is skipped; the exact-table tie of FILE to COMMAND is by whole token (the character before the path is none, space, `"` or `/`; after it none, space or `"`), so `a.sh.bak` does not tie to `a.sh`. **Measured, not claimed beyond:** 0 false ok against markdown-it on the pinned fence shape set (including the 57 shapes of the round-2 review) and on seeded fuzz of 4000 documents each (seeds 1, 101-103, 7001-7007, 8001-8008, 9001-9018; gawk and mawk gave identical results), with 563 safe-side false refusals on seed 1. This is a sample, not a proof: `tests/context/fixtures/consumer_fence_fuzz.py` can be run with other seeds, and no claim is made for shapes outside its vocabularies.

**Follow-up round 4 (review of PR 149 round 3).** A block quote inside a list item is now refused from its first line (`d > 0`), and a fence opened inside any quote is refused, because a quote whose last line is not paragraph text (indented code, a heading, a break, a nested item, HTML, a setext underline) closes the item for a following unindented line in CommonMark while the reader kept it open. Also refused: a link reference definition inside a list item or a quote, or one with no destination or an unclosed title on its line (a complete one at the top level stays plain text), a lone CR inside a line (a line ending for CommonMark but not for awk), and a vertical tab or form feed after an HTML tag name. Measured against markdown-it, a sample and not a proof: 0 false ok on 102 fresh shapes and on 24000 fresh fuzz documents (gawk and mawk). The reader still refuses where it cannot judge; it does not model every container shape.

**Structural fix, round 5 (Roadmap-Item CON-PENDING-CTXOPT-WP12-STRUCT; supersedes the round-3 and round-4 claims above where they differ).** Principle: the reader refuses what it does not model, instead of modelling it. "Refuse" sets `rawseen`: the rest of the file is not scanned and `check` reports the import as not counted. A false refusal is the safe side; a false ok is the defect. What changed in `AWK_NORM`:

- **Tabs.** Leading whitespace is expanded to 4-column tab stops before any column arithmetic (`xtab`), so a plain tab-indented list is read the way CommonMark reads it and is not refused for that reason alone.
- **HTML.** A line that is exactly one complete open or close tag (name, attributes with unquoted, double-quoted or single-quoted values, optional `/`) is a type-7 start; any other line that begins like a tag (`<x a=>`, `<x 1>`, `<path to repo, e.g. ~/src>`) is refused. `search` is treated as unmodelled (pandoc reads it as a block name, markdown-it does not) and `source` likewise (the reverse).
- **Link reference definitions.** A line starting with `[` is refused when its label closes and is followed by `:`, or when the label does not close on the line (it may span lines). The earlier claims that a complete definition "stays plain text" and that a destination or title could no longer carry the import were wrong for the round-4 code (a complete definition followed by `===` then `2.` gave a false ok) and are withdrawn: any definition-like line is now refused.
- **Block quotes.** A quote inside a list item is refused from its first line. A quote line at the top level is refused when its content is a list marker, a thematic break, a heading, a setext underline, a fence start, an HTML start, a definition-like line, indented code, a tab-led line or a nested `>`; a plain paragraph quote is modelled. (`> - ` followed by a fence and `> - [a]:` are therefore refused.)

Measured with this session's tooling (a sample, not a proof): 0 false ok against markdown-it on the reviewer's 87 fresh shapes, on about 134 pinned round-5 shapes (pandoc must agree for "visible"), and on seeded fuzz in gawk and mawk. The price is more false refusals on real documents: 18 of 3134 tracked Markdown files in this repository (0.6 percent, with the import appended) against 10 for the round-4 reader and 0 for `main`. Those are documents with `> + ` quote lists and a few templates. Data-safety disclosure (checked by extracting each function body and comparing with `github/main`, commit bbb73a91e): `op_undo`, `op_pin_full`, `op_opt_in`, `post_check`, `store_dir` and `import_state` are byte-identical to `main`. `flush_file` is also byte-identical to `main` (round-1 review of PR 160, F3: the earlier text here said it differed, which was wrong). `swap_import` is NOT: since PR 149 (kept here) it writes a CRLF heading when the first line of a file without a final newline ends in CR (the `heol` variable); the earlier statement that data-safety code is untouched was wrong for PR 149. Other functions that differ from `main`: `pointer_present`, `line_exact`, `hooks_registered`, `hook_command_ok`, `op_check`, and `evidence_ok`; new: `hook_exact_ok`, `hook_table_rows`, `hook_template_ok`, `hook_tied`; removed: `hook_file_ok` (function-level comparison against `bbb73a91e`, reproduced for round 2). `evidence_ok` and the `op_check` message text also differ from `main`.
