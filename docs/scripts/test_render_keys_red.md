# test_render_keys_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

T062 RED test (SpecKit-004 "fast-dev-cycles", Phase 5 / User Story 2; `plan.md` T-C12; **SC-002, FR-022**) for
`docs/render_keys.py`. It implements the four cases from tasks.md's T062 line verbatim: *"an unchanged source
re-renders today; a changed source re-renders all four formats; golden-bad: a twin whose source changed but
whose key was not updated is caught by the freshness gate; touched-but-identical file fixture shows mtime vs
content difference"*.

The premise, verified in Section B by grepping the real script's own text: the **already-existing**
`scripts/testing/sync_all_markdown_exports.sh` has an **mtime-only** freshness check
(`[ "$md" -nt "$html" ]`) with **no content hash anywhere**. So a file whose mtime moved but whose bytes did
not still re-renders — the wasteful BEFORE state T-C12's own "expected saving" hypothesis targets.

## Prerequisites

- `sh`, `python3`, the real exporter `scripts/testing/sync_all_markdown_exports.sh`, and whichever converters
  it invokes (`pandoc`, `weasyprint`, a `.docx` renderer).

## Usage examples

```bash
sh scripts/fastcycle/tests/test_render_keys_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held — explicit `if … exit 1; fi` then `exit 0`. |
| `1` | Any FAIL. |

The file's own commentary records the vocabulary it expects from the tool: a non-zero status for a caught
stale key, and *"C-001's exit-code table (a finding = exit 1)"*. So the tool-side requirement is C-001-conformant
here, which is the clean case — no local renumbering.

## Internal behaviour

The four cases, and what each one actually pins:

1. **Control needle — an unchanged source still re-renders TODAY.** The file is `touch`ed (mtime moved,
   content byte-identical, sha256-verified) and a **real** invocation of the existing exporter re-renders it.
   This measures the defect rather than assuming it, and Section B corroborates it by reading the exporter's
   own `[ "$md" -nt "$html" ]` out of its source.
2. **Golden — a genuinely changed source re-renders ALL THREE sibling formats** (`.html`, `.pdf`, `.docx`)
   through the same real exporter, completing the **§11.4.65 four-format set** alongside the `.md` source of
   truth. The header is explicit that this correct behaviour must be **PRESERVED, never weakened**, once T-C12
   lands (FR-022) — a render-key optimisation that stopped regenerating a format would trade a saved second for
   a stale document.
3. **Golden-bad — a twin whose source changed but whose key was not updated** is caught by the freshness gate.
4. **Touched-but-identical** shows the mtime-vs-content difference directly: same bytes, new mtime, and the
   correct answer differs from what an mtime-only check concludes.

## Edge cases

- **Converters absent.** A missing `weasyprint`/`pandoc` prevents the four-format assertion; the case 2
  requirement is all three siblings, so a partially-converting environment fails rather than passing on two
  formats.
- **`touch` vs content hash.** Case 4 is the discriminator: any implementation keyed on mtime cannot pass both
  case 1 and case 4.
- **Stale-key fixtures.** Cases 3/4 live in `rk_stale_key_caught/` and `rk_touched_identical/`, directories the
  file's own Sections C3/C4 only **read** (via `render_keys.py check`) and never render a twin into — which is
  why a concurrent edit there can only be external (see the sibling R5 guard).
- **Not covered.** Whether a render key survives a rename or a format reordering; and the exporter's own
  fidelity to its inputs (that is other suites' territory).

## Related scripts

- `docs/scripts/render_keys.md` — the tool this baseline predicates.
- `docs/scripts/test_render_keys_concurrent_edit_r5_regression.md` — Round 5 Minor finding 6, the
  snapshot-restore concurrency defect in this file's own `cleanup()`.
- `docs/scripts/render_keys_ref.md` — the reference key implementation.
- `scripts/testing/sync_all_markdown_exports.sh` — the mtime-only exporter measured in Section B (no
  companion guide exists for it).
