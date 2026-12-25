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

## Related scripts
[cm_context_router](cm_context_router.md), [test_router](test_router.md), [router_golden](router_golden.md), [build_layers](build_layers.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3/README.md` for the captured runs. PROVISIONAL: independent review owed.
