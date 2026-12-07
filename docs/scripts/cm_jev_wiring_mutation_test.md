# cm_jev_wiring_mutation_test.sh — the §1.1 proof that a missing per-agent hook and a decision endpoint in a chat config are both caught

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:32:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_jev_wiring.sh` (`CM-JEV-WIRING`, §11.4.280 / §11.4.284). The gate asserts
the decision layer is wired into each agent platform and — the stricter half — that no decision endpoint
appears in any chat-model configuration.

Three mutations, run against a **sandboxed home** so the operator's real configuration is never read or
written:

| Id | Mutation | Required |
| --- | --- | --- |
| `A` | remove the kimi `[[hooks]]` marker block | FAIL, **naming kimi** — `MUTATION A SURVIVED: kimi hook block removed yet gate passed — bluff gate` |
| `B` | inject a decision endpoint into a fake provider `models.json` | FAIL under clause 5 (§11.4.284(D)) — `MUTATION B SURVIVED: decision endpoint in chat config yet gate passed` |
| `C` | remove the coverage-gap note | FAIL — `MUTATION C SURVIVED: coverage-gap note removed yet gate passed` |

`A` requires the gate to **name** the platform, not merely fail: a wiring gate that reddens without
saying which platform is unwired cannot be acted on. `B` is the §11.4.284 prohibition — a decision
endpoint wired into a *chat model* is a critical defect because it turns a typed decision into
generation, which is the one thing the pre-ladder stage exists to prevent.

`C` is the honest-boundary case. §11.4.280 requires that any call class a platform cannot intercept be
**stated verbatim as a coverage gap**; deleting that statement must fail the gate, because a silent gap
is indistinguishable from full coverage.

## Prerequisites

`bash`, `jq`, `python3`, `mktemp`, the gate, and a sandboxed `HOME`/agent-config tree. The three tools
are preflighted (`rc 2` = cannot determine). A GREEN run on the genuine fixture home is required first;
otherwise `SETUP FAILURE: gate not GREEN on genuine fixture home`, exit `2`.

## Usage examples

```bash
bash scripts/gates/cm_jev_wiring_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `PASS: cm_jev_wiring.sh genuinely discriminates (GREEN genuine / RED mutated)` |
| `1` | `FAIL: mutation test detected a bluff gate` |
| `2` | cannot determine: a required tool is missing, or the baseline was not GREEN |

## What a FAIL means, and the top three causes

1. **`B` survived** — a decision endpoint is present in a chat-model configuration and the gate accepted
   it. That is the §11.4.284(D) critical defect: decisions are being answered by a generative model
   while the layer reports itself as a decision stage.
2. **`A` survived** — a platform's hook block is gone and the layer still reports itself wired for that
   platform. Everything that platform decides silently goes to a generative tier.
3. **`C` survived** — the coverage-gap note was deleted and nothing noticed, so the documented gap
   (§11.4.280) silently becomes a claim of full coverage.

## Related scripts

- `scripts/gates/cm_jev_wiring.sh` — the gate.
- `scripts/jev/jev-setup.sh` — the per-agent installer whose artifacts the gate inspects.
- `scripts/gates/cm_jev_detection_mutation_test.sh`, `cm_jev_bootstrap_idempotent_mutation_test.sh`, `cm_jev_token_reduction_mutation_test.sh` — the rest of the Jev family.
- `Constitution.md` §1.1, §11.4.280, §11.4.284, §11.4.279.

## Last verified

2026-12-05T04:32:00Z — read directly from `scripts/gates/cm_jev_wiring_mutation_test.sh` (lines 1–24
and the tail). Not executed here.
