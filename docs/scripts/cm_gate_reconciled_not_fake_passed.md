# cm_gate_reconciled_not_fake_passed.sh

| Field | Value |
| --- | --- |
| Gate | `CM-GATE-RECONCILED-NOT-FAKE-PASSED` |
| Anchor | §11.4.227(A) (composes §11.4.32, §11.4.201, §11.4.273) |
| Script | `scripts/gates/cm_gate_reconciled_not_fake_passed.sh` |
| Paired mutation test | `scripts/gates/cm_gate_reconciled_not_fake_passed_mutation_test.sh` |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:56:45Z |
| Status | implemented |
| Last verified | 2026-12-08 |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

§11.4.227(A) refuses silent gate debt: every `CM-*` gate named in the corpus is
EITHER implemented OR covered by a registered deferral row. A one-way check is
satisfiable by a lie in either direction, so this gate checks BOTH:

1. **Reconciliation (ledger → tree).** No deferral row in
   `scripts/gates/gate_ledger_deferrals.tsv` may name a gate that IS
   implemented. An implementation is a script that (a) declares its own id via
   `GATE="<id>"` or a title line `# <file> — <ID> gate`, and (b) ships its paired
   `_mutation_test.sh`. A **scaffold** that declares the id but ships no paired
   test is NOT an implementation — its deferral is honest.
2. **Ratchet over the stale set (§11.4.62 / §11.4.135 adoption fence).** The set
   of stale rows must EQUAL the checked-in baseline
   `config/gate_reconciliation_baseline.tsv`: a stale row that the baseline does
   not cover is a `NEW_STALE_DEFERRAL` FAIL, and a baseline row that is no longer
   stale is a `BASELINE_ROW_NOT_STALE` FAIL (prune it). The baseline may only
   SHRINK; an empty baseline is the intended steady state.
3. **Sweep integrity (§11.4.32).** Every `gate`-kind row of
   `config/constitution_rules_sweep.tsv` must name a runner that exists and
   parses (`bash -n`), plus — when the paired-test column is not `-` — a paired
   §1.1 test that exists and parses. The sweep invokes runners as
   `bash <path>`, so the **execute bit is not the condition**; demanding it would
   refuse a working runner (§11.4.201(1) false-positive refusal).
4. **Row shape.** Every sweep row carries exactly the seven TAB-separated fields
   its own layout block declares.

## Prerequisites

bash 4+ with associative arrays, git (root discovery only), mktemp. No network,
no device, no build.

## Usage examples

```bash
# default: root = enclosing git work-tree
bash scripts/gates/cm_gate_reconciled_not_fake_passed.sh

# explicit inputs (used by the paired mutation test, which mutates a scratch tree)
bash scripts/gates/cm_gate_reconciled_not_fake_passed.sh \
    --root /tmp/tree --gates-dir /tmp/tree/scripts/gates \
    --ledger /tmp/tree/ledger.tsv --sweep /tmp/tree/sweep.tsv \
    --baseline /tmp/tree/baseline.tsv

# verbose: print the resolved paths
bash scripts/gates/cm_gate_reconciled_not_fake_passed.sh --verbose

# the paired §1.1 proof that the gate is load-bearing
bash scripts/gates/cm_gate_reconciled_not_fake_passed_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND (a declared input is unreadable, or a
control needle fails) · `3` SKIP (no deferral rows and no sweep gate rows — a
project that declares no ledger has nothing to reconcile; a SKIP is never a PASS).

Environment overrides (consumer DATA): `CM_GATE_RECONCILED_ROOT`,
`CM_GATE_RECONCILED_GATES_DIR`, `CM_GATE_RECONCILED_LEDGER`,
`CM_GATE_RECONCILED_SWEEP`, `CM_GATE_RECONCILED_BASELINE`.

## Edge cases

- **Mention vs declaration.** A gate id that merely appears in another script
  (a cross-reference, a comment, a doc string) is a CARRIER, not an
  implementation (§11.4.201(7)(a)). The needle set proves this: a same-named
  script whose header never declares the id must NOT count as stale.
- **Scaffold.** `cm_safe_rm_protected_list_equals_guard.sh`, and siblings created
  before their paired test existed, declare the id but shipped no paired test;
  they are deferred, not implemented, and the gate reports exactly that.
- **Empty baseline.** Permitted and intended: it means no deferral outlives its
  gate. A first row added there is already a measured regression to justify.
- **Concurrent ledger edits.** In a shared work-tree another process may add or
  retire rows between runs; the ratchet turns that into a visible FAIL rather
  than a silent drift, and the baseline must be re-measured.
- **BLIND is not PASS.** An unreadable ledger, sweep or gates directory exits 2.

## Internal behaviour

Read-only. One `mktemp -d` scratch directory holds the control needles: a
declaring script plus its paired test (positive), a same-named script that does
not declare the id (decoy), a scaffold without a paired test, an unrelated name
(negative), and a parseable vs a syntactically broken shell fixture. If any
needle misbehaves the gate refuses with `VERDICT: BLIND` rather than reporting a
stale-set verdict from a blind instrument (§11.4.201(7)(b), §11.4.273).

## Related scripts

- `scripts/gates/cm_gate_ledger_ratchet.sh` — the §11.4.227(A) ledger ledger
  ratchet over the unimplemented count.
- `scripts/verify-all-constitution-rules.sh` + `config/constitution_rules_sweep.tsv`
  — the §11.4.32 post-pull sweep this gate audits.
- `scripts/gates/cm_anchor_seam_coverage.sh` — the anchor → seam map.

## Last verified

2026-12-08 — gate `VERDICT: PASS` on this tree (459 deferral rows, 0 stale, 101
sweep gate rows, 0 unmet obligation); paired mutation test 13/13 sub-cases GREEN.
