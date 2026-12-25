# cm_release_gate_anchor_wired.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T20:50:15Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [A deliberate absence in this file](#a-deliberate-absence-in-this-file)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-RELEASE-GATE-ANCHOR-WIRED` for **§11.4.298** (*"Release gate per product"*).

That anchor says: a deployable build is deployed or tagged **only** after a full, deterministic **LIVE** run of
every existing test on **connected target hardware of its product**, plus a **§11.4.293** comparison against the
build that hardware carried before. A product **without connected hardware or without a baseline is BLOCKED,
never green.**

This gate proves the rule is **present exactly once**, carries its load-bearing phrases, **matches its pinned
text**, and is cross-referenced in both directions across the canon:

| Surface | Asserted |
| --- | --- |
| Pinned text | the canon block, the mirror block and the **release-gate note of §11.4.293 as its whole paragraph**, each pinned by a **sha256 of its text without whitespace** |
| `Constitution.md` | one `### §11.4.298` block carrying the forensic note, the **seven** clauses (A)–(G), the **closed four-value gate-state table**, the honest boundary, every gate token, every escape-hatch flag and the citations to the anchors it composes |
| Composed anchor | §11.4.293 carries a dated *"Refinement note (2026-11-07, release gate)"* pointing back and stating **the one amended point of its clause (F)** |
| The four mirrors | `CLAUDE` / `AGENTS` / `QWEN` / `GEMINI` each carry exactly one compact §11.4.298 block-start with the four gate states, the per-product rule, the connected-hardware rule and the gate token |
| Generated artefacts | `constitution_index.yaml`, the group file, the progressive rule file and catalog |
| The seams | the propagation data-pack row, the generated propagation wrappers, the rule-to-seam binding, the `OWED-GATE-185` deferral row (naming a gate the canon block names) and the post-update hook |

### A deliberate absence in this file
The deferred gate's token is **read from the deferral registry, never written literally in this file.** A literal
`CM-` token of another gate in a non-mutation-test `.sh` counts as an *implementation site* for the §11.4.227(A)
ledger — which would turn a deferral into a **phantom implementation**. No product or device name appears in this
file either.

## Prerequisites
- `bash`, `grep`, `sha256sum`, `mktemp`.
- The full canon at `--root`: `Constitution.md`, the four mirrors, the §11.4.293 release-gate note, the generated
  artefacts, the deferral registry and the seam files.

## Usage examples
```bash
# the pre-build invocation
bash scripts/gates/cm_release_gate_anchor_wired.sh

# explicit root
bash scripts/gates/cm_release_gate_anchor_wired.sh --root /path/to/constitution

# print the sha256 pins of the pinned blocks (for a deliberate re-pin)
bash scripts/gates/cm_release_gate_anchor_wired.sh --print-digests

# verdict lines only
bash scripts/gates/cm_release_gate_anchor_wired.sh --quiet
```
Flags: `--root <dir>`, `--quiet`, `--print-digests`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | The rule is present once, its pinned text matches, and every cross-reference and seam holds. |
| `1` | At least one assertion FAILed — a missing block, an incomplete clause set, a **pin mismatch**, an absent back-reference, a missing seam row, or the deferred gate's name missing from the registry. |
| `2` | **BLIND** — `--root` is not a directory, `mktemp` failed, or a **control needle** could not be trusted. |

BLIND is the instrument-side verdict: the gate runs control needles before any verdict, so it proves the same
instrument can **see** a known-present block through the same path before reporting one missing. A failed needle
yields **BLIND (2)**, never "the block is absent" — a blind instrument and a clean tree return the identical quiet
zero (§11.4.201(6), §11.4.273). **A pin mismatch is a genuine exit 1**: the text on disk is no longer what was
pinned.

## Edge cases
- **A pin mismatch is either real drift or an intended edit.** For real drift, restore the text. For an intended
  edit, re-pin deliberately with `--print-digests`. Never weaken the pin to a substring match.
- **The §11.4.293 note is bounded to one amended point** (its clause (F)). A longer note means the amendment has
  crept beyond what §11.4.298 authorises.
- **The four gate states are closed.** `RELEASABLE` / `BLOCKED-NO-HARDWARE` / `BLOCKED-NO-BASELINE` /
  `REGRESSED`-class states; a fifth invented state in the block fails.
- **Whitespace-insensitive pinning**: reflowing a paragraph does not trip the pin, changing a word does.
- **Honest scope (§11.4.6).** A PASS proves the rule's **text** is present, pinned and wired. It does **not**
  prove any build was run on hardware, compared, gated or reported — that item-level seam is `OWED-GATE-185`,
  implemented by the consuming project.

## Internal behaviour
Parses `--root` / `--quiet` / `--print-digests`, guards the root and `mktemp` as BLIND (2), defines `blind()` to
exit 2 with a reason, runs the control needles, then extracts the single `### §11.4.298` block and asserts its
elements. It computes whitespace-stripped sha256 digests over the pinned paragraphs against the recorded pins
(printing them under `--print-digests`), checks the §11.4.293 refinement note as a whole paragraph, the four
mirrors for one compact block-start each, the generated artefacts and the seam list — reading the deferred gate's
name from the registry rather than hardcoding it. Exit 0 on a clean run, else 1.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts
- `scripts/gates/cm_release_gate_anchor_wired_mutation_test.sh` — the paired §1.1 mutation test; it edits a
  pinned paragraph, drops the back-reference and removes a seam row in turn, and proves the gate refuses (and
  that breaking the needle yields BLIND, never a silent PASS).
- `scripts/gates/cm_pr_delivery_anchor_wired.sh` — the §11.4.297 sibling; together they cover the delivery and
  release halves of the PR workflow.
- `scripts/gates/gate_ledger_deferrals.tsv` — the registry the deferred gate's name is read from.

## Last verified
2026-12-04 — the asserted surfaces, the sha256 pinning discipline, the no-literal-token design, flags and exit
contract read from `scripts/gates/cm_release_gate_anchor_wired.sh` (422 lines) in this worktree.
