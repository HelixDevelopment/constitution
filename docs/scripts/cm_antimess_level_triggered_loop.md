# cm antimess level triggered loop — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T23:30:00Z |
| Status | active |
| Anchor | §11.4.233(B) |
| Script | `scripts/gates/cm_antimess_level_triggered_loop.sh` |

## Table of contents

- [Overview](#overview)
- [Checks](#checks)
- [Edge cases](#edge-cases)
- [Honest boundary](#honest-boundary)
- [Verdict contract](#verdict-contract)
- [Usage](#usage)
- [Prerequisites](#prerequisites)
- [Related](#related)


## Overview

Asserts the §11.4.233 anti-mess control plane is LEVEL-TRIGGERED rather than edge-triggered: one declared sweep registry (`config/constitution_rules_sweep.tsv`) holds the check set, one runner (`scripts/verify-all-constitution-rules.sh`) executes it, and the runner is invoked from BOTH trigger classes — a standing cadence seam outside `scripts/gates/` and an in-repo pipeline seam under `scripts/lib/`. The two classes must resolve to DIFFERENT seams; one seam that both pulls and pipelines is one trigger, and one trigger is exactly the shape the clause rejects.

## Checks

- the registry exists, is readable, and declares at least one executable gate row;
- the registry's runner exists at `scripts/verify-all-constitution-rules.sh`;
- trigger class A — an executable `.sh` seam outside `scripts/gates/` invokes the runner (the cadence class);
- trigger class B — an executable `.sh` seam under `scripts/lib/` invokes the runner (the pipeline class);
- the two classes resolve to different files.

## Edge cases

- A registry of comments only is FAIL (1), not BLIND: the instrument proved it could read the file's lines, so an empty registry is a MISSING CONDITION. BLIND is reserved for an unreadable file.
- A non-script mention of the runner (a fixture `.txt` baseline, a Markdown doc) is a CARRIER and is never accepted as a cadence seam — measured 2026-12-07, the first version accepted `scripts/fastcycle/tests/fixtures/core_ondemand/baseline_lines_sorted.txt`.
- Neither a registry nor a catalogue → SKIP (3): the project has not adopted a control plane.

## Honest boundary

This proves the LOOP is wired to both trigger classes. It does NOT prove every catalogued invariant of `config/antimess_invariants.tsv` is a registry row — measured 2026-12-07, three of the seven catalogued detectors (`cm_anchor_seam_coverage.sh`, `cm_gate_ledger_ratchet.sh`, `cm_codegraph_single_writer.sh`) were not sweep rows. That per-detector coverage stays with `CM-ANTIMESS-INVARIANT-CATALOGUE` plus a tracked remediation item; asserting it here would be the second source of truth §11.4.251 forbids.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never
PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding
per §11.4.96, never PASS). A control needle is consulted before any PASS or any
empty-derived verdict, so a blind instrument reports blindness rather than a
clean zero (§11.4.201(7)(b), §11.4.273).

## Usage

```bash
bash scripts/gates/cm_antimess_level_triggered_loop.sh [--root <project-root>]
```

`--root` exists so the §1.1 paired mutation test can point the gate at a scratch
tree; the default is the repository this file lives in.

## Prerequisites

`bash` 4+ with `grep`, `sed`, `awk`. Read-only: the gate writes nothing, runs no
`git` command and mutates no state.

## Related

- §11.4.233(B) — the clause;
- §11.4.233(A) — the catalogue the loop diffs;
- §11.4.32 — the sweep registry and its runner;
- §11.4.201(7)(b) / §11.4.273 — the control needle;
- §11.4.251 — one registry, never a fork;
- §11.4.96 — latent binding (the SKIP path).
- `scripts/gates/cm_antimess_level_triggered_loop_mutation_test.sh` — the §1.1 paired test.
