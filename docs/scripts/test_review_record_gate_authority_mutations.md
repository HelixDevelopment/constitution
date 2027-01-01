# test_review_record_gate_authority_mutations.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2027-01-01T14:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

The paired-mutation runner (§1.1 / §11.4.115(F) / §11.4.276(D)) for the `review_record.py`
verdict-authority fix (T048 restart round 1, R7 B1/B2). For **every** mutation listed, a scratch mirror of
`fastcycle/review/` plus the review_record test suites is built, ONE exact-text mutation is applied to the
mirror's `review_record.py`, and the suites are run against the mirror. KILLED = at least one suite exits
non-zero. The runner FAILS on any SURVIVED or ERROR mutation, and on a control (unmutated) mirror that is
not fully GREEN — a red control makes every "kill" meaningless. The live tree is never modified.

Scope note (V3 round 4, R4-F3 — REPLACED, not extended): every guard **sub-clause** is now mutated
mechanically by `sweep_review_record_subclauses.sh`, one AST-derived mutant per `and`/`or` operand of
every decision construct in the call graph of `cmd_gate`/`cmd_record`. The round-1..3 fixer-authored
mutations (O1..O24, `R2-*`, `G-*-off`) that the sweep subsumes were therefore removed from this list. What
remains is what the sweep **cannot** generate: the R7 reviewer's verbatim M1..M5, the round-2 reviewer's
surviving non-equivalent mutants (V3-N4/6/8/11/12), the round-3 reviewer's R3-M1..M11, the round-4
reviewer's R4-A..R4-I verbatim (except R4-C, re-expressed because its target line was replaced by a
whole-store walk), the data-flow guards `G-T-LINK-EDGE-off` / `G-E-NONBLOCK-off`, the store-tier ledger
mutants RVR1/RVR3b, and the CON-033 round-4 structural `RF-chain-*` rewrites of `_resolution_chain`.

The file carries `# fastcycle-timeout-s: 1500` in its header: measured 914 s alone (nice -n 15, load 22 rising to 33),
times 1.5, rounded up; the `run_all.sh` 240 s default cannot fit it.

## Prerequisites

- `bash`, `python3`, `git`-free operation (mutations are plain text edits), and a writable temp dir.
- The review_record suites it runs (`test_review_record_*_regression.sh`, `test_review_record_subclause_cases.sh`)
  must be present and green on the unmutated tree, or the control fails and nothing else counts.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_gate_authority_mutations.sh
```

There are no flags; the mutation list is embedded in the file. `--review-record-mutations`-style
filtering is not offered.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Control GREEN and every mutant KILLED. |
| `1` | A mutant SURVIVED, a mutation's anchor text did not match exactly once (ERROR), or the control mirror was not green. |
| `2` | Scratch dir unusable, or `run_suites` refused because `control.rc` was missing, empty or lacked a suite line (guarded by `test_review_record_gate_authority_mutations_control_rc_red.sh`). |
| `77` | Every mutant was killed, but the control skipped proof legs (`CONTROL_SKIP` named, `SKIP reason=control_proof_legs_skipped`): SKIP, never PASS. |

The `77` row is load-bearing: a 77 from a *mutant* run is NOT a kill (that is exactly the R2-F3 defect
`test_review_record_skip_status_red.sh` pins), so the runner compares a mutant's status against the
control's and requires a DIFFERENCE.

## Internal behaviour

- Each mutation is a `(old text, new text)` pair that must occur **exactly once** in the mirror; a
  non-matching anchor is reported as `ERROR`, never silently skipped (a mutation that no longer applies
  proves nothing).
- The verify step exports the mirror's suites against the mirror's tool; the control run establishes the
  baseline status set (which suites skip on this host), and a mutant is killed only when some suite's
  status DIFFERS from that baseline.
- Per-mutant scratch dirs are removed as the run goes (`rm -rf "${tmp:?}/m"`), so a killed run leaves at
  most one mirror behind.
- Several mutants are documented as **equivalent** (for example R3-M12, the merge representative) with the
  reason recorded in the guard table rather than here — this file lists them so they are not
  re-litigated each round.

## Edge cases

- A host without `podman` or writable all-root-owned directories makes the R4-CAP legs SKIP; the runner
  then exits `77` even though every mutant it could run was killed. Reading that as PASS is the exact
  defect the sibling suite exists to prevent.
- Mutations whose target code no longer exists (V3-N1/N2, R3-M4/M5/M8, R4-B) are documented as obsoleted
  by structural replacement; they are not applied, so their absence is not a coverage gap by itself.
- `RF-chain-*` mutants are killed by `test_review_record_resolution_ground_truth.sh`, not by the
  `gate_authority_*` suites — a run of this file alone therefore under-reports their kill evidence.

## Related scripts

- `test_review_record_skip_status_red.sh` — pins this runner's `77` semantics (K1–K4, M1–M4).
- `sweep_review_record_subclauses.sh` / `test_sweep_review_record_subclauses_red.sh` — the mechanical
  generator whose mutants replace the removed fixer-authored set.
- `test_review_record_guard_table.sh` — the meta-check that every guard in the call graph is bound to ≥ 1
  mutation here (a data-flow guard) or to an isolating case.
