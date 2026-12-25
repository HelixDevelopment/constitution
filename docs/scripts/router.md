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
One JSON object on stdout with sorted keys: `action_class`, `action_classes`, `must`, `should`, `pending`, `reasons`, `unresolved`, `fallback` (`bounded` or null), `layers`, `blocked`, `blocked_reason`, `truncated`, `budget_chars`, `catalog_sha256`, `mode` (always `shadow`), `event`, `agent`, `window`. Exit 0 normally, 2 when the catalog or a table is unreadable (the JSON is then the fail-closed result and a risky raw command is still marked blocked); with `--check-data` exit 0 clean, 1 table errors, 2 unreadable. The action class comes only from the command or the paths, never from prompt words; classes are listed in table order, which is risk priority (recursive-delete, push, merge-main, release, credential, governance-edit, component-removal). Limits: at most 4 `must`, 80,000 bytes of `must` bodies, a budget of 3,000 characters below a 200k window, 6,000 at 200k, 9,000 at 1M; a prompt is cut at 20,000 characters (`truncated`).

## Edge cases
Empty input, no trigger group matched, non-Latin text, or any doubt gives the bounded fallback: the L1 index plus the groups of the action class's table, never silently fewer rules. An unparseable command that contains a high-risk token is `blocked`. `--declare` can only add anchors. `--mode` accepts only `shadow`. The shadow log (default `$HOME/.local/state/helix-context/router_shadow.jsonl`) holds hashes, never prompt or command text, and an unwritable log never changes the result. Sizes are bytes/4 token proxies, not tokenizer counts.

## Internal behaviour
Text is NFKC-normalised, format characters stripped and case-folded; terms match on word boundaries with plural and inflection suffixes (no bare substring). Selection is: action-class anchors, hand-reviewed pins, trigger groups, a ranked fill by card-token overlap (3 per group, 10 in total, prompt events only), path classes; the output never lists the same id in `must` and `should`. Commands are split with `shlex`, looking into `bash -c`, `$(...)`, backticks and wrappers. No clock or random value reaches the output, so equal input gives byte-identical output.

## Related scripts
[cm_context_router](cm_context_router.md), [test_router](test_router.md), [router_golden](router_golden.md), [build_layers](build_layers.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3/README.md` for the captured runs. PROVISIONAL: independent review owed.
