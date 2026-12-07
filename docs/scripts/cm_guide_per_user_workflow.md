# cm_guide_per_user_workflow.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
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
`CM-GUIDE-PER-USER-WORKFLOW` for **§11.4.257(b)** — every workflow / service / product ships a complete,
operator-usable user guide.

The gate reads a **consumer-owned guide manifest** (DATA per §11.4.28 / §11.4.35 — this project-agnostic
constitution carries **zero** project literals) and asserts, for every declared workflow, that its guide file
genuinely **exists**, is **non-empty**, and is **not explicitly marked incomplete** — via the shared
`lib_doc_manifest.sh` target check, giving the same `MISSING` / `EMPTY` / `INCOMPLETE` / `OK` vocabulary as the
manual and FAQ gates.

**Honest boundary (§11.4.6).** This gate mandates **existence**, not semantic correctness. §11.4.257 states
that boundary explicitly ("mandates existence + sync + reachability, not doc semantic-correctness"). Whether the
guide actually helps a reader is §11.4.99 / §11.4.194 / §11.4.238 review territory.

## Prerequisites
- `bash`, `grep`.
- `scripts/gates/lib_doc_manifest.sh`. Absent → BLIND.
- A manifest at `--manifest` (default `docs/guides/MANIFEST.tsv`): TSV, `#` comments and blank lines ignored,
  each data row `<workflow_id><TAB><guide_path relative to --root>`.

## Usage examples
```bash
# the standard invocation, root = $CONSUMER_ROOT or "."
bash scripts/gates/cm_guide_per_user_workflow.sh

# explicit project root
bash scripts/gates/cm_guide_per_user_workflow.sh --root /path/to/project

# a non-default guide manifest
bash scripts/gates/cm_guide_per_user_workflow.sh --root . --manifest docs/guides/MANIFEST.tsv
```
Flags: `--root <dir>`, `--manifest <path>`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every declared workflow's guide exists, is non-empty and is not marked incomplete. |
| `1` | At least one workflow's guide is `MISSING`, `EMPTY` or `INCOMPLETE`. |
| `2` | **BLIND** — the project root or `lib_doc_manifest.sh` could not be read. |

BLIND is not FAIL: **exit 2 means the gate never reached the comparison** (usually the shared manifest library
is missing from the checkout), so no workflow has been judged. **Exit 1 names the specific workflow ids and
resolved paths** — that is your remediation list.

## Edge cases
- **Zero declared rows (or no manifest file) PASSES vacuously** — and this is deliberate, not a loophole. The
  gate's own header states the §11.4.257 honest boundary: *a project owes nothing for a capability it has not
  affirmatively declared*. If you want coverage to mean something, declare the workflows; a vacuous PASS is the
  signal that the manifest is empty, not that the documentation is complete.
- **`INCOMPLETE` is an explicit marker**, not a length heuristic — a short but finished guide passes; a long
  guide carrying the incomplete marker fails.
- **Paths are relative to `--root`** unless absolute.
- **This is the guide leg only.** The manual and FAQ legs are separate gates; §11.4.257's trio is not satisfied
  by one of three.

## Internal behaviour
Resolves `root` (BLIND 2), locates `lib_doc_manifest.sh` (BLIND 2), reads the manifest rows, and applies the
shared target check to each. Per workflow it prints an `OK` / `MISSING` / `EMPTY` / `INCOMPLETE` line; the final
banner names every offending `workflow_id` with its resolved path. Read-only.

## Related scripts
- `scripts/gates/lib_doc_manifest.sh` — the shared manifest reader / target checker.
- `scripts/gates/cm_guide_per_user_workflow_mutation_test.sh` — the paired §1.1 mutation test; it removes a
  guide and marks another incomplete, and proves the gate flips to exit 1.
- `scripts/gates/cm_faq_from_real_questions.sh` and `scripts/gates/cm_user_manual_per_component.sh` — the other
  two legs of the §11.4.257 trio.

## Last verified
2026-12-04 — condition, vacuous-PASS rationale, manifest format, flags and exit contract read from
`scripts/gates/cm_guide_per_user_workflow.sh` (107 lines) in this worktree.
