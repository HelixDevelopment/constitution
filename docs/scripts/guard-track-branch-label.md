# guard-track-branch-label.sh — §11.4.182 track+branch+alias label guard hook

| Field | Value |
| --- | --- |
| Revision | 12 |
| Created | 2026-07-11 |
| Last modified | 2026-12-04T14:04:07Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What it enforces](#what-it-enforces)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Agent-type check (§11.4.182 / §11.4.231(F), added Rev 3)](#agent-type-check-114182-114231f-added-rev-3)
- [Tests / gates](#tests-gates)
- [Related scripts](#related-scripts)
- [Model-segment switch (CON-618, added 2026-12-03)](#model-segment-switch-con-618-added-2026-12-03)
  - [What this hook does under each value](#what-this-hook-does-under-each-value)
  - [Test coverage](#test-coverage)

**Authority:** constitution submodule §11.4.182 (Track+branch work-stream identity label — extended 2026-07-26 with the `<model>` + `<effort>` fields) · §11.4.231 clause (F) (effort-tier) · §11.4.177 (inherited-by-reference) · §11.4.6 (no-guessing / honest boundary)
**Classification:** universal (§11.4.17)

## Overview

`scripts/hooks/guard-track-branch-label.sh` is a Claude Code **PreToolUse guard
hook** that enforces §11.4.182: every agent-dispatching tool call
(`Agent` / `Task` / `TaskCreate`) MUST carry a work-stream identity label at the
START of its `description` (or, as a fallback, its `subagent` field), so
parallel-track work (`/mnt/track1..4`, each on its own branch, each driven by a
distinct claude-toolkit alias) is never ambiguous.

The label form was extended 2026-07-26 (§11.4.182 EXTENSION / §11.4.231 clause
(F)) from the original 3-field `(T<N>/<branch> - <alias>)` to the 5-field
`(T<N>/<branch> - <alias> - <model> - <effort>)`, where `<model>` records the
model currently answering for that alias and `<effort>` the reasoning-effort
setting in force (closed ladder `{low | medium | high | xhigh | max}`). The hook
accepts **all three forms** — the 3-field legacy, the 4-field (`+ <model>`), and
the 5-field (`+ <model> + <effort>`) — so a dispatcher still emitting a
pre-model/pre-effort label is never blocked during migration.

The hook is inherited **by reference** (§11.4.177) — it lives in the constitution
submodule and is wired into a consuming project's `.claude/settings.json`
PreToolUse hooks. It is NEVER copied per project.

## What it enforces

1. **FORMAT** — the label matches
   `^\(T([0-9]+|\?)/[^)]+ - [^)]+( - [^)]+){0,2}\) ` (a numeric-or-`?` track, a
   branch, ` - `, an alias, then 0/1/2 optional ` - <field>` segments for the
   `<model>` and `<effort>` fields, `)`, then a space). This admits the 3-, 4-,
   and 5-field forms; because each field atom is `[^)]+` (which itself can
   contain ` - `), a label with even MORE trailing fields also matches —
   permissive by design, an extra field is never a block-cause. The atom is
   deliberately NOT tightened to a dash-excluding class: branch names AND aliases
   legitimately contain `-` (e.g. `feature/mistiq-vader`, `kimi-for-coding`),
   which such a class would wrongly REJECT (a §11.4.201(1) false-positive). A
   missing/malformed label on an agent dispatch is BLOCKED (exit 2).
2. **ALIAS-CORRECTNESS** (the §11.4.182 alias field) — a format-valid label is
   NOT sufficient. The label's `<alias>` (the field immediately after the
   track/branch segment, read positionally regardless of whether `<model>` /
   `<effort>` fields follow it) MUST match the **LIVE** alias derived from
   `CLAUDE_CONFIG_DIR` (basename `.claude-<alias>` → `<alias>`). A
   hand-typed / remembered / **stale** alias (e.g. `claude4` while the live
   session is `claude3`) is BLOCKED (exit 2) with the CORRECT label printed.
   The `<model>` and `<effort>` fields are NEVER cross-checked here (a model /
   effort can legitimately switch mid-turn, §11.4.6) — an honest `?` model or
   `?` effort, or an ABSENT model/effort field, is NEVER a block-cause.

The live alias is derived by **calling the reference labeler**
`scripts/multitrack/track_branch_label.sh` — the single source of truth for the
T/branch/alias derivation. The hook does not duplicate the derivation regex
(DRY); the same labeler output drives both the alias check and the block
message's "correct label" line.

## Honest boundary (§11.4.6)

A `?` on **either** side is ACCEPTED, never fabricated into a verdict:

- **live alias unknown** (`CLAUDE_CONFIG_DIR` unset / non-`.claude-*`) → the hook
  cannot verify the alias, so any label is accepted on the alias axis;
- **caller honestly declares `?`** (`(T1/main - ?)`) → accepted even when the
  live alias is known.

The hook BLOCKS only a **concrete** alias that **provably disagrees** with a
**known** live alias. `?` is the honest value, never a bluff.

## Prerequisites

- `bash` (the hook and labeler are `#!/usr/bin/env bash`).
- `git` (optional — the labeler falls back to `?` for the branch if absent).
- The sibling labeler present at `scripts/multitrack/track_branch_label.sh`
  (a defensive inline fallback keeps the hook functional if it is unreachable).
- `CLAUDE_CONFIG_DIR` exported by the driving session (its basename encodes the
  alias). Absent ⇒ live alias `?` ⇒ alias axis not enforced (honest boundary).

## Usage

Wired as a PreToolUse hook (matcher `Agent|Task|TaskCreate`) in
`.claude/settings.json`:

```json
{ "type": "command",
  "command": "bash \"$CLAUDE_PROJECT_DIR/constitution/scripts/hooks/guard-track-branch-label.sh\"" }
```

The hook receives the tool invocation as JSON on stdin and:

- **exit 0** → allow (Claude proceeds);
- **exit 2** → BLOCK; stderr is fed back to Claude as the refusal reason and
  includes the CORRECT label for this checkout+session so the caller can fix it;
- any other exit → non-blocking error (never used; the defensive fallback keeps
  the hook to 0/2).

Derive the exact label manually with:

```bash
bash constitution/scripts/multitrack/track_branch_label.sh   # e.g. (T1/main - claude3 - opus - high)
```

## Edge cases

- **Non-agent tools** (`Bash`, `Read`, `Edit`, unknown tools) pass through
  untouched (exit 0) — the hook never breaks non-agent tools.
- **Empty / missing alias** (`(T1/main)`, `(T1/main - )`) → BLOCKED on FORMAT.
- **Extended forms** — the 4-field `(T1/main - claude3 - opus)` and 5-field
  `(T1/main - claude3 - opus - high)` labels are accepted; a `?` model / `?`
  effort, or an absent model/effort field, is never a block-cause.
- **Branch names with `-`** (e.g. `feature/mistiq-vader`) — a git ref cannot
  contain a space, so the ` - ` alias separator is unambiguous.
- **Labeler unreachable** — a defensive inline derivation mirrors the labeler so
  the hook still emits an actionable message and never exits non-0/2.

## Internal behaviour

1. Read stdin JSON; extract `tool_name` (jq if present, else an awk fallback).
2. Non-agent tool ⇒ exit 0.
3. Extract the label from `description` (fallback `subagent`).
4. Call the labeler for the canonical `(T<N>/<branch> - <alias> - <model> - <effort>)` label; extract
   `_live_alias` from its alias field.
5. Extract `_dispatch_alias` from the caller's label.
6. Decide: FORMAT fails ⇒ BLOCK (format); FORMAT ok AND both aliases concrete
   AND they differ ⇒ BLOCK (alias); otherwise ⇒ exit 0.
7. On BLOCK, print the CORRECT label + how to fix; exit 2.

## Agent-type check (§11.4.182 / §11.4.231(F), added Rev 3)

The agents list shows only `<subagent_type>  <live progress>`, so the label is
also baked into GENERATED agent types `T<N>-<branch>-<model>-<effort>` (see
`gen_agent_label_defs.md`). After the label is accepted, `_type_check` looks at
`<project>/.claude/agents/T<N>-*.md` (`CLAUDE_PROJECT_DIR`, else the git
toplevel; `AGENT_TYPE_LABEL_AGENTS_DIR` overrides) for the label's track and
counts only files carrying the generator marker (a hand-made `T<N>-*.md` never
counts). For `Agent`/`Task` dispatches:

| `subagent_type` | generated types exist for the label's track | result |
| --- | --- | --- |
| empty or `general-purpose` | yes | **WARN** (exit 0 + `additionalContext` JSON naming up to 10 types); **BLOCK** (exit 2) with `AGENT_TYPE_LABEL_ENFORCE=1` |
| `T<M>-...-<model>-<effort>` with `M` != label track | n/a | same WARN / BLOCK |
| `T<N>-...-<model>-<effort>` of the label's track, with a call `model` (family) or `effort` parameter that differs from the type name (Rev 4) | n/a | same WARN / BLOCK |
| any other type (`Explore`, `Plan`, `plugin:agent`, a matching label type) | n/a | untouched |
| any | no | untouched |

`AGENT_TYPE_LABEL_BYPASS=<non-empty reason>` lets a dispatch through and audits
the reason on stderr; an EMPTY reason does not bypass. This hook had no bypass
before Rev 3 - this one applies to the agent-type check only; the format and
alias blocks above have none. A `T?` (unknown-track) label skips the check.
Honest boundary: agent types are loaded by the agent platform - a type
generated mid-session became dispatchable after a short delay in one headless
test (UNVERIFIED for interactive sessions), so WARN-only is the default.
Rev 4 (review 2026-11-03): an Agent call's `model` / `effort` parameters
override the type's frontmatter, so a call that sets a different model family
(`opus`, `sonnet`, `haiku`, `fable` by substring, anything else such as
`inherit` verbatim) or a different effort than the type name is flagged; the
description label's own model/effort fields are not compared with the type
(they record the dispatching session's live model). Track numbers compare as
decimals (T007 == T7). The WARN `additionalContext` is JSON-escaped (quote,
backslash, control characters). `AGENT_TYPE_LABEL_ENFORCE` and
`AGENT_TYPE_LABEL_BYPASS` are read from the hook's process environment, so they
are session-wide; there is no per-dispatch marker.
Tests: `scripts/hooks/test_guard_agent_type_label.sh` (36 cases); gate
`CM-AGENT-TYPE-LABEL` (`scripts/gates/cm_agent_type_label.sh`).

## Tests / gates

- **Hermetic test:** `scripts/hooks/test_guard_track_branch_label.sh`
  (30 cases; controls `CLAUDE_CONFIG_DIR` per case for determinism —
  §11.4.50/§11.4.98).
- **Pre-build gate:** `scripts/gates/cm_track_branch_label.sh`
  (`CM-TRACK-BRANCH-LABEL` — presence/exec/parseable + doc + behavioral
  alias-validation).
- **Paired §1.1 mutation:** `scripts/gates/cm_track_branch_label_mutation_test.sh`
  (a format-only hook that skips the alias check → the gate FAILs).

## Related scripts

- `scripts/multitrack/track_branch_label.sh` — the reference labeler (single
  source of truth for the derivation).
- `scripts/hooks/guard-work-track-binding.sh` — the §11.4.191 work→track binding
  guard (sibling PreToolUse hook).
- `scripts/hooks/guard-forbidden-commands.sh` — the §11.4.109 anti-forgetting
  guard.

**Last verified:** 2026-07-26 (Rev 2 doc-sync for the §11.4.182 EXTENSION 5-field
label; guard exit-code matrix re-verified on this checkout — 3/4/5/6-field format
accept → 0, alias-mismatch → 2, no-label → 2, non-agent passthrough → 0).

## Model-segment switch (CON-618, added 2026-12-03)

The generated agent TYPE name is `T<N>-<sanitised-branch>-<model>-<effort>`. Canon §11.4.182 extension (8)
pins that shape, and four consumers enforce it: this guard hook, the frontmatter checker, the installer's
prune logic, and `CM-AGENT-TYPE-LABEL`. CON-618 asked for the model segment to become optional.

**Resolution: the switch exists, and its default keeps today's shape.** `config/agent_label.conf` is the single
declaration point:

| value | generated type name | when to use |
| --- | --- | --- |
| `AGENT_LABEL_MODEL_NAMES=false` (**shipped default**) | the model segment is present for **every** type — `T<N>-<branch>-<model>-<effort>` | today, and for anyone whose review/merge substrate depends on reading the model off the type name |
| `AGENT_LABEL_MODEL_NAMES=true` | the model segment is **omitted for non-opus types** and **kept for opus** | only after a canon amendment lands; §11.4.209/§11.4.211 make the opus substrate a hard pin, so opus never loses its segment |

Why the default is OFF rather than ON: flipping it by default would contradict the anchoring canon and change
four consumers' behaviour for every project, and authoring that change is a canon amendment (§12.9 / CON-615),
which is the operator's to make — not an agent's. The switch gives the mechanism at zero cost to anyone who does
not flip it, and the gate cross-checks the declaration against the generator's built-in fallback so the two can
never drift while the decision is pending.

### What this hook does under each value

- `false`: the hook behaves exactly as the pre-switch hook did — the alias/model/effort derivation is unchanged
  and every legacy label form (3-, 4- and 5-field) is still accepted, with an honest `?` where a value cannot be
  resolved.
- `true`: the hook accepts a type name that omits the model segment **for non-opus types**, and still requires it
  whenever the type's model is `opus`.

Either way the switch never turns a missing value into a guessed one: `?` stays `?`.

### Test coverage

`scripts/hooks/test_guard_agent_type_label.sh` → `PASS=44 FAIL=0` (both switch polarities and the opus
exception), `scripts/multitrack/test_gen_agent_label_defs.sh` → `PASS=105 FAIL=0` (M06/M07/M08 prove the
default output is byte-identical to the pre-switch output), `scripts/multitrack/test_install_agent_label_defs.sh`
→ `PASS=316 FAIL=0`.

**Last verified with the switch:** 2026-12-03, switch at its shipped default (`false`), `main` at `6ba254e6`.
