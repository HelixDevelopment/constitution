# cm_no_nested_markdown_fence_leak.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The defect](#the-defect)
  - [Why the gate exists](#why-the-gate-exists)
  - [Provenance of the detection logic](#provenance-of-the-detection-logic)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-NO-NESTED-MARKDOWN-FENCE-LEAK` (HXC-159 T-P9.03 F-19) — the permanent **§11.4.135 regression guard** for a
fence defect that had been *"finally fixed"* four separate times with no standing guard between fixes.

### The defect
§11.4.168 requires every exported document (HTML/PDF) to be independently validated for content, textual and
full-visual fidelity — **no raw diagram source leaking into the exported body as plain text**. A
nested-Markdown-fence defect is an inner fenced block (e.g. ` ```mermaid `) opened **inside an outer fence of the
same character** whose run-length is **≤ the inner one**. The outer fence's own closer then fires prematurely,
and everything between the inner opener and that closer renders as literal prose in the exported artifact.

### Why the gate exists
This class was fixed four times across Phase B3 / T-P8.01 / T-P8.04 / the F-10 regeneration pass
(`specs/001-helixskills-incorporation/tasks.md` F-19) with **no standing regression guard** between fixes — the
detector lived only as one-off scripts under `docs/qa/.../captures/`, in no `scripts/gates/` location and in no
pre-build sweep. This gate closes that gap: it is the auditor, wired in, permanent, and self-validated
(§11.4.107(10)).

### Provenance of the detection logic
The logic is **not reinvented here.** It is the promoted, merged form of two independently-authored,
control-needle-validated review instruments (round-1 `fence_audit.py` + round-3 `fence_scan2.py`, both agreeing
**0 hits / 0 misses** across the same 18-file corpus per §11.4.273). See `lib/nested_fence_detector.py`'s own
header for the full provenance and the CommonMark state machine this gate asserts.

## Prerequisites
- `bash`, `python3`, and `scripts/gates/lib/nested_fence_detector.py`.
- A corpus: either the default set resolved relative to `--root` (three levels above the script), or explicit
  `*.md` file arguments.

## Usage examples
```bash
# audit the default corpus, rooted at the repo
bash scripts/gates/cm_no_nested_markdown_fence_leak.sh --root /path/to/repo

# audit specific files only
bash scripts/gates/cm_no_nested_markdown_fence_leak.sh docs/guides/a.md docs/manuals/b.md

# findings only
bash scripts/gates/cm_no_nested_markdown_fence_leak.sh --root . --quiet
```
Flags: `--root <dir>`, `--quiet`, `--tracked-exports`, `-h|--help`, plus optional positional `*.md` files. `--tracked-exports` scans this repository's exported documents (git-tracked `*.md` with a tracked `.html` or `.pdf` twin; root defaults to the repository holding the script; an empty corpus or unreadable root is exit 2). It is the mode the §11.4.32 sweep row uses. The single-word directives `timeline`, `pie`, `gantt` and `mindmap` count as a leaked directive only in their own shapes, never as the first word of a sentence. An unknown `-`-prefixed
argument exits 2.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | No nested-fence leak found in the audited corpus. |
| `1` | At least one leak found — the offending file and line are printed. |
| `2` | **BLIND / environment error** — unknown argument, a file could not be read, or the detector could not run. |

There is no SKIP and no PASS-by-absence. The BLIND branches exist because a corpus that cannot be read must never
be summarised as "zero leaks": the detector's whole premise (per §11.4.273) is that an instrument which cannot
see and a document which is clean return the same quiet zero, and only a control needle distinguishes them. The
detector library carries that needle; if it cannot run, the gate exits 2 rather than reporting cleanliness.

## Edge cases
- **Fence run-length is the mechanism.** A ` ``` ` inside a ` ```` ` (four-backtick) fence is legal and must not
  false-positive; a ` ```` ` inside a ` ``` ` is the leak. The detector implements CommonMark's rule rather than
  counting characters naively.
- **Corpus scope is declared, not "the whole tree".** The default file set is the export-relevant documents; a
  PASS says nothing about files outside it.
- **Explicit file arguments bypass the default corpus** — that is how you check a newly written page before it is
  added to the exported set.
- **This is a content-fidelity guard, not a renderer.** It proves the *source* contains no premature-closing
  fence; it does not open the produced HTML/PDF. The exported-artifact half is §11.4.168's own independent
  validation.
- **Honest scope (§11.4.6).** A PASS proves no nested-fence leak in the audited markdown. It does not prove the
  export renders correctly for other reasons (tables, RTL text, missing images) — those belong to the
  artifact-opening checks of §11.4.168 / §11.4.38.

## Internal behaviour
Parses `--root` / `--quiet` and any positional files (exit 2 on an unknown flag), resolves the corpus, then
delegates the scan to `lib/nested_fence_detector.py`, which runs the CommonMark fence state machine over each
document and reports every inner fence whose run-length is ≥ its enclosing fence's. Any unreadable file or a
detector that cannot run exits 2. Findings print as file:line; the exit is 1 if any were found, else 0.

## Related scripts
- `scripts/gates/lib/nested_fence_detector.py` — the promoted merged detector and its CommonMark state machine.
- `scripts/gates/cm_no_nested_markdown_fence_leak_mutation_test.sh` — the paired §1.1 mutation test; it plants a
  nested fence and proves the gate flips to exit 1.
- `scripts/gates/cm_diagram_embedded_not_orphan.sh` — the §11.4.258 diagram-reachability sibling.

## Last verified
2026-12-04 — the defect definition, provenance, the 0/0 dual-instrument agreement, flags and exit contract read
from `scripts/gates/cm_no_nested_markdown_fence_leak.sh` (198 lines) in this worktree.
