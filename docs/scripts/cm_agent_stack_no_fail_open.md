# cm_agent_stack_no_fail_open.sh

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

**Authority:** constitution §11.4.252 / §11.4.201(1)(6)(7) / §11.4.232 / §11.4.106 / §11.4.224
**Scope:** §11.4.18 companion doc for `constitution/scripts/gates/cm_agent_stack_no_fail_open.sh`

## Overview

The CLASS gate for the three defect classes the 2026-12-05 stack audit found — fail-open
default, duplicate config authority, unbounded hook — plus the SC-12 dangling-MCP-grant
class. Instances live in `scripts/agent_stack/policy.tsv`; the gate binds the classes, so
a new instance of a known class fails the same gate the moment it is declared.

Assertions: `AS-1` the mechanism is present · `AS-2` the analyzer's own golden fixtures
hold (classes fire, no false refusal, negative control, BLIND-not-PASS) · `AS-3` the
REPOSITORY's own declarations are safe, measured hermetically against an empty temp home ·
`AS-4` the HOST posture is reported (hard only under `HELIX_AGENT_STACK_ENFORCE=1`).

## Prerequisites

`bash`, `python3 >= 3.8`, `mktemp`. Read-only; fixtures live in `mktemp -d`.

## Usage examples

```bash
bash scripts/gates/cm_agent_stack_no_fail_open.sh
bash scripts/gates/cm_agent_stack_no_fail_open.sh --root /path/to/constitution
HELIX_AGENT_STACK_ENFORCE=1 bash scripts/gates/cm_agent_stack_no_fail_open.sh   # host enforced
bash scripts/gates/cm_agent_stack_no_fail_open_mutation_test.sh                 # paired §1.1
```

## Edge cases

* `python3` absent: `AS-1` BLIND and exit `2` — a skip is never a pass.
* No usable home for `AS-4`: `SKIP` (the host question is not applicable), exit unchanged.
* `AS-4` prints the measured finding count and the exact apply command even when it does
  not fail, so the report is never silent (§11.4.103).
* A repo-scope authority that is absent fails `AS-3` rather than reporting `absent`: a
  repository artefact's absence is a defect in the repository (§11.4.215).

## Internal behaviour

Thin by design: it asserts THROUGH the shared analyzer, printing
`CM-VERDICT<TAB><ID><TAB>VERDICT<TAB><message>` per assertion and a closing line. Exit
`0` PASS · `1` FAIL · `2` BLIND.

## Related scripts

`agent_stack_lib.py` · `verify_agent_stack_policy.py` ·
`cm_agent_stack_no_fail_open_mutation_test.sh` ·
`../manuals/agent_stack_policy_manual.md`

## Last verified

2026-12-05 — gate PASS on this tree; paired mutation test reports
`MUTATION PAIR VALID` (4 mutations, each flipping its named assertion).
