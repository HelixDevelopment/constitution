# cm antimess reconcile or refuse — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-31T16:30:00Z |
| Status | active |
| Anchor | §11.4.233(C) |
| Script | `scripts/gates/cm_antimess_reconcile_or_refuse.sh` |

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

Asserts every catalogued anti-mess invariant carries a DECIDABLE reconcile-or-refuse disposition, so no drift is silently skipped because nobody decided who owns it. Per row it checks the dedup key (id shape, plane agreement, uniqueness), the disposition (closed set, with any `owned-by:` owner resolvable), the evidence shape (machine-readable only), and that the declared condition is a condition rather than a restatement of the detector's own name.

## Checks

- the id matches `INV-<plane>-NN`, the plane letter is in {R,G,S,P} and agrees with the row's plane field;
- ids are unique — a repeating dedup key is not a key;
- `reconcile_class` is `auto-safe`, `operator-gated`, or `owned-by:<CM-NAME>` where the owner resolves to a real `scripts/gates/<slug>.sh` or a registered §11.4.227(A) deferral row;
- `evidence` is one of `verdict-log`, `tsv-row`, `exit-code`, `ratchet-count`;
- `desired_condition` is non-empty and is not the detector's basename.

## Edge cases

- An `owned-by:` owner that names nothing is FAIL: it is the refusal that never happens.
- Deferral rows are read through `scripts/gates/lib/deferrals_load.sh` (baseline file plus `deferrals.d` fragments). A root with no registry at all (no baseline file, no `deferrals.d`) counts as zero deferral rows, so a project without a registry keeps its pre-loader verdicts; a registry that exists but cannot be loaded (dangling baseline, symlinked or unreadable `deferrals.d`, bad fragment) is BLIND, exit 2.
- A row whose condition text IS the detector's name is FAIL — the detector cannot be wrong about its own title, so the row states nothing checkable.

## Honest boundary

Proves every catalogued invariant HAS a decidable disposition. It does not prove the disposition is the right one, and it does not prove the reconciler is idempotent on a clean state — that is each detector's own §1.1 paired test, bound by §11.4.233(E).

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never
PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding
per §11.4.96, never PASS). A control needle is consulted before any PASS or any
empty-derived verdict, so a blind instrument reports blindness rather than a
clean zero (§11.4.201(7)(b), §11.4.273).

## Usage

```bash
bash scripts/gates/cm_antimess_reconcile_or_refuse.sh [--root <project-root>]
```

`--root` exists so the §1.1 paired mutation test can point the gate at a scratch
tree; the default is the repository this file lives in.

## Prerequisites

`bash` 4+ with `grep`, `sed`, `awk`. Read-only: the gate writes nothing, runs no
`git` command and mutates no state.

## Related

- §11.4.233(C) — the clause;
- §11.4.233(A) — the catalogue;
- §11.4.233(E) — the sibling guard gate;
- §11.4.101 — reversible-safe default;
- §11.4.66 — the operator decision a high-blast drift is routed to;
- §11.4.227(A) — the deferral registry used to resolve an owner;
- §11.4.54 — stable, never-reused ids.
- `scripts/gates/cm_antimess_reconcile_or_refuse_mutation_test.sh` — the §1.1 paired test.
