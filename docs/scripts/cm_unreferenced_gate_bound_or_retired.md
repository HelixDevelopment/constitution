# cm_unreferenced_gate_bound_or_retired.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-04 |
| Last modified | 2026-12-21T07:26:13Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The disposition set (closed, first match wins)](#the-disposition-set-closed-first-match-wins)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **FR-019**: a gate that exists on disk but is reached by no seam must be either **BOUND** to a seam or
**RETIRED** with evidence. Neither is not an option. The sweep enumerates every gate under the gates directory,
assigns each exactly one disposition from a closed set, and REFUSES while any gate is `UNBOUND`.

Anchor: **§11.4.227(A)** (a prose carrier never counts as an implementation — a script no seam reaches is the same
failure one layer down: it looks like coverage in a directory listing and refuses nothing). Composes §11.4.124
(the git-history citation a retirement requires) and §11.4.201(1)(7)(a)(b) (match structure, not substring; a
false accusation is as serious as a false pass).

### The disposition set (closed, first match wins)
| Disposition | Meaning |
| --- | --- |
| `BOUND-SEAM-LITERAL` | The gate's basename appears on a **non-comment** line of a declared seam file (`wiring_seam_files.tsv`). |
| `BOUND-DATA-DISPATCH` | The gate's filename is reproduced by applying a declared dispatcher rule (`wiring_data_dispatch.tsv`) to a **real row** of that rule's data pack, and the dispatcher is itself reachable — named on a non-comment line of a declared seam file, or itself derived by another declared rule. |
| `BOUND-PAIRED-MUTATION` | A `*_mutation_test.sh` whose paired gate exists. |
| `DEFERRED-REGISTERED` | The token has a row in the deferrals registry — owed debt against a tracked item. |
| `RETIRED-CITED` | The token has a removals-registry row carrying a valid §11.4.124 git-history citation. |
| `UNBOUND` | None of the above. The sweep REFUSES. |

Two mechanisms exist because a naive one manufactures dozens of false findings: a gate name inside a **comment**
is a carrier, not an invocation (comment lines are stripped before the literal scan), and the propagation suite
never contains the names of the gates it runs — it **constructs** them from a data pack, which is why
`BOUND-DATA-DISPATCH` mirrors the dispatcher's own derivation instead of inventing a parallel one.

### Measured verdict on this repository (2026-12-07T17:21:54Z)
The sweep runs against the canon's **own** seams and produces a real verdict instead of `store_UNREADABLE`:
```text
OK   inputs: 709 gate file(s); seam code 4947 non-comment line(s) from 11 file(s); needle "__wiring_sweep_control_needle_v1.sh" SEEN; negative control clean
OK   dispositions: seam-literal=17 data-dispatch=390 paired-mutation=236 deferred=2 retired-cited=0 UNBOUND=64
CM-UNREFERENCED-GATE-BOUND-OR-RETIRED: REFUSE — 64 of 709 gate(s) UNBOUND
```
**64 gates are reached by no seam in this repository.** That is a true statement about the canon, not a stale
artifact: those gates may be run by a consuming project's pre-build seam, but that reach is invisible from here,
so the sweep must not claim it. Two runs of the same tree produced identical counts; the figures are a **point
measurement of one tree state**, and the tree moves, so a freshly produced result file — which carries the
fingerprint it was computed against — is the authority, not this excerpt. (Round mainfix: there is no tracked result any
more; `scripts/gates/wiring_sweep_result.tsv` is untracked and ignored, and `lib/wiring_sweep_precondition.sh`
`wiring_sweep_produce` writes a fresh one into a scratch path.) Of the 64, the gate itself is one
(`cm_unreferenced_gate_bound_or_retired.sh`), which is the honest consequence of the deliberate decision below.

The gate is **not** registered in the §11.4.32 sweep registry (`config/constitution_rules_sweep.tsv`): an exit `2`
maps to `BLIND` there, which would make every constitution pull BLIND. That absence is a recorded decision, not an
oversight — the remedy for the 64 is a seam each, or a registered deferral with the reason written down, and that
is tracked work rather than something this doc can assert is done.

## Prerequisites
- POSIX `sh`, `awk`, `grep`, `sed`, `sort`, `cut`, `find`, and `sha256sum` (or a `cksum` fallback).
- A root whose declared seam files exist. The shipped seam list (`scripts/gates/wiring_seam_files.tsv`) names
  **this repository's own** seams (`scripts/verify-all-constitution-rules.sh`, `scripts/post_update_hook.sh`, the
  guard hooks, `scripts/release.sh`, …). A **consumer** supplies its own lists with `--seams` / `--dispatch`,
  because a seam list describes one tree.
- `scripts/gates/wiring_seam_files.tsv`, `wiring_data_dispatch.tsv`, `gate_ledger_deferrals.tsv`,
  `gate_ledger_removals.tsv` (the last may be empty).
- Optional output path via `--result`; `--no-write` keeps the sweep side-effect-free.
- Parses clean under both `sh -n` and `bash -n` (§11.4.67).

## Usage examples
```bash
# full sweep, writing the result file (only when --result is given; the bare run is report-only)
sh scripts/gates/cm_unreferenced_gate_bound_or_retired.sh --root /path/to/consumer-project --result /path/to/wiring_sweep_result.tsv

# report only; do not write the result file
sh scripts/gates/cm_unreferenced_gate_bound_or_retired.sh --root /path/to/consumer-project --no-write

# point every input explicitly (how the paired mutation test isolates itself)
sh scripts/gates/cm_unreferenced_gate_bound_or_retired.sh --root . --gates-dir scripts/gates \
  --seams scripts/gates/wiring_seam_files.tsv --dispatch scripts/gates/wiring_data_dispatch.tsv \
  --deferrals scripts/gates/gate_ledger_deferrals.tsv --removals scripts/gates/gate_ledger_removals.tsv \
  --result /tmp/sweep.tsv

# tree-state fingerprint only
sh scripts/gates/cm_unreferenced_gate_bound_or_retired.sh --root /path/to/consumer-project --fingerprint

# self-validation of the instrument
sh scripts/gates/cm_unreferenced_gate_bound_or_retired.sh --selftest
```
**There is no `--quiet` flag.** Passing one is rejected with `REFUSE: unknown argument "--quiet"` and exit `2`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | ALLOW — every gate is bound, deferred, or cited-retired. |
| `1` | Reserved, not currently produced. |
| `2` | REFUSE — at least one gate is `UNBOUND`, **or** an input was unreadable, **or** the control needle came back blind. |

This deliberately deviates from the house `0/1/2 = PASS/FAIL/BLIND` shape: an UNBOUND gate is a **REFUSE (2)**, not
a FAIL (1), because the finding is that the *wiring* — the instrument — is missing, which is what a refusal means.
Read the `REFUSE:` prefix and its reason token, not the numeric code alone.

## Edge cases
- **A declared seam file is unreadable** → `REFUSE: store_UNREADABLE` naming every unreadable seam. The gate
  explicitly refuses to treat "cannot read" as "no reference", because that would convert an instrument failure
  into findings against every gate. **Measured on a bare constitution checkout up to 2026-12-05:** exit `2`,
```text
  REFUSE: store_UNREADABLE — declared seam file(s) unreadable: device/rockchip/rk3588/tests/pre_build_verification.sh
  scripts/commit_all.sh scripts/git_hooks/pre-commit ... constitution/scripts/hooks/guard-work-track-binding.sh
```
  That was a real defect and it is fixed: `wiring_seam_files.tsv` and `wiring_data_dispatch.tsv` carried a
  **consumer's** seam list (an RK3588 project's gated tree, written with a `constitution/` prefix that exists only
  inside a consumer checkout), so the sweep refused on every run and its result file went stale — the last one
  written before the fix (2026-08-23) recorded `gates=196` against a canon holding `709` gate files. The lists now
  describe **this** repository's own seams. A consumer still supplies **its own** lists, because "which seams reach
  the gates" is a question about one tree:
```bash
scripts/gates/cm_unreferenced_gate_bound_or_retired.sh \
    --root <consumer-root> \
    --seams <consumer-root>/config/wiring_seam_files.tsv \
    --dispatch <consumer-root>/config/wiring_data_dispatch.tsv
```
- **Zero gate files enumerated** → `REFUSE: control_needle_BLIND` (a zero from a blind enumerator is not an empty
  population).
- **Every seam file strips to zero non-comment lines** → `REFUSE: control_needle_BLIND`.
- **Known-present sentinel did not resolve, or the negative-control sentinel matched** → `REFUSE:
  control_needle_BLIND`; an over-matching scan makes every absence it reports unreliable.
- **A dispatcher reachable by neither route** → `REFUSE: mechanism_NEVER_OBSERVED_REFUSING` naming it. A rule whose
  dispatcher is named on a non-comment line of a declared seam, **or** is itself derived by another declared rule
  (one declared indirection, resolved to a fixpoint), is reachable; anything else is a coverage bluff. The chain
  route exists because the canon's covenant suite is reached only through the §11.4.32 sweep registry: without it,
  the suite and its 115 wrappers were falsely accused of being unreferenced (self-test `GF5` proves the chained
  case binds, `GM1` proves the unreachable case still refuses).
- **A stale result file cannot pass**: the sweep writes a fingerprint over exactly the inputs it read (gate files,
  seam files, data packs, both registries). Any input change changes the fingerprint, so a result computed against
  an earlier tree cannot satisfy a later one (FR-021's precondition predicate).
- **Honest boundary (§11.4.6): reachability, not execution.** A literal reference on a non-comment line proves the
  gate's path is reached by executable code in the seam. It does **not** prove the call executes on every run — a
  gate behind a false conditional still counts here. Proving a gate has actually *refused* is a different layer
  (`cm_first_refusal_observed.sh`).

## Internal behaviour
1. Parses arguments; an unknown one is `REFUSE: unknown argument` with exit `2`.
2. Creates a `mktemp -d` scratch store; a failure is `REFUSE: store_UNREADABLE`.
3. Enumerates `cm_*.sh` under the gates dir; zero found is a blind control-needle refusal.
4. Reads every declared seam file, strips comment lines, and scans for each gate basename (positive/negative
   sentinel controls run first).
5. Applies each data-dispatch rule to its real data rows to reconstruct constructed names, repeating to a fixpoint
   so a rule whose dispatcher is derived by an earlier rule is itself reachable.
6. Pairs `*_mutation_test.sh` files with their gates (an orphan mutation test is a finding; a mutation test is not
   reported a second time for its gate's unboundness — one root cause, one finding).
7. Consults the deferrals and removals registries, assigns exactly one disposition per gate, writes the result file
   plus fingerprint (unless `--no-write`), and ALLOWs or REFUSEs.

## Paired mutation
`scripts/gates/cm_unreferenced_gate_bound_or_retired_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It plants an unbound gate and an orphaned mutation test in a fixture tree and requires the
sweep to REFUSE on each, and it exercises the blind-enumeration and blind-sentinel refusals so the control needles
are proven live rather than vacuous.

## Related scripts
- `scripts/gates/wiring_seam_files.tsv`, `wiring_data_dispatch.tsv` — the declared binding inputs.
- `scripts/gates/gate_ledger_deferrals.tsv`, `gate_ledger_removals.tsv` — deferral and retirement registries.
- `scripts/lib/wiring_sweep_precondition.sh` — FR-021's predicate that consumes the result fingerprint.
- `scripts/gates/cm_gate_ledger_ratchet.sh` — the sibling question (is the named gate implemented at all?).
- `scripts/gates/cm_first_refusal_observed.sh` — has a *bound* gate ever actually refused?
- `scripts/gates/cm_rule_binds_to_seam.sh` — the rule-anchor analogue of this gate's sweep.
- `Constitution.md` §11.4.227, §11.4.124, §11.4.201 — the anchors.

## Last verified
2026-12-04T18:58:10Z — run from the **constitution worktree** (no consumer seam files present), therefore BLIND by
design:

```text
$ sh scripts/gates/cm_unreferenced_gate_bound_or_retired.sh --no-write ; echo rc=$?
REFUSE: store_UNREADABLE — declared seam file(s) unreadable: ... — a seam that cannot be read cannot be shown to
reference anything, and treating that as 'no reference' would convert an instrument failure into findings against
every gate
rc=2
```

`--selftest` was also confirmed to run; its ALLOW/REFUSE fixture verdicts use the same reason tokens above.
A green ALLOW run requires a consumer project root and is **UNCONFIRMED** from this checkout.
