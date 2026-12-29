# scripts/context/context_hook.py and context_hook.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-26 |
| Last modified | 2026-12-29T14:00:00Z |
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
The delivery hook of the context-efficiency plan (WP4). It reads a Claude Code hook payload on stdin, asks the router which rules apply, emits only the rule cards this agent context does not hold yet, records what it delivered in a per-session ledger, and at PreToolUse refuses a high-risk action (recursive delete, push, merge to main, release, credential, governance edit, component removal) until the rules of that action class were read in full by the calling agent. Blocking is table driven (`config/context/blocking_table.json`) and fail-closed. The shell wrapper `context_hook.sh` makes a crash of the python hook read as a block for a high-risk PreToolUse and as a notice otherwise. Registration (WP10): the tracked `.claude/settings.json` registers it in mode `dual` (see [install_context_hooks](install_context_hooks.md), gate [cm_context_hooks_registered](cm_context_hooks_registered.md)); `scripts/context/settings.fragment.json` stays the fragment for consumers.

## Prerequisites
`python3` (standard library only) and `bash`. The router, catalog and rule files of WP1 to WP3 (`scripts/context/router.py`, `progressive/`).

## Usage examples
```bash
echo '{"session_id":"s1","tool_name":"Bash","tool_input":{"command":"git push origin main"}}' | HELIX_CONTEXT_STATE_DIR=$(mktemp -d) bash scripts/context/context_hook.sh PreToolUse   # exit 2, reason on stderr
python3 -I scripts/context/context_hook.py --check-data                     # tables agree with the router tables
python3 -I scripts/context/context_hook.py --brief --task 'publish a release'   # card block for a subagent brief
```

## Output and exit codes
Exit 0 allow (optional hook JSON with `additionalContext` on stdout); exit 2 block, or an unusable invocation (never read as success). `--check-data` exits 0 ok, 1 on a table disagreement, 2 when the tables cannot be read. A block prints the action class, the missing rule files with the level held, and how to clear it.

## Edge cases
`HELIX_CONSTITUTION_MODE`: `progressive` (default) active; `dual` status and logging only, never blocks or injects and never exits 2 (the wrapper and `main` turn any failure into exit 0 plus a stderr note, except `--check-data` and `--brief`; in every other mode an internal crash of the hook is rc 1, never 2, so the wrapper's own high-risk screen decides and a broken library blocks only high-risk actions; the registered commands also end in exit 0; the per-call ledger append continues from the tail row and waits at most 3 s for the lock); `monolith` silent; any other value is reported as an error and runs as progressive. A missing session id, an unreadable or edited ledger, an unreadable catalog, a stale catalog or a class without a table row blocks high-risk actions only; read-only actions and the recovery commands (`context_declare`, `context_brief`, `context_mode.sh`, reads of rule files) are never blocked. A child agent's full credit needs a transcript proof of its compaction count; otherwise the action is handed back to the main conversation. Output is capped at 9,000 characters; stdin at 8 MiB (over the cap a PreToolUse blocks).

## Internal behaviour
Handlers per event (SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, SubagentStart, PostCompact) share `compose` for the status line, missing-must list and cards under the per-event and per-context budgets of `config/context/budgets.json`. PostToolUse credits a Read of `progressive/rules/<id>.md` or a `load_rule` result only when the last requested line arrived. The Agent-tool PreToolUse appends cards to the brief through `updatedInput`, idempotent through the marker `HELIX-CTX BRIEF`, and credits nothing. The ledger is written by `delivery_log.py`.

## Related scripts
[delivery_log](delivery_log.md), [context_declare](context_declare.md), [context_brief](context_brief.md), [router](router.md), [hook_cases](hook_cases.md), [cm_context_delivery](cm_context_delivery.md), [install_context_hooks](install_context_hooks.md).

## Last verified
2026-12-26: see `docs/qa/ctx_wp4/README.md` for the captured runs. PROVISIONAL: stacked on the router of PR 161; independent review owed. No live Claude Code session has run this hook.

**Round-1 review fixes (PR 150).** Read-only actions are not blocked: Read/Grep/Glob and a Bash command whose every simple command the allow-list fully parses and allows (no redirection) keep only the `credential` class and declared classes, so governance files can be read. A `load_rule` result is credited only after decoding the server's JSON (`verified` true, matching `anchor_id`, body present). A resumed session whose catalogue matches again clears the stale mark (ledger row `fresh`). The incomplete-selection note is sent once per key (ledger row `note`) and is not charged to the card budget. A cut or oversized stdin spool blocks a risky PreToolUse (exit 2). The wrapper's Python-outage screen is pure bash and matches the healthy hook's risky forms (rm/shred/find -delete, git with global options, gh, credential tokens), including JSON-escaped whitespace. `context_declare` records the phase only; it changes no selection.

**Router silence is not safety (review of PR 147 round 4, PR 152).** The router is advisory: an action class `none` with a null `fallback` only means the router found nothing, and `should_complete` is always false (`should` is a ranked suggestion, never the full set). The hook therefore never reads silence as "allowed" or "no rule applies": it emits no `permissionDecision` of any kind on any event (the Agent-brief rewrite returns `updatedInput` only, so the permission prompt and every other deny rule still decide), it never skips a check because the router was silent, and blocking comes only from `blocked`, a blocking class row, or the degraded path (which uses the router's own `fail_closed_risky` screen). The existing deny hooks stay the enforcing layer; this hook adds cards and a block for the classes the router does name. Test `router_silence_never_becomes_allow_or_skip`.

**Round-2 review fixes (PR 150).** Decisions are made on the original, unmodified command text. The regex that neutralised commit messages and the denylist of "inert" commands are removed (they let a second command through, N1 and N2). Consequence, accepted: `git push --dry-run` and `gh release list|view` are blocked again for the classes they name (a plain `grep -r` is allowed; only risky words or paths block). Every N1 and N2 payload is a must-block case of the real-hook suite.
