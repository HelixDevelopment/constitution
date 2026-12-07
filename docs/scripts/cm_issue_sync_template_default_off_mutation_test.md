# cm_issue_sync_template_default_off_mutation_test.sh — the §1.1 proof that the issue-sync template cannot default to live

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:27:00Z |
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

The paired mutation for `cm_issue_sync_template_default_off.sh`
(`CM-ISSUE-SYNC-TEMPLATE-DEFAULT-OFF`, §11.4.300). The gate asserts that the shipped
`.workable-items-sync.yaml` template is **`enabled: false`** and `mode: dry-run` — the §11.4.300(A)
default-OFF rule, so no clone starts mirroring workable items to GitHub Issues by accident.

Eight mutations, each planted in a **throwaway copy**, and each must fail **for the right reason** —
`want()` takes an expected message fragment, because a gate that exits non-zero for an unrelated cause
would otherwise satisfy the case:

| Id | Planted defect | Expected |
| --- | --- | --- |
| `M1` | template `enabled: true` | `1` |
| `M2` | template `mode: apply` | `1` |
| `M3` | an unknown key in the template | `1` |
| `M4` | a token value inside `token_vars` | `1` |
| `M5` | the template removed entirely | `2` |
| `M6` | a `config.py` that stops rejecting unknown keys (a unit test must then fail) | `1`, citing `unit tests` |
| `M7` | a duplicate key (last wins) in the template | `1`, citing `duplicate key` |
| `M8` | a YAML 1.1 bare boolean (`enabled: yes`) | `1`, citing `enabled must be a boolean` |

`M5` is the only case expecting `2`, and it is the right answer: a missing template is
BLIND/cannot-decide, not a violation. `M6` reaches *past* the gate into the validator's own unit tests —
the recognition that a config loader that accepts unknown keys makes every other assertion decorative.
`M8` catches YAML 1.1's `yes`/`no`, which a YAML 1.2 reader parses as a string, so a naive truthiness
check silently enables the mechanism.

## Prerequisites

`bash`, `sed`, `python3`, `mktemp -d`, the template, and `scripts/issue_sync/config.py`. Temp dir only.

## Usage examples

```bash
bash scripts/gates/cm_issue_sync_template_default_off_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS: CM-ISSUE-SYNC-TEMPLATE-DEFAULT-OFF is a genuine gate` |
| `1` | a mutation survived, or the gate failed without citing the expected reason |
| `2` | environment error (and the expected code for the `M5` missing-template case) |

## What a FAIL means, and the top three causes

1. **`M1`/`M2` survived** — a fresh consumer turns the mirror ON, or into `apply`, by default. That is
   the single most consequential §11.4.300 defect: it publishes work item titles to remotes nobody
   opted into.
2. **`M4` survived** — a token value is acceptable inside `token_vars`, which is a §11.4.10 credential
   leak by template.
3. **`M6` survived** — the config loader accepts unknown keys, so every future "set this key" rule is
   advisory. A typo'd guard is indistinguishable from an absent one.

## Related scripts

- `scripts/gates/cm_issue_sync_template_default_off.sh` — the gate.
- `scripts/gates/cm_issue_sync_verifier_proof_mutation_test.sh`, `cm_issues_sync_pipeline_proof_mutation_test.sh` — the other two §11.4.300 pairs.
- `templates/workable_items_sync/.workable-items-sync.yaml` (or the shipped template path) — the file under test.
- `Constitution.md` §1.1, §11.4.300, §11.4.10.

## Last verified

2026-12-05T04:27:00Z — read directly from
`scripts/gates/cm_issue_sync_template_default_off_mutation_test.sh` (lines 1–12 and the tail). Not executed here.
