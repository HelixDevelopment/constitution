# agent_stack_lib.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage (as a library)](#usage-as-a-library)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.252 / §11.4.201(1)(6)(7) / §11.4.232 / §11.4.106
**Scope:** §11.4.18 companion doc for `constitution/scripts/agent_stack/agent_stack_lib.py`

## Overview

The single implementation behind the agent-stack posture tooling: policy parsing,
configuration loading, home-root detection, rule evaluation (with a per-rule control
needle) and the analyzer. `verify_agent_stack_policy.py`, the gate
`cm_agent_stack_no_fail_open.sh` and the test suites all import THIS module, so a
verdict cannot disagree with itself (§11.4.249: one producer, one oracle, one gate).

## Prerequisites

`python3 >= 3.8`, stdlib only. No network. No writes.

## Usage (as a library)

```python
import sys; sys.path.insert(0, "scripts/agent_stack")
import agent_stack_lib as L
rows = L.load_policy(L.policy_path("."))
findings, offenders = L.analyze(rows, home="/home/me", root=".", projects=["/home/me/proj"])
status, counts = L.summarize(findings)
print(status, counts)          # PASS | FAIL | BLIND | SKIP  + per-status counts
print(L.exit_code_for(status)) # 0 | 1 | 2 | 3
```

## Edge cases

* A policy line whose cell count is not 9, or whose `kind` is outside the closed set,
  raises `PolicyError` — a policy file whose rows silently disappear is the blind
  instrument §11.4.201(6) forbids.
* An absent configuration file is the status `absent` (data, not a pass); a file that
  exists but cannot be parsed is `BLIND`, never clean.
* `.jsonc` is parsed with a string-literal-aware comment stripper; a trailing comma is
  tolerated. A URL inside a string is not treated as a comment.
* A rule that does not fire on its own declared dangerous value (`rule_fires_on_needle`)
  makes every PASS it would produce into a BLIND.
* `plugin_dir` rows treat `file` as the directory to RETIRE and `danger` as the one to
  KEEP; `hook_emitter` rows resolve against the CONSTITUTION root, because an emitter
  is repository code, not project configuration.

## Internal behaviour

`analyze()` loads each file once (`get(path)`), evaluates every row in policy order,
and returns `(findings, offenders_by_rule)`. `offenders_by_rule` carries the exact hook
entries the applier must repair, keyed by rule id, so the applier never re-implements
detection. Findings are objects with `status`, `rule`, `platform`, `path`, `key`,
`detail`, `fix`, `kind`; `rule` is a stable identifier a gate or test asserts BY NAME.

## Related scripts

`verify_agent_stack_policy.py` (read-only CLI) ·
`apply_agent_stack_policy.py` (applier) ·
`../../scripts/gates/cm_agent_stack_no_fail_open.sh` (class gate) ·
`policy.tsv` (the DATA the module reads)

## Last verified

2026-12-05 — `python3 scripts/agent_stack/verify_agent_stack_policy.py --selftest`
reports 4 of 4 checks holding; `tests/agent_stack/test_agent_stack_policy.sh` GREEN.
