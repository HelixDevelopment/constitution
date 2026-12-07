# tower_detector_run.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:27:00Z |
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

`tower_detector_run.py` is a **git-history "patch-tower" detector**: it flags any symbol with **3 or more
branch-adding commits under one work item in a cycle**, and thereby mechanically triggers §11.4.250 before the
third patch round.

§11.4.250 says that when N heuristic layers stack over one primitive defect, the primitive is broken. This tool
detects the *history signature* of that pattern — patch, patch, patch on the same symbol within one item —
rather than waiting for a human to notice. It was written after three tracked stories each accumulated their own
tower.

Motivation: `docs/research/fast_dev_cycles_acceleration_2026-10/FINDINGS.md` §6 (research-derived shortlist item
4).

## Prerequisites

- `python3` and a real git history. Symbol boundaries come from git's own function-context heuristic.

## Usage examples

```bash
python3 scripts/fastcycle/review/lib/tower_detector_run.py \
  --repo . --item ATM-277 --out towers.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Ran cleanly, zero symbols flagged. |
| `1` | Ran cleanly, **at least one symbol flagged** — an advisory non-zero, consistent with the house convention (`review/precheck_pack.sh`'s "1 if any check FAILs"). |
| `2` | Usage/argument error. |
| `3` | Git/repository resolution error: not a git repo, a bad revision, an unresolvable `--range`. |

Two rows worth reading twice. **An `--item` matching zero commits exits `0` with an empty finding list**, not
`3` — `3` is reserved for genuine git-command failures. And whether `1` blocks anything is **the caller's
decision**; §11.4.269 forbids this tool itself from being wired as a gate, which does not forbid a human script
from reading its exit code.

## Internal behaviour

- **"Branch-adding" is the discriminator, not "commit count".** Three commits that replace each other in a
  straight line are not a tower; three that keep adding new conditionals around the same symbol are.
- **Symbol attribution relies on git's own function-context heuristic**, which is a regex-based guess for most
  languages. The tool says so explicitly: it "can and does" misattribute in unusual formats, so a flag is a lead
  to inspect, not a verdict.
- Findings are per symbol per item, which is what makes the threshold "3 commits under ONE item" expressible.

## Edge cases

- **A repository with squashed history** cannot show a tower at all — every item is one commit, so the detector
  is silent by construction rather than by absence of the defect.
- **A merge-heavy range** attributes commits to symbols through merges, which can inflate counts.
- **`--item` with no matching commits** is `0`/empty, deliberately distinguishable from a git failure (`3`).
- **A symbol renamed mid-cycle** splits its history and can hide a tower.

## Related scripts

- `scripts/fastcycle/review/slicer.py` — the review-side batching that consumes similar per-change structure.
- `scripts/fastcycle/closure/churn_rank.py` — age/churn ranking; this tool asks a sharper question about a
  narrower window.
- `scripts/fastcycle/review/precheck_pack.sh` — the house `1 = a check failed` convention this exit code follows.
