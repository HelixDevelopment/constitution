# cm antimess reconcile or refuse mutation test — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-31T16:30:00Z |
| Status | active |
| Anchor | §11.4.233(C) |
| Script | `scripts/gates/cm_antimess_reconcile_or_refuse_mutation_test.sh` |

## Table of contents

- [Overview](#overview)
- [Sub-cases](#sub-cases)
- [Verdict contract](#verdict-contract)
- [Usage](#usage)
- [Prerequisites](#prerequisites)
- [Related](#related)


## Overview

Asserts every catalogued anti-mess invariant carries a DECIDABLE reconcile-or-refuse disposition, so no drift is silently skipped because nobody decided who owns it. Per row it checks the dedup key (id shape, plane agreement, uniqueness), the disposition (closed set, with any `owned-by:` owner resolvable), the evidence shape (machine-readable only), and that the declared condition is a condition rather than a restatement of the detector's own name.

Proves the gate is genuinely load-bearing (§1.1) by mutating the CONDITION in a
disposable scratch tree (§11.4.84). D43: the mutation changes the DATA the gate reads
— a registry row, a disposition, a sub-fact, a choice, a reconciler's git call —
never decoration, and never the ledger the gate consults.
## Sub-cases

The mutation list is in the script header and prints one `MUTATION-TEST:` line
per case plus a `MUTATION-TEST-SUMMARY: pass=N fail=M` line. A golden-GOOD case
precedes every mutation so a gate that fails everything cannot pass the harness.
T11/T12 are consumer fixtures with no deferral registry (rc 0, as before the loader), T13 a symlinked `deferrals.d` (rc 2), T14 an owner resolved only through a `deferrals.d` fragment (rc 1 without it, rc 0 with it).

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never
PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding
per §11.4.96, never PASS). A control needle is consulted before any PASS or any
empty-derived verdict, so a blind instrument reports blindness rather than a
clean zero (§11.4.201(7)(b), §11.4.273).

## Usage

```bash
bash scripts/gates/cm_antimess_reconcile_or_refuse_mutation_test.sh [--root <project-root>]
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
