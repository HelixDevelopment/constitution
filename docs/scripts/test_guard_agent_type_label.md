# test_guard_agent_type_label — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:46:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_guard_agent_type_label.sh` (139 lines).
Tests under test: the agent-**type** check added to
[`guard-track-branch-label`](guard-track-branch-label.md) (§11.4.182 / §11.4.231(F)).

## Overview

The hermetic suite for the agent-type clause of the label guard. When **generated** label agent
types (`T<N>-<branch>-<model>-<effort>`) exist for the dispatch label's track, a dispatch whose
`subagent_type` is empty or `general-purpose` draws a WARN (`exit 0`, enforcement off) or a BLOCK
(`exit 2` with `AGENT_TYPE_LABEL_ENFORCE=1`). Specialist and plugin types, and label types
themselves, are never touched; an explicit audited bypass exists.

## Prerequisites

- `bash`, `jq`.
- A generated-types directory to point the guard at. The suite seeds one; in a real project it is
  `<project>/.claude/agents/`, produced by `scripts/multitrack/gen_agent_label_defs.sh`.

## Usage

```sh
bash scripts/hooks/test_guard_agent_type_label.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case PASSed |
| `1` | at least one case FAILed |

The **warn-is-not-block** distinction is the contract: with the enforce switch unset the guard must
return `0` *and* emit a note. A case that only asserts "not blocked" cannot tell a working warning
from a hook that did nothing.

## Edge cases

- The enforcement switch is read from the **hook process environment**, so it is session-wide. A
  suite that sets it only in its own subshell proves the block path but not that an unset switch
  warns.
- The audited bypass must actually bypass: a case asserting the bypass text suppresses the block is
  what keeps an emergency path usable.
- Specialist types (`Explore`, `Plan`, `plugin:…`) must pass untouched. Over-matching here makes
  every normal dispatch warn and trains the operator to ignore the warning.

## Internal behaviour

For each case: seed the generated types, build a dispatch payload (`subagent_type`, `description`,
optional bypass), invoke the guard with the JSON on stdin under both switch settings, compare the
status and (where relevant) the presence of `additionalContext`.

## Related scripts

- [`guard-track-branch-label`](guard-track-branch-label.md) — the guard that carries the check.
- [`test_guard_track_branch_label`](test_guard_track_branch_label.md) — the label half of the same
  guard.
- `scripts/multitrack/gen_agent_label_defs.sh` / `install_agent_label_defs.sh` — the producers of
  the types this check keys on.

## Last verified date

2026-12-05 — header purpose, the WARN/BLOCK split and the bypass read at this revision. Not
executed.
