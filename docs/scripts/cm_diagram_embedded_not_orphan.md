# cm_diagram_embedded_not_orphan.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T01:15:46Z |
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
`CM-DIAGRAM-EMBEDDED-NOT-ORPHAN` for **§11.4.258** — every diagram is *incorporated at its point of use* into
the existing doc surface and reachable from the README, never an orphan gallery.

The gate reads a **consumer-owned diagram manifest** (DATA per §11.4.28 / §11.4.35 — this project-agnostic
constitution carries zero project literals) and asserts, for every declared diagram:

- **(a) EXISTS** — the diagram file genuinely exists, is non-empty, and is not marked incomplete (through the
  shared `lib_doc_manifest.sh` target check);
- **(b) EMBEDDED** — the diagram is referenced by a Markdown link or image target from at least one Markdown
  document that is itself **reachable, directly or transitively, from the project's `README.md`**.

A diagram file that exists but that no README-reachable document ever links to is an **ORPHAN** — sitting in a
gallery directory nobody's real documentation path visits — and FAILs.

**Honest boundary (§11.4.6).** This gate proves **reachability** (the diagram is genuinely wired into the
navigable doc graph), **not diagram accuracy or render-correctness**. §11.4.258's own text states the
diagram-accuracy oracle is a distinct, harder problem; this gate covers only the decidable
"embedded not orphan" sub-clause. It also only recognises **file-based** diagrams declared in the manifest — a
diagram embedded purely as an inline fenced code block inside a page, with no separate file, is outside this
gate's manifest-driven scope.

## Prerequisites
- `bash`, `grep`, `find`.
- `scripts/gates/lib_doc_manifest.sh` — the shared manifest/target checker. Absent → BLIND.
- A README at `--readme` (default `README.md`) and a manifest at `--manifest`
  (default `docs/diagrams/MANIFEST.tsv`).

## Usage examples
```bash
# the standard invocation, root = $CONSUMER_ROOT or "."
bash scripts/gates/cm_diagram_embedded_not_orphan.sh

# explicit project root
bash scripts/gates/cm_diagram_embedded_not_orphan.sh --root /path/to/project

# non-default manifest and README locations
bash scripts/gates/cm_diagram_embedded_not_orphan.sh --root . \
  --manifest docs/diagrams/MANIFEST.tsv --readme README.md
```
Flags: `--root <dir>`, `--manifest <path>`, `--readme <path>`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every declared diagram exists, is non-degenerate, and is embedded from a README-reachable document. |
| `1` | At least one diagram FAILed — missing, empty, marked incomplete, or an orphan. |
| `2` | **BLIND** — project root, `lib_doc_manifest.sh` or the README could not be read; **or** the reachability traversal hit its loop-safety bound. |

The second BLIND clause is the one to know about. The traversal has a visited-file bound (`MAX_VISITED`) to stay
loop-safe on a pathological doc tree. Hitting it is reported as **BLIND (2) with an explicit refusal**, never
silently truncated into a false FAIL — a partial graph would manufacture orphans out of documents it simply
never walked. So exit 2 can mean "your doc graph is too large/bushy for this traversal", and the fix is to raise
the bound deliberately, not to re-read exit 1 as "some diagrams are orphans".

**Changed 2026-12-05 (measured defect).** The bound used to be a hard-coded `500`, with a comment calling that
"well beyond any realistic project doc tree". That assumption became false for this repository: it now holds
1077 Markdown documents, so **every** run of this gate returned BLIND and the gate could not report a verdict on
the repository it ships in — a permanently blind gate is the same practical failure as no gate. The bound is now
`20000` (≈19x headroom) and overridable through the `CM_DIAGRAM_MAX_VISITED` environment variable (DATA per
§11.4.35). The visited-**set** remains the real cycle guard; the bound is only a belt against an unbounded walk.
A live run now walks 1163 files and reports.

## Edge cases
- **A diagram that exists but is nobody's link is the whole point.** File presence is not embedding; the gate
  requires a *link from a reachable document*.
- **Reachability is transitive.** README → guide → sub-page → diagram is fine. That mirrors §11.4.212's
  discipline applied to diagrams specifically.
- **Manifest scope only.** An inline Mermaid block inside a page is not a manifest entry and is not checked.
- **An absent manifest makes this gate vacuous, not red.** Measured 2026-12-05: `docs/diagrams/MANIFEST.tsv` did
  not exist, so the gate reported `declared=0 … PASS` — green while verifying nothing at all. The manifest now
  exists and declares all 15 diagram documents, so a live run reports `declared=15 fail=0`. If you add a diagram
  document, add its row; otherwise the new file is silently outside this check.
  (Rendering is the separate concern covered by `cm_mermaid_renders.sh`.)
- **A manifest entry marked incomplete** is a FAIL via the shared target check, before reachability is
  considered.
- **Honest scope (§11.4.6).** A PASS says the diagram is findable from the README. It says nothing about
  whether the diagram is *correct*, *current*, or renders on every platform — those are §11.4.258's accuracy
  oracle and the design-export wave's render checks (§11.4.222).

## Internal behaviour
Resolves root → `lib_doc_manifest.sh` → manifest → README, each behind its own BLIND guard. Builds the
README-reachable Markdown set by a bounded breadth-first walk over link targets (counting visited files against
`MAX_VISITED`; exceeding it emits the explicit BLIND refusal and exits 2). For each manifest row it then applies
the shared target check and searches the reachable set for a link or image reference. Findings print one line
each; the summary names every orphan. Read-only.

## Related scripts
- `scripts/gates/lib_doc_manifest.sh` — the shared manifest reader and target checker.
- `scripts/testing/doc_reachability_report.py` — the §11.4.212 document-reachability oracle this gate
  deliberately mirrors at diagram granularity.
- `scripts/gates/cm_diagram_embedded_not_orphan_mutation_test.sh` — the paired §1.1 mutation test; it plants an
  orphan diagram and proves the gate flips to exit 1.

## Last verified
2026-12-04 — condition, honest boundary, the loop-safety BLIND clause, flags and exit contract read from
`scripts/gates/cm_diagram_embedded_not_orphan.sh` (244 lines) in this worktree.
