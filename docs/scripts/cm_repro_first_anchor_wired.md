# cm_repro_first_anchor_wired.sh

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
`CM-REPRO-FIRST-ANCHOR-WIRED` for **§11.4.292** (*"Reproduce first"*).

That anchor says: every issue being fixed is **reproduced LIVE before** any cause hypothesis is acted on or any fix
is written; the item carries a closed-vocabulary reproduction record; `RED`-before / `GREEN`-after are on **one
command, one target and one symptom signature**; the root cause is **proven**, not hypothesised; there is a
deterministic **live coverage test**; and a fix under blocked reproduction lands only as `PROVISIONAL-DONE`
labelled `UNREPRODUCED`.

This gate proves the rule is **present exactly once, complete, and cross-referenced in both directions**:

| Surface | Asserted |
| --- | --- |
| `Constitution.md` | one `### §11.4.292` block carrying the operator mandate, the **four-value** closed result vocabulary, both item labels, the `Reproduction:` carrier **and its template default**, every required evidence field, the RED/GREEN pairing key, the blocked-reproduction clause, the not-reproducible clause, the investigation and live-coverage clause, the honest boundary, every gate token, every escape-hatch flag, and the citations to the anchors it composes |
| Composed anchors | §11.4.43 / .115 / .146 / .199 each carry a dated *"Refinement note (2026-11-03)"* pointing back at §11.4.292 |
| The four mirrors | `CLAUDE` / `AGENTS` / `QWEN` / `GEMINI` each carry exactly one compact §11.4.292 block-start with the four result values, the `Reproduction:` carrier, the `UNREPRODUCED` label and this gate's token |
| The item template | `scripts/reporting/report_item.sh` renders the `**Reproduction:** none — UNREPRODUCED` line for a **Bug**; both workable-item skills document the `Reproduction:` field and its closed vocabulary |
| Generated artefacts | `constitution_index.yaml`, the group file, the progressive rule file and catalog |
| The seams | the propagation data-pack row, the generated propagation wrappers, the rule-to-seam binding and the post-update hook |

The **template default** is part of the assertion for a specific reason: a Bug item created without a reproduction
record must start labelled `UNREPRODUCED`, so "not yet reproduced" is the honest default rather than silence.

## Prerequisites
- `bash`, `grep`, `mktemp`.
- The full canon at `--root`: `Constitution.md`, the four mirrors, the four refinement notes, the item template,
  both workable-item skills, the generated artefacts and the seam files.

## Usage examples
```bash
# the pre-build invocation
bash scripts/gates/cm_repro_first_anchor_wired.sh

# explicit root
bash scripts/gates/cm_repro_first_anchor_wired.sh --root /path/to/constitution

# verdict lines only
bash scripts/gates/cm_repro_first_anchor_wired.sh --quiet
```
Flags: `--root <dir>`, `--quiet`, `-h/--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | The rule is present once, complete, and cross-referenced on every asserted surface. |
| `1` | At least one assertion FAILed — a missing block, an incomplete field set or vocabulary, an absent back-reference, a missing template default, or a missing seam row. |
| `2` | **BLIND** — `--root` is not a directory, `mktemp` failed, or a **control needle** could not be trusted. |

BLIND is the instrument-side verdict. The gate runs control needles before any verdict, so a failed needle means
**nobody has looked** — it never means "the block is missing". A blind instrument and a clean tree return the
identical quiet zero (§11.4.201(6), §11.4.273), which is exactly why the needle exists. Exit 1 is the real
incompleteness; exit 2 is a broken instrument or a bad root.

## Edge cases
- **The four-value result vocabulary is closed.** A fifth state, or a synonym, fails — the anchor fixes
  `reproduced-live` / `reproduced-host-fixture` / `not-reproducible-with-evidence` /
  `blocked-no-device-with-recorded-blocker`, and §11.4.294 stores one spelling of each.
- **The RED/GREEN pairing key is asserted, not just mentioned.** "One command, one target, one symptom signature"
  is what makes the GREEN evidence attributable to the *same* defect rather than to a different one.
- **The `UNREPRODUCED` template default must be rendered by the item engine**, not merely documented — otherwise a
  new Bug silently carries no label at all.
- **Exactly one block-start per file**; a duplicate is the §11.4.227(B) duplication shape.
- **Honest scope (§11.4.6).** A PASS proves the **rule and its carriers** are present and wired. It does **not**
  prove any defect was actually reproduced, that a record's evidence resolves, or that a root cause was truly
  proven — those are §11.4.292's runtime obligations and §11.4.294's per-item state fields.

## Internal behaviour
Parses `--root` / `--quiet`, guards the root and `mktemp` as BLIND (2), defines `blind()` to exit 2 with a reason,
runs the control needles, then inspects `Constitution.md` for the single `### §11.4.292` block and asserts the
listed elements (mandate, four-value vocabulary, both labels, carrier + template default, evidence fields, pairing
key, the three clauses, honest boundary, gate tokens, flags, citations). It then checks the four refinement notes
as dated paragraphs, the four mirrors for one compact block-start each, the item template's rendered line, both
workable-item skills, the generated artefacts and the seam entries. Exit 0 when clean, else 1.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts
- `scripts/gates/cm_repro_first_anchor_wired_mutation_test.sh` — the paired §1.1 mutation test; it removes the
  template default, drops a refinement note and a seam row in turn, and proves the gate refuses (and that
  breaking the needle turns the verdict BLIND, never a silent PASS).
- `scripts/reporting/report_item.sh` — renders the `**Reproduction:** none — UNREPRODUCED` default this gate
  asserts.
- `scripts/gates/cm_state_fields_anchor_wired.sh` — the §11.4.294 item-field sibling (reproduction and
  investigation states).
- `scripts/gates/cm_scope_and_image_noworse_anchor_wired.sh` and `cm_provisional_done_anchor_wired.sh` — the
  §11.4.293 / §11.4.290 siblings from the same 2026-11-03 operator mandate.

## Last verified
2026-12-04 — the asserted surfaces, the template-default requirement, the control-needle BLIND rule, flags and
exit contract read from `scripts/gates/cm_repro_first_anchor_wired.sh` (369 lines) in this worktree.
