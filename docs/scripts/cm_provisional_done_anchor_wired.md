# cm_provisional_done_anchor_wired.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T20:50:15Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-PROVISIONAL-DONE-ANCHOR-WIRED` for **§11.4.290** — optimistic done with parallel background verification:
`PROVISIONAL-DONE` vs `VERIFIED-DONE`, automatic non-silent reopen, honest release labelling.

The gate proves the rule is **present exactly once, complete, and cross-referenced in both directions** across the
canon:

| Surface | Asserted |
| --- | --- |
| `Constitution.md` | one `### §11.4.290` block carrying the operator **verbatim quote**, both state names, the Status carrier + `Verification:` line, the scheduled-job rule, the automatic non-silent reopen **with its NOT-contrary-evidence list**, the labelling rule, the release/changelog duty, the honest boundary, **both** gate tokens, every escape-hatch flag, and the citations to the anchors it refines |
| Refined anchors | §11.4.15 / .33 / .108 / .123 / .226 each carry a dated *"Refinement note (2026-10-27)"* pointing back at §11.4.290 |
| The four mirrors | `CLAUDE` / `AGENTS` / `QWEN` / `GEMINI` each carry exactly one compact §11.4.290 block-start with the state names and the `Verification:` carrier |
| The lifecycle skill | `skills/workable-item-lifecycle/SKILL.md` |
| Generated artefacts | `constitution_index.yaml`, the group file, the progressive rule file and catalog |
| The seams | the propagation data-pack row, the generated propagation wrappers, and the post-update hook that runs this gate on every pull |

## Prerequisites
- `bash`, `grep`, `mktemp`.
- The full canon at `--root`: `Constitution.md`, the four mirrors, the refinement notes in the five refined
  anchors, the lifecycle skill, the generated artefacts and the seam files.

## Usage examples
```bash
# the pre-build invocation
bash scripts/gates/cm_provisional_done_anchor_wired.sh

# explicit root
bash scripts/gates/cm_provisional_done_anchor_wired.sh --root /path/to/constitution

# verdict lines only
bash scripts/gates/cm_provisional_done_anchor_wired.sh --quiet
```
Flags: `--root <dir>`, `--quiet`, `-h/--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | The rule is present once, complete, and cross-referenced on every asserted surface. |
| `1` | At least one assertion FAILed — a missing block, an incomplete carrier set, an absent back-reference, a missing skill or seam row. |
| `2` | **BLIND** — `--root` is not a directory, `mktemp` failed, or a **control needle** could not be trusted. |

BLIND is the instrument-side verdict, and it is deliberately distinct from FAIL: the gate runs control needles
before any verdict, so it proves the same instrument can **see** a known-present block through the same path
before it reports one missing. A failed needle yields **BLIND (2)**, never "the block is absent" — a blind
instrument and a clean tree return the identical quiet zero (§11.4.201(6), §11.4.273). **Exit 2 means nobody has
looked**; exit 1 means the canon is genuinely incomplete.

## Edge cases
- **The `Verification:` carrier is the mechanical hook.** §11.4.290 keeps `PROVISIONAL-DONE` on Status
  `Ready for testing` / `In testing` plus a mandatory `Verification:` line, and never in the Fixed file. The gate
  asserts both mirrors carry that carrier name, because a state without its carrier is unqueryable.
- **The NOT-contrary-evidence list is part of the assertion.** §11.4.290(2) enumerates what does *not* justify a
  reopen (a RED on a pre-fix artefact, a wrong target or fingerprint, a BLIND or erroring instrument, a lower
  evidence class). A block that omits that list would let a broken instrument trigger a false reopen.
- **Both gate tokens must appear.** The anchor names two gates; a block carrying only one has dropped half the
  enforcement surface.
- **Exactly one block-start per file**; a duplicate is the §11.4.227(B) duplication shape.
- **Honest scope (§11.4.6).** A PASS proves the **rule** is present and cross-referenced. It does **not** prove a
  consuming project's tracker carries the `Verification:` line, that a job is scheduled at marking time, or that
  the automatic reopen executes — the gate's own header names that item-level seam as each consumer's own tracked
  work.

## Internal behaviour
Parses `--root` / `--quiet`, guards the root and `mktemp` as BLIND (2), defines `blind()` to exit 2 with a reason,
runs the control needles, then walks `Constitution.md` for the single `### §11.4.290` block and asserts the listed
elements (quote, both state names, carrier, scheduled-job rule, reopen rule with its exclusion list, labelling,
release duty, honest boundary, both gate tokens, flags, citations). It then checks the five refinement notes as
dated paragraphs, the four mirrors for one compact block-start each with the state names and the carrier, the
lifecycle skill, the generated artefacts and the three seam entries. Zero failures exits 0, otherwise 1.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts
- `scripts/gates/cm_provisional_done_anchor_wired_mutation_test.sh` — the paired §1.1 mutation test; it removes
  the `Verification:` carrier, drops a refinement note and a seam row in turn, and proves the gate refuses (and
  that breaking the needle turns the verdict BLIND, never a silent PASS).
- `skills/workable-item-lifecycle/SKILL.md` — the lifecycle skill the gate asserts is present.
- `scripts/hooks/post_update_hook.sh` — the §11.4.164 pull-time seam that runs this gate.
- `scripts/gates/cm_state_fields_anchor_wired.sh` — the §11.4.294 sibling (reproduction and investigation states).

## Last verified
2026-12-04 — the asserted surfaces, the control-needle BLIND rule, the item-level honest boundary, flags and exit
contract read from `scripts/gates/cm_provisional_done_anchor_wired.sh` (294 lines) in this worktree.
