# verify_agent_stack_policy.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.252 / §11.4.201(1)(6)(7) / §11.4.287
**Scope:** §11.4.18 companion doc for `constitution/scripts/agent_stack/verify_agent_stack_policy.py`

## Overview

Read-only verifier for the declared agent-stack posture. It never writes, never
launches an agent and never reads a credential value. `--selftest` proves the analyzer's
own classes fire (golden-bad), do not over-fire (golden-good), that a resolvable MCP
grant is not flagged (negative control), and that an unreadable file is BLIND.

## Prerequisites

`python3 >= 3.8`. Reads `policy.tsv` beside itself (override with
`HELIX_AGENT_STACK_POLICY`), the platform config files, and `$HOME` for home-root
detection.

## Usage examples

```bash
# judge this host against the declared posture
python3 scripts/agent_stack/verify_agent_stack_policy.py --home "$HOME" --root .

# machine-readable (for a gate, dashboard or trend)
python3 scripts/agent_stack/verify_agent_stack_policy.py --json --home "$HOME" --root .

# only the summary line
python3 scripts/agent_stack/verify_agent_stack_policy.py --quiet --home "$HOME" --root .

# prove the checker itself: golden-good + golden-bad + negative control + blind
python3 scripts/agent_stack/verify_agent_stack_policy.py --selftest
```

Exit: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP-only · `4` usage or policy error.
`2` and `4` are never a pass.

## Edge cases

* `--home` empty (no `$HOME`): exit `4`, because the home-root rules cannot be judged.
* A policy file with zero rows: exit `4` (an empty policy certifies nothing).
* An absent platform config: the status `absent`, never a pass.
* `--project` is repeatable; repo-scope rows are evaluated once per project root.
* `--selftest` writes only inside `mktemp -d` and asserts the temp path before removing
  it (§11.4.287).

## Internal behaviour

Delegates every rule to `agent_stack_lib.analyze()`; the fixtures are built in code so
the selftest is hermetic and identical on any host. The verifier prints
`<STATUS>\t<RULE>\t<PATH>\t<KEY>` plus an indented detail/fix block, then a `SUMMARY` line.

## Related scripts

`agent_stack_lib.py` · `apply_agent_stack_policy.py` ·
`../../scripts/gates/cm_agent_stack_no_fail_open.sh`

## Last verified

2026-12-05 — selftest 4/4; live host measurement reproduced all six CON-656 audit
findings (8 findings, exit 1) without touching the host.
