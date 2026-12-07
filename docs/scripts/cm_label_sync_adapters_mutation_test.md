# cm_label_sync_adapters_mutation_test.sh — the §1.1 proof that a TESTED adapter row cannot exist without evidence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:35:00Z |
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

The paired mutation for `cm_label_sync_adapters.sh` (`CM-LABEL-SYNC-ADAPTERS`, §11.4.182). The gate
asserts the label-sync adapter set: every adapter script exists, is executable, carries its §11.4.18
header, and every `ADAPTERS.md` row uses a level from the **closed vocabulary** with the evidence that
level requires.

The test builds a CLEAN disposable fixture root (all structural artefacts plus an honest `ADAPTERS.md`)
that MUST PASS under `--structural-only`, then applies eleven independent mutations on **fresh copies**,
each of which must make the gate FAIL:

| # | Mutation |
| --- | --- |
| 1–3 | an adapter script missing / not executable / without a §11.4.18 header |
| 4–5 | `ADAPTERS.md` missing / no row for `kimi` |
| 6 | a row uses a level outside the closed vocabulary (kimi row: `WORKS`) |
| 7 | a **TESTED** row with **no evidence reference** — the capability bluff |
| 8 | an **UNCONFIRMED** row that omits the wrapper fallback |
| 9 | `install_adapters.sh` no longer defaults to `dry-run` |
| 10 | `_edit_config.py` no longer backs up |
| 11 | `_edit_config.py` no longer refuses invalid files |

Rows 7 and 8 are the substance of the closed vocabulary. `TESTED` is a claim that acquires an evidence
obligation; a `TESTED` row with no evidence is the exact shape §11.4.228 and §11.4.259 forbid.
`UNCONFIRMED` is not a free pass either — §11.4.228's discipline requires that an unconfirmed platform
state its fallback, so omitting the wrapper fallback must fail.

Row 9 is the destructive-default check (a switch that would rewrite live agent configuration by
default), and 10–11 are the editor's safety properties (backup before write; refuse an invalid file).

## Prerequisites

`bash`, `sed`, `mktemp -d`, and the sibling gate. Temp fixture under `$TMPDIR`, removed on `EXIT`. No
network, no real-tree edit.

## Usage examples

```bash
bash scripts/gates/cm_label_sync_adapters_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate FAILs on every mutation AND PASSes on the clean fixture |
| `1` | an expectation was violated |
| `2` | the gate script is missing |

House convention. The verdict line is `✅ META: all expectations held` or
`❌ META: violations above`, and each `expect fail "<label>" …` names the mutant.

## What a FAIL means, and the top three causes

1. **Mutation 7 survived** — a `TESTED` adapter row with no evidence is accepted. Every consumer then
   trusts a capability nobody proved, which is the §11.4.228 bluff in its canonical form.
2. **Mutation 9 survived** — the installer no longer defaults to dry-run, so wiring the adapters
   mutates live agent configuration on first run.
3. **Mutations 10/11 survived** — the config editor stopped backing up or stopped refusing an invalid
   file, which turns a routine label change into an unrecoverable edit.

## Related scripts

- `scripts/gates/cm_label_sync_adapters.sh` — the gate.
- `scripts/gates/cm_label_sync_core_mutation_test.sh`, `cm_label_sync_hooks_mutation_test.sh`, `cm_label_sync_mcp_mutation_test.sh`, `cm_label_sync_render_mutation_test.sh` — the other four label-sync pairs.
- `Constitution.md` §1.1, §11.4.182, §11.4.228, §11.4.259, §11.4.201.

## Last verified

2026-12-05T04:35:00Z — read directly from `scripts/gates/cm_label_sync_adapters_mutation_test.sh`
(lines 1–28 and the tail). Not executed here.
