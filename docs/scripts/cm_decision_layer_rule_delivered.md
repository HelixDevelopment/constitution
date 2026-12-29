# scripts/gates/cm_decision_layer_rule_delivered.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-29 |
| Last modified | 2026-12-29T00:00:00Z |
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
Gate `CM-DECISION-LAYER-RULE-DELIVERED`: fails when the text an agent would load holds no decision-layer (Jev) rule. It checks that the always-loaded L0 core (`progressive/core.md`) has a §11.4.284 rule line naming the decision model and pointing to §11.4.279 and §11.4.285, and that the shadow router delivers §11.4.285, §11.4.284, §11.4.291 (prompts) and §11.4.279 (an edit of a `scripts/jev/` file) in `must` or `should`. The core rule line must also contain the word `escalates` (the below-threshold escalation of §11.4.284(C)). The same rule is checked in the four governance carriers (CLAUDE.md, AGENTS.md, GEMINI.md, QWEN.md) at the project root: a carrier that has flipped to the compact form must hold the line too; an unflipped carrier is skipped, and so is a missing carrier (known follow-up: a missing carrier is skipped silently). The covenant gates for these anchors read the full carrier and cannot see this loss (Jev regression audit, scope C).

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash scripts/gates/cm_decision_layer_rule_delivered.sh [PROJECT_ROOT]
```

## Output and exit codes
The last line is `VERDICT<TAB>PASS|FAIL|BLIND`; each failed check prints one line on stderr. Exit 0 PASS, 1 FAIL, 2 BLIND.

## Edge cases
A core without the control-needle rule line (§11.4.113), an unreadable core or router, or a router crash is BLIND, never PASS. `pending` ids are not counted as delivered. The router runs in shadow mode with its log in a temporary directory; nothing outside it is written.

## Internal behaviour
One implementation: grep on the core, then four router runs on fixed probe payloads, parsed with `python3 -I`.

## Related scripts
[cm_decision_layer_rule_delivered_mutation_test](cm_decision_layer_rule_delivered_mutation_test.md), [cm_context_layers](cm_context_layers.md), `scripts/context/router.py`.

## Last verified
2026-12-29: VERDICT PASS on the worktree of branch `task/v74-jev-wp9-preserve` (one direct run, rc 0).
