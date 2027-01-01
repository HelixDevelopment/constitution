# cm_github_issues_source_anchor_wired.sh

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
`CM-GITHUB-ISSUES-SOURCE-ANCHOR-WIRED` for **§11.4.296** — *"GitHub Issues are a source of workable items"*.

That rule says: the issues assigned to a declared account are imported on a declared interval, one tracker item
per issue, re-checked by content hash, answered by a guarded status write-back, and proven by a fail-closed
gate; the direction is **GitHub → tracker only**. This gate proves the rule is **present exactly once,
complete, and cross-referenced in both directions** across the canon:

| Surface | Asserted |
| --- | --- |
| `Constitution.md` | one `### §11.4.296` block carrying the operator order, the quoted scope ruling, the **eleven** clauses (A)–(K) — source declaration and direction; periodic sync and run record; one item per issue; content-hash re-check; guarded status write-back; external-tracker leg; derived documents; response time; the done ladder; the evidence gate; what is not changed — the honest boundary, every gate token, every escape-hatch flag and the citations to the anchors it composes |
| Composed anchors | §11.4.93 / §11.4.148 / §11.4.294 each carry a dated *"Refinement note (2026-11-05)"* pointing back at §11.4.296 |
| The four mirrors | `CLAUDE` / `AGENTS` / `QWEN` / `GEMINI` each carry exactly one compact §11.4.296 block-start with the marker line, the issue-creation ban, the closed write-back words, the quoted scope ruling and this gate's token |
| Generated artefacts | `constitution_index.yaml`, the group file, the progressive rule file and catalog |
| The seams | the propagation data-pack row, the generated propagation wrappers, the rule-to-seam binding, the `OWED-GATE-181` deferral row (naming a gate the canon block names) and the post-update hook that runs this gate |

**Honest boundary (§11.4.6).** This gate proves the **rule** is present and wired. It does **not** prove that
any sync runs, that a snapshot is complete, that a write-back reached the platform, or that the external tracker
credentials exist. That item-level seam is the deferred gate `OWED-GATE-181`, tracked as owed work.

## Prerequisites
- `bash`, `grep`, `mktemp`.
- The full canon at `--root`: `Constitution.md`, the four mirrors, the generated artefacts and the seam files.

## Usage examples
```bash
# the pre-build invocation; root = the constitution checkout
bash scripts/gates/cm_github_issues_source_anchor_wired.sh

# explicit root
bash scripts/gates/cm_github_issues_source_anchor_wired.sh --root /path/to/constitution

# verdict lines only
bash scripts/gates/cm_github_issues_source_anchor_wired.sh --quiet
```
Flags: `--root <dir>`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | The rule is present once, complete, and cross-referenced on every asserted surface. |
| `1` | At least one assertion FAILed — a missing block, an incomplete clause set, an absent back-reference, or a missing seam row. |
| `2` | **BLIND** — `--root` is not a directory, `mktemp` failed, or a **control needle** could not be trusted. |

The BLIND case is the load-bearing one. Control needles run before any verdict: the gate proves the same
instrument can **see** a known-present block through the same path before it reports one absent. If a needle
fails the result is **BLIND (2)**, never "the block is missing" — a blind instrument and a clean tree return the
identical quiet zero (§11.4.201(6), §11.4.273). Exit 2 therefore means **nobody has looked**; fix the
instrument or the environment, not the anchor text.

## Edge cases
- **Exactly one block-start per file** — a duplicate is the §11.4.227(B) duplication shape and fails.
- **Compact vs full form is legitimate.** Mirrors carry a compact block-start; `Constitution.md` carries the
  full block. The comparison is presence + required tokens, not byte equality across layers.
- **Mid-body citations never count as a block-start** — the gate matches structural anchors, not substrings.
- **The deferral row must name a gate the canon names.** A row citing an invented gate name fails, because the
  deferral would then be tracking nothing.
- **Read-only** apart from its `mktemp` scratch directory.

## Internal behaviour
Parses `--root` / `--quiet`, guards the root and `mktemp` as BLIND (2), defines `blind()` to emit the reason and
exit 2, runs the control needles, then walks `Constitution.md` for the single `### §11.4.296` block and asserts
the clause markers (A)–(K), the gate token, the flag list and the composed-anchor citations; then the four
mirrors for one compact block-start each; then the generated artefacts and the five seam files. Zero failures
exits 0, otherwise 1.

## Carrier full text (WP5a)

This tool reads each governance carrier through `carrier_body` (`scripts/gates/lib/carrier_body.sh`, see `carrier_body.md`): the file that holds the carrier's FULL text, never a thin carrier. While a carrier is declared `full` in `config/carrier_forms.tsv` the file read is the root carrier itself, so every result is unchanged. Evidence: `docs/qa/ctx_wp5a/matrix_after.tsv`.

## Related scripts
- `scripts/gates/cm_github_issues_source_anchor_wired_mutation_test.sh` — the paired §1.1 mutation test; it
  deletes a clause, a back-reference and a seam row in turn and proves the gate refuses (and that breaking the
  needle turns the verdict BLIND, never a silent PASS).
- `scripts/gates/cm_github_issues_source_anchor_wired.sh`'s own deferred item-level seam — `OWED-GATE-181`,
  implemented by the consuming project.
- `scripts/hooks/post_update_hook.sh` — the §11.4.164 pull-time seam that runs the gate.

## Last verified
2026-12-04 — asserted surfaces, the control-needle BLIND rule, flags and exit contract read from
`scripts/gates/cm_github_issues_source_anchor_wired.sh` (358 lines) in this worktree.
