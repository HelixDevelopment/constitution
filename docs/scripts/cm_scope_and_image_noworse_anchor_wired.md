# cm_scope_and_image_noworse_anchor_wired.sh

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
`CM-SCOPE-AND-IMAGE-NOWORSE-ANCHOR-WIRED` for **§11.4.293**, which carries two coupled rules.

**Scope discipline.** All work serves a main-Roadmap item, inside the codebase context of the issue it fixes; every
commit names its Roadmap item; every out-of-scope edit carries a reason from a **closed list**.

**Image no-worse proof.** Every produced flashing image is **LIVE-compared test by test** with the previously
flashed image's baseline, on the **same board and harness**, yielding a closed verdict: `NO-WORSE-PROVEN` /
`REGRESSED` / `INCOMPARABLE-BASELINE-MISSING`.

This gate proves the rule is present exactly once, complete, and cross-referenced in both directions:

| Surface | Asserted |
| --- | --- |
| `Constitution.md` | one `### §11.4.293` block carrying the operator mandate, the scope clause **with its two trailers and the four-value closed reason list**, the comparison inputs (same board, harness, suite, command, image identities), the **three-value** closed verdict **and its reason codes**, the `INCONCLUSIVE`-is-a-regression rule, the more-stable rule, the record, the release / tag / changelog duty, the honest boundary, every gate token, every escape-hatch flag, and the citations to the anchors it composes |
| Composed anchors | §11.4.40 / .114 / .135 each carry a dated *"Refinement note (2026-11-03)"* pointing back at §11.4.293 |
| The four mirrors | `CLAUDE` / `AGENTS` / `QWEN` / `GEMINI` each carry exactly one compact §11.4.293 block-start with the three verdicts, the four reasons, the `Roadmap-Item` trailer and this gate's token |
| The lifecycle skill | `skills/workable-item-lifecycle/SKILL.md` documents the two commit trailers and the reason list |
| Generated artefacts | `constitution_index.yaml`, the group file, the progressive rule file and catalog |
| The seams | the propagation data-pack row, the generated propagation wrappers, the rule-to-seam binding and the post-update hook |

## Prerequisites
- `bash`, `grep`, `mktemp`.
- The full canon at `--root`: `Constitution.md`, the four mirrors, the three refinement notes, the lifecycle skill,
  the generated artefacts and the seam files.

## Usage examples
```bash
# the pre-build invocation
bash scripts/gates/cm_scope_and_image_noworse_anchor_wired.sh

# explicit root
bash scripts/gates/cm_scope_and_image_noworse_anchor_wired.sh --root /path/to/constitution

# verdict lines only
bash scripts/gates/cm_scope_and_image_noworse_anchor_wired.sh --quiet
```
Flags: `--root <dir>`, `--quiet`, `-h/--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | The rule is present once, complete, and cross-referenced on every asserted surface. |
| `1` | At least one assertion FAILed — a missing block, an incomplete verdict/reason set, an absent back-reference, a missing skill or seam row. |
| `2` | **BLIND** — `--root` is not a directory, `mktemp` failed, or a **control needle** could not be trusted. |

BLIND means the instrument could not be trusted — the gate runs control needles before any verdict, so a failed
needle yields **BLIND (2)**, never "the block is missing". A blind instrument and a clean tree produce the same
quiet zero (§11.4.201(6), §11.4.273), so exit 2 means **nobody has looked**, and only exit 1 is a real
incompleteness finding.

## Edge cases
- **`INCONCLUSIVE` is a regression, not a pass.** The anchor's rule — INCONCLUSIVE never counts as no-worse — is a
  load-bearing phrase the gate asserts. An `INCONCLUSIVE` baseline-PASS test on the new image must be treated as
  lost, which is precisely the §11.4.201(6) false-null the rule closes.
- **The reason list is closed and four-valued.** A fifth out-of-scope reason fails: the list exists so an
  out-of-scope edit is *categorised*, not merely annotated.
- **Both trailers are asserted**: `Roadmap-Item:` and `Out-of-scope:`. A block carrying only one has dropped half
  the enforcement surface.
- **Comparison inputs are part of the assertion** — same board, harness, suite, command and both image identities.
  Without them a "no worse" claim compares two different things.
- **Exactly one block-start per file**; a duplicate is the §11.4.227(B) duplication shape.
- **Honest scope (§11.4.6).** A PASS proves the **rule's text and carriers** are present and wired. It does **not**
  prove any image was actually compared, that a baseline existed, or that a verdict was honest — those are
  §11.4.293's runtime obligations and the deferred `CM-IMAGE-NO-WORSE-PROVEN` /
  `CM-COMMIT-NAMES-ROADMAP-ITEM` seams.

## Internal behaviour
Parses `--root` / `--quiet`, guards the root and `mktemp` as BLIND (2), defines `blind()` to exit 2 with a reason,
runs the control needles, then inspects `Constitution.md` for the single `### §11.4.293` block and asserts the
listed elements (mandate, scope clause with trailers and reason list, comparison inputs, three-value verdict with
reason codes, INCONCLUSIVE rule, more-stable rule, record, release duty, honest boundary, gate tokens, flags,
citations). It then checks the three refinement notes, the four mirrors for one compact block-start each, the
lifecycle skill, the generated artefacts and the seam entries. Exit 0 when clean, else 1.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts
- `scripts/gates/cm_scope_and_image_noworse_anchor_wired_mutation_test.sh` — the paired §1.1 mutation test; it
  drops a verdict, the INCONCLUSIVE rule and a seam row in turn, and proves the gate refuses (and that breaking
  the needle turns the verdict BLIND, never a silent PASS).
- `skills/workable-item-lifecycle/SKILL.md` — documents the two trailers and the closed reason list.
- `scripts/gates/cm_repro_first_anchor_wired.sh` and `cm_provisional_done_anchor_wired.sh` — the §11.4.292 /
  §11.4.290 siblings from the same 2026-11-03 operator mandate.
- `scripts/gates/cm_release_gate_anchor_wired.sh` — the §11.4.298 sibling, whose refinement note amends this
  anchor's clause (F).

## Last verified
2026-12-04 — the asserted surfaces, the INCONCLUSIVE-is-a-regression rule, the control-needle BLIND semantics,
flags and exit contract read from `scripts/gates/cm_scope_and_image_noworse_anchor_wired.sh` (368 lines) in this
worktree.
