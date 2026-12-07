# cm_gate_ledger_ratchet.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:56:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts the §11.4.227(A) **named-gate ledger** invariant: every `CM-*` gate token named anywhere in
`Constitution.md` is either **implemented** (the token appears in an executable gate site under `scripts/`) or
covered by a **registered deferral** pointing at a tracked item — and that the count of unimplemented tokens is
**monotone-decreasing** against a checked-in baseline. It also refuses a gate name that **vanished** from the
corpus without a removal citation.

Anchor: **§11.4.227(A)**. The reasoning recorded in the anchor is that a rule corpus can measure its own health
"in words present" and therefore grow words instead of seams; a named gate with no implementation is debt, and
unmeasured debt grows. This gate is the census + ratchet that makes that debt visible, counted and shrinking.

It is a thin, decoupled wrapper: the reusable engine is `scripts/gates/gate_ledger.sh` (§11.4.28), and this
script supplies THIS project's real inputs.

## Prerequisites
- `bash`, `grep`, `awk`, `sort`, `comm`, `wc`, `mktemp`.
- Under `--root`:
  - `Constitution.md` — the canonical corpus.
  - optionally the **status-summary archive** named by the preamble `| Status summary |` cell when it says older
    entries are "kept on demand in `<path>`;". When that pointer is present it must resolve, otherwise the gate
    is BLIND. (This keeps a §11.4.61(A) rotation ledger-neutral.)
  - `scripts/` — the implementation tree, scanned **recursively**; gate sites are not confined to `scripts/gates/`.
  - `scripts/gates/gate_ledger_deferrals.tsv` — `<gate>\t<tracked-item-id>[\t<note>]`.
  - `scripts/gates/gate_ledger_baseline.txt` — a **bare integer**, the monotone ratchet ceiling.
  - `scripts/gates/gate_ledger_prev_names.txt` — previous full gate-name snapshot, for vanished-name detection.
  - `scripts/gates/gate_ledger_removals.tsv` — `<gate>\t<reason>` removal citations; may be empty.
- `scripts/gates/gate_ledger.sh` next to this script.
- No environment variables, no network, no privileges.

## Usage examples
```bash
# the release-gating check; --root defaults to two directories above this script
bash scripts/gates/cm_gate_ledger_ratchet.sh
# → exit 0

# terse: suppress the per-status ledger dump (the summary and FAIL lines always print)
bash scripts/gates/cm_gate_ledger_ratchet.sh --quiet
# → exit 0

# point the SAME gate at a disposable scratch copy (this is how the paired mutation test works)
bash scripts/gates/cm_gate_ledger_ratchet.sh --root /tmp/scratch-constitution --quiet
```
There is no `--help` flag and no other flag; unknown arguments are a configuration error.
`--quiet` suppresses only the ledger dump — it never suppresses the summary or a FAIL.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every named `CM-*` gate is implemented-or-deferred within the baseline, and no name vanished uncited. |
| `1` | FAIL — an unbacked new gate name, a vanished name without a removal citation, or the unimplemented count rose above the baseline. |
| `2` | BLIND / configuration error — an input the gate cannot read (notably an unresolvable status-summary archive pointer), or a bad argument. |

## Edge cases
- **Unresolvable status-summary archive pointer** → BLIND (exit `2`). A pointer the corpus declares but the tree
  cannot resolve is an instrument failure, never "no archive".
- **Missing baseline / deferrals / prev-names file** → the gate cannot compute a ratchet and reports BLIND rather
  than passing on an absent ceiling.
- **A name dropped from the corpus with no `gate_ledger_removals.tsv` row** → FAIL, named. Deleting names is the
  cheapest way to lower a count and is exactly the gaming channel §11.4.227(A) closes.
- **Raising the baseline** is not something this gate does. The baseline is read-only here; raising it is an
  explicit reviewable commit, never a silent bump.
- **A PASS is not a claim that the gates work.** This gate counts implementation *sites* and deferrals. Whether a
  site can refuse is a different assertion (see `cm_first_refusal_observed.sh` and
  `cm_mechanism_observed_refusing.sh`).

## Internal behaviour
1. Resolves `ROOT` from `--root`, else two directories above the script.
2. Reads the `| Status summary |` preamble cell of `Constitution.md`; if it declares an archive path, resolves it
   and adds it to the corpus (BLIND if it does not resolve).
3. Extracts every `CM-*` token from the corpus.
4. Scans `scripts/` recursively for executable occurrences of each token, ignoring prose carriers (§11.4.227(A):
   a mention in a comment or document is not an implementation).
5. Loads the deferrals registry, subtracts implemented and deferred tokens, and compares the remainder with
   `gate_ledger_baseline.txt`.
6. Compares the current name set with `gate_ledger_prev_names.txt`; every vanished name needs a
   `gate_ledger_removals.tsv` row.
7. Prints the ledger (unless `--quiet`), the engine's summary line, then the PASS/FAIL banner.
Read-only: no file is written, no baseline is updated.

## Paired mutation
`scripts/gates/cm_gate_ledger_ratchet_mutation_test.sh` is the §1.1 paired mutation and is the file the release
suite actually invokes (`config/full_suite_manifest.tsv`). It plants a newly-named gate with neither an
implementation nor a deferral, and a silently vanished name, in a disposable scratch root and requires this gate
to FAIL on each — the proof that the ledger is not a presence-only census. Regenerating the baseline number is a
separate, deliberate act, not part of the mutation test.

## Related scripts
- `scripts/gates/gate_ledger.sh` — the reusable engine (`check` / ledger rendering) this gate drives.
- `scripts/gates/gate_ledger_deferrals.tsv`, `gate_ledger_baseline.txt`, `gate_ledger_prev_names.txt`,
  `gate_ledger_removals.tsv` — the four checked-in registries.
- `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh` — the sibling seam-binding sweep (a gate that exists
  but no seam references).
- `scripts/gates/cm_first_refusal_observed.sh` — the next question after "implemented": has it ever refused?
- `scripts/gates/cm_rule_binds_to_seam.sh` — binds rule anchors, and reads the SAME baseline file for its
  aggregate backstop.
- `Constitution.md` §11.4.227 — the normative anchor.

## Last verified
2026-12-04T18:56:30Z — `bash scripts/gates/cm_gate_ledger_ratchet.sh --quiet` → exit `0`, final line:

```text
✅ CM-GATE-LEDGER-RATCHET: PASS — every named CM-* gate is implemented-or-deferred within the checked-in monotone-decrease baseline; no uncited vanished name
```
