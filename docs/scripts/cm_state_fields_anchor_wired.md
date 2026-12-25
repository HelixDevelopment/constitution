# cm_state_fields_anchor_wired.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T20:50:15Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The one-spelling rule, and why it is a count](#the-one-spelling-rule-and-why-it-is-a-count)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-STATE-FIELDS-ANCHOR-WIRED` for **§11.4.294** — reproduction and investigation states are **workable-item
fields**.

That anchor says: every defect item carries a `reproduction_state` and an `investigation_state` from closed
vocabularies; they gate the lifecycle transitions and the `PROVISIONAL-DONE` / `VERIFIED-DONE` levels; a regressed
reproduction reopens the item; and every derived document and the external-tracker mirror **quote both states from
the parent item**.

This gate proves the rule is present exactly once, complete, and cross-referenced in both directions:

| Surface | Asserted |
| --- | --- |
| `Constitution.md` | one `### §11.4.294` block carrying the operator mandate, the **two closed vocabularies (six values each)**, the **nine** transition rows T1..T9, the evidence-or-demotion rule, the applicability clause, the PROVISIONAL / VERIFIED matrix, the three reopen situations and their regress lines, the propagation and mirror contracts, the honest boundary, every gate token, every escape-hatch flag, and the citations to the anchors it composes |
| One spelling per state | the **long** token `blocked-no-device-with-recorded-blocker` (the §11.4.292(B) spelling) is the state; the short `blocked-no-device` occurs **exactly once per block**, in the sentence that declares it an **input alias** |
| Composed anchors | §11.4.34 / .93 / .148 / .290 / .292 each carry a dated *"Refinement note (2026-11-03)"* pointing back at §11.4.294 |
| The four mirrors | `CLAUDE` / `AGENTS` / `QWEN` / `GEMINI` each carry exactly one compact §11.4.294 block-start with both vocabularies, the two body lines and this gate's token |
| The item template | `scripts/reporting/report_item.sh` renders the state carriers |
| Generated artefacts | `constitution_index.yaml`, the group file, the progressive rule file and catalog |
| The seams | the propagation data-pack row, the generated propagation wrappers, the rule-to-seam binding and the post-update hook |

### The one-spelling rule, and why it is a count
§11.4.294 requires **one spelling** of every state to be stored, rendered and quoted. The long
`blocked-no-device-with-recorded-blocker` form is the state; the short `blocked-no-device` form is an **input
alias** only. So the gate asserts the short form occurs **exactly once per block** — in the sentence that declares
it an alias. Zero occurrences would mean the alias is undeclared; more than one would mean the short form has
leaked into prose as if it were a state.

## Prerequisites
- `bash`, `grep`, `mktemp`.
- The full canon at `--root`: `Constitution.md`, the four mirrors, the five refinement notes, the item template,
  the generated artefacts and the seam files.

## Usage examples
```bash
# the pre-build invocation
bash scripts/gates/cm_state_fields_anchor_wired.sh

# explicit root
bash scripts/gates/cm_state_fields_anchor_wired.sh --root /path/to/constitution

# verdict lines only
bash scripts/gates/cm_state_fields_anchor_wired.sh --quiet
```
Flags: `--root <dir>`, `--quiet`, `-h/--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | The rule is present once, complete, and cross-referenced on every asserted surface. |
| `1` | At least one assertion FAILed — a missing block, an incomplete vocabulary or transition row, a wrong alias count, an absent back-reference, or a missing seam row. |
| `2` | **BLIND** — `--root` is not a directory, `mktemp` failed, or a **control needle** could not be trusted. |

BLIND is the instrument-side verdict: control needles run before any verdict, so a failed needle yields **BLIND
(2)** rather than "the block is missing". A blind instrument and a clean tree return the identical quiet zero
(§11.4.201(6), §11.4.273) — exit 2 means **nobody has looked**, and only exit 1 is a real incompleteness finding.

## Edge cases
- **The alias count is a real assertion, not a style nit.** An extra `blocked-no-device` in the prose means two
  spellings of one state, which is exactly the drift §11.4.294 forbids (it is the same class as the §11.4.266(B)
  closed-vocabulary strictness).
- **Nine transition rows is a count.** T1..T9 must all be present; a merged or dropped transition means a lifecycle
  path is ungated.
- **Six values in each vocabulary.** A seventh value, or a synonym, fails — the vocabularies are closed.
- **The evidence-or-demotion rule is asserted.** A state above the defaults needs a resolved captured-evidence
  path; when that evidence no longer resolves the state is **demoted** (`reproduced-*` → `UNREPRODUCED`,
  `root-cause-found-with-evidence` → `root-cause-unconfirmed`) and the demotion is shown, never silent.
- **Exactly one block-start per file**; a duplicate is the §11.4.227(B) duplication shape.
- **Honest scope (§11.4.6).** A PASS proves the **rule, vocabularies, transition table and carriers** are present
  and wired. It does **not** prove a consuming project's tracker columns exist, that the lifecycle transitions are
  enforced in the engine, or that derived docs quote the parent item — those are the deferred
  `CM-STATE-FIELDS-LIFECYCLE` / `CM-STATE-PROPAGATION` / `CM-STATE-TRACKER-MIRROR` item-level seams.

## Internal behaviour
Parses `--root` / `--quiet`, guards the root and `mktemp` as BLIND (2), defines `blind()` to exit 2 with a reason,
runs the control needles, then inspects `Constitution.md` for the single `### §11.4.294` block and asserts its
elements (mandate, both six-value vocabularies, T1..T9, evidence-or-demotion, applicability, PROVISIONAL /
VERIFIED matrix, three reopen situations with regress lines, propagation and mirror contracts, honest boundary,
gate tokens, flags, citations) — including the exact-once count of the short alias per block. It then checks the
five refinement notes, the four mirrors for one compact block-start each, the item template's state carriers, the
generated artefacts and the seam entries. Exit 0 when clean, else 1.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts
- `scripts/gates/cm_state_fields_anchor_wired_mutation_test.sh` — the paired §1.1 mutation test; it duplicates the
  short alias, drops a transition row and removes a seam row in turn, and proves the gate refuses (and that
  breaking the needle turns the verdict BLIND, never a silent PASS).
- `scripts/reporting/report_item.sh` — renders the state carriers this gate asserts.
- `scripts/gates/cm_repro_first_anchor_wired.sh` — the §11.4.292 sibling whose long-form spelling this anchor
  standardises on.
- `scripts/gates/cm_provisional_done_anchor_wired.sh` — the §11.4.290 sibling whose levels these states gate.

## Last verified
2026-12-04 — the two vocabularies, the T1..T9 transition set, the one-spelling alias count, the five refinement
notes, the control-needle BLIND rule, flags and exit contract read from
`scripts/gates/cm_state_fields_anchor_wired.sh` (432 lines) in this worktree.
