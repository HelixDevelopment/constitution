---
name: label-sync
description: 'Use whenever you dispatch an Agent/Task/subagent, start or name a work stream, or refer to a track/session/agent to the operator — you MUST prefix it with the LIVE §11.4.182 label `(T<N>/<branch> - <alias> - <model> - <effort>)` taken from the label bus (`labelctl label` or the `label_get` MCP tool), never typed from memory. Also use when the operator switches the Claude alias/model/effort, asks "which alias/model is this session on", sees a stale/wrong/`?` label, or asks how labels stay in sync across Claude Code, Codex, Gemini CLI, Qwen Code, OpenCode, Crush, Kimi and Aider.'
version: 1.1.0
---

# label-sync — always-live work-stream labels (§11.4.182)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-10-12 |
| Last modified | 2026-10-14T15:47:29Z |
| Status | active |

## Table of contents

- [The one rule](#the-one-rule)
- [Reading the bus](#reading-the-bus)
- [Switching the alias (operator intent)](#switching-the-alias-operator-intent)
- [Registering yourself (only when you are not already registered)](#registering-yourself-only-when-you-are-not-already-registered)
- [Troubleshooting (short)](#troubleshooting-short)
- [Honest scope](#honest-scope)

Every stream, agent, subagent, flow, shell and command shows the same label:

```text
(T<N>/<branch> - <alias> - <model> - <effort>)        e.g. (T3/feature/label-sync - claude2 - sonnet - xhigh)
```text

The label is **data on a bus**, not text you remember. When the operator switches
the Claude alias, every follower's label changes in the same write. A label you
typed an hour ago may now be wrong. **Read it again each time.**

## The one rule

Before you **dispatch an Agent/Task** or **mention a track/stream/agent to the
operator**, fetch the current label and put it first. `<C>` below is wherever
the constitution submodule lives in THIS project (often `constitution/` or
`submodules/constitution/`; find it with `find_constitution.sh` or
`git submodule status`) — never assume one fixed path:

```bash
bash <C>/scripts/label-sync/labelctl.sh label "$LABEL_SYNC_ENTITY_ID"   # an entity you know
bash <C>/scripts/multitrack/track_branch_label.sh                       # this checkout + live session (canonical labeler)
```text

or, when the `label-sync` MCP server is attached, call **`label_get`** (by `id`
or by Claude `session_id`) and use the returned `label` verbatim:

```text
Agent(description="(T3/feature/label-sync - claude2 - sonnet - xhigh) fix the parser tests", …)
```text

Rules that follow from this:

1. **Verbatim.** Do not shorten, reorder, or "fix" a field. A `?` is an honest
   unknown (nothing was derived) — keep it; never replace it with a guess
   (§11.4.6). Report a persistent `?` instead (see troubleshooting).
2. **Fresh.** Re-read after any alias/model/effort change, after resuming a
   session, and before every dispatch in a long conversation.
3. **Prefix, don't paraphrase.** The label is the *first* characters of an
   Agent/Task description and of every operator-facing line that names a stream.
4. **Never invent an entity.** Only register what you really are (see below).

## Reading the bus

| Want | Command / tool |
| --- | --- |
| my label | `label_get {session_id}` · `labelctl.sh get --id ID --json` |
| everything live | `label_list {}` · `labelctl.sh list --text` |
| only one alias | `label_list {alias:"claude2"}` |
| the operator's active alias | `label_active {}` · `labelctl.sh snapshot \| jq .active` |
| watch live | `labelctl.sh watch --text` (poll or `--socket`) |

`labelctl.sh` builds its Go binary on first use; no manual build.
Details and schemas: `docs/label-sync/CONTRACT.md`. MCP tools: `docs/label-sync/MCP.md`.

## Switching the alias (operator intent)

When the operator says "switch to claude2 / use opus xhigh":

```bash
bash <C>/scripts/label-sync/labelctl.sh switch-alias --alias claude2 --model opus --effort xhigh
```text

or MCP `label_switch_alias {alias, model?, effort?}`. State only what you were
told: an unspecified model/effort renders `?` — **do not guess them**. The
switch relabels every *follower* immediately. Non-Claude agents (kimi, opencode,
crush, aider, codex, gemini, qwen) are **not** followers by default — their
alias is their own identity. After switching, re-read your label before the next
dispatch. Full semantics: `references/alias-switching.md`.

## Registering yourself (only when you are not already registered)

Claude Code sessions are registered by the SessionStart hook. Other CLI agents
register through their adapter (`docs/label-sync/ADAPTERS.md`). If neither
exists, the guaranteed path is the supervising wrapper — the operator runs
`<C>/scripts/label-sync/adapters/generic/label-agent-run.sh --agent NAME -- <cmd>`.

Via MCP an agent can `label_register` / `label_heartbeat` / `label_done` its own
entity. A turn-based agent cannot run a timer, so do NOT promise a periodic
heartbeat: update EVENT-DRIVEN — `label_register` when you start, a
`label_heartbeat` (with `state`) whenever you start or finish a unit of work
(a turn, a tool batch), and `label_done` when you finish. Between your events
the entity may show `[stale]` after the TTL (120 s by default) — that is an
honest "no recent signal", not a failure; your next event revives it, and an
entity registered with your real `pid` stays live while that process lives
(the staleness rule checks the pid). Register with an explicit `alias` to pin
your own identity (only alias-less entities follow the operator's active
alias). Never register entities on behalf of others.

## Troubleshooting (short)

- **`?` in a field** — nothing could be derived (non-git cwd, unknown model).
  Report it; do not fill it.

- **`[stale]` / state `unknown`** — no heartbeat within the TTL and no live pid
  proves the owner. A heartbeat revives it. Staleness itself never deletes;
  only an entity whose LOCAL pid is provably gone is swept after
  `LABEL_SYNC_STALE_SWEEP` (15 min by default) — see CONTRACT.

- **Old alias after a switch** — that entity has `follow_active=false`
  (per-process truth, e.g. resumed under another alias). Check
  `labelctl.sh get --id ID --json | jq .follow_active`.

- **No bus / exit 2** — `<C>/scripts/label-sync/labelctl.sh verify`; exit 2 means *cannot determine*,
  which is never a pass. Details: `references/troubleshooting.md`.

## Honest scope

This skill makes *you* use and respect the label. Delivery of the label into
each agent's UI depends on that agent's capability level
(`docs/label-sync/ADAPTERS.md`: TESTED / SCHEMA-ONLY / UNCONFIRMED). Where an
agent has no hook, the wrapper fallback provides registration but cannot change
the agent's own prompt.
