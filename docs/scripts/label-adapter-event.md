# adapters/lib/label-adapter-event.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Flags](#flags)
- [Session-id fallback chain](#session-id-fallback-chain)
- [Exit codes](#exit-codes)
- [Output](#output)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`label-adapter-event.sh` is the **agent-neutral command-line entry** to the label bus — for adapters that
cannot, or should not, source bash.

`adapter_lib.sh` is a sourced library, which is fine for a shell adapter. But several real integrations are
not shell at all: the OpenCode plugin, Codex's `notify` program, Aider's notifications command, and
third-party wrappers. Rather than have each of them re-implement the bus protocol, they all call this one
command.

**One call = one level-triggered state assertion.** The adapter asserts the state it needs to be true;
it does not send deltas and rely on someone having sent the previous one.

That is why `register` and `heartbeat` are **both upserts**: a heartbeat for an unknown entity *registers*
it. So a missed start event never leaves an entity permanently unlabelled — the next heartbeat heals it
(§11.4.233 level-triggered).

## Prerequisites

- `bash`.
- A reachable label bus (`LABEL_SYNC_DIR` and the bus socket/state).
- No files are required directly.

Environment variables (names only): the `adapter_lib.sh` set — `LABEL_SYNC_DIR`, `LABEL_SYNC_AGENT_ALIAS`,
`LABEL_SYNC_FOLLOW_ACTIVE`, plus `LABEL_SYNC_ENTITY_ID` as a session-id fallback.

## Usage examples

```bash
# register an agent entity (one level-triggered assertion)
bash scripts/label-sync/adapters/lib/label-adapter-event.sh \
  --agent opencode --event register --session "$SID" --cwd "$PWD" \
  --model "$MODEL" --effort "$EFFORT" --state running

# heartbeat an entity that may not exist yet — this registers it if missing
bash scripts/label-sync/adapters/lib/label-adapter-event.sh \
  --agent codex --event heartbeat --session "$SID"

# finish, capturing the entity id to reuse as a parent
entity=$(bash scripts/label-sync/adapters/lib/label-adapter-event.sh \
  --agent aider --event register --session "$SID")
bash scripts/label-sync/adapters/lib/label-adapter-event.sh \
  --agent aider --event done --session "$SID"

# print the usage text
bash scripts/label-sync/adapters/lib/label-adapter-event.sh --help
```

## Flags

| Flag | Meaning |
| --- | --- |
| `--agent NAME` | The agent identity. |
| `--event register\|heartbeat\|done` | The state assertion. `register` and `heartbeat` are both upserts. |
| `--session ID` | The session id. |
| `--cwd DIR` | The working directory. |
| `--model M` / `--effort E` | Model and effort for the label. |
| `--state running\|idle\|done\|unknown` | The entity state. |
| `--parent ENTITY_ID` | Parent entity, for a nested/subagent entity. |
| `--kind session\|agent\|subagent\|stream\|shell\|command\|flow` | Entity kind. |
| `--pid N` | The agent's pid. |

## Session-id fallback chain

When `--session` is omitted, the id resolves as:

1. `--session ID`, if given;
2. else `LABEL_SYNC_ENTITY_ID`;
3. else the **pid of the nearest ancestor process named `NAME`**;
4. else the literal `unknown`.

Step 3 is why a non-shell agent still gets a stable identity without being asked: the process tree is the
identity of last resort. Step 4 is an honest fallback rather than a failure — a label on `unknown` is
better than no label, and it is visibly not a real id.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A valid invocation (fail-soft). Includes `--help`. |
| `2` | Usage error — a flag missing its value, or an unknown option. |

A missing flag value is a usage error rather than an infinite loop; that guard exists because a `shift`
loop that does not advance hangs (documented as `review-2` finding I).

## Output

Prints the **entity id** on stdout and nothing else, so a caller can capture it and pass it back as
`--parent` for a nested entity.

## Edge cases

- **`--session` omitted.** The fallback chain above; ends at `unknown` rather than failing.
- **A heartbeat for an unknown entity.** Registers it — the deliberate upsert, and how a missed start
  self-heals.
- **`--help`.** Prints the usage lines and exits `0`.
- **A flag without a value.** Exit `2` immediately (no hang).
- **An unknown option.** Exit `2`.
- **The bus is down.** Fail-soft: the label does not land, but the adapter is not broken.
- **A `--kind` other than the listed set.** Rejected as usage; the bus owns the canonical set.

## Internal behaviour

1. Parses flags; `-h`/`--help` prints usage and exits `0`; an unknown option or a missing value exits `2`.
2. Resolves the session id through the fallback chain.
3. Maps `--event` onto the state assertion: `register` and `heartbeat` are both upserts,
   `done` marks the entity finished.
4. Asserts the entity against the label bus with the supplied cwd/model/effort/state/parent/kind/pid.
5. Prints the entity id on stdout.

## Related scripts

**Alternative entry** for shell adapters: `scripts/label-sync/adapters/lib/adapter_lib.sh` (sourced; same
bus, same semantics).

**Called by** non-shell integrations: the OpenCode plugin, `adapters/codex/codex-notify.sh`,
`adapters/aider/aider-notify.sh`, and third-party wrappers.

Cross-reference: `docs/label-sync/CONTRACT.md`.

See also `docs/scripts/adapter_lib.md` and `docs/scripts/install_adapters.md`.

## Last verified

2026-12-04 — `bash -n scripts/label-sync/adapters/lib/label-adapter-event.sh` → exit `0`. `bash
scripts/label-sync/adapters/lib/label-adapter-event.sh --help` prints the usage text and exits `0`.
