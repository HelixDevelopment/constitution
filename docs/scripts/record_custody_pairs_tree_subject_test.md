# record_custody_pairs_tree_subject_test.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T18:00:00Z (revision 3: W1..W10, X0b, X9 and mutants WM1 WM3 WM4 WM5 WM6 WM7 RM2 added, PR 208 round 3); 2027-01-01T16:11:27Z (revision 2: X4..X8 and mutants XM4, XM5, RM1 added); 2027-01-01T15:19:41Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The end-to-end LIVE test that the custody recorder can observe an item whose subject is a DIRECTORY (CON-252). It runs the real recorder (`--check` only), the real probe, a real target process, the real CON-252 guard and real git history. X0 first runs the UNEXTENDED target (the tree at `b6a9252b9`) and must fail; X1..X3 then prove the extended target deploys both trees, reports fingerprints equal to an independent computation, and that the guard fails on the pre-fix 7 images and passes on the current 9. Round 3 adds the WRITE-containment cases W1..W10 (a planted symlink or hard link at `<artifact>.incoming`, inside a `--mirror` destination or at `target.identity`; a sibling `root-evil` next to `root`; an unreadable source sub-directory; the install paths `.`, `..` and empty), X0b (the round-1 head `15043abba` must be UNSAFE in W1 W2 W3 W4 W4b W5), X9 (a working-tree subject the recorder cannot fingerprint refuses the pair) and seven more mutants; every mutant anchor must occur exactly once or the suite exits 2. Three target mutants (XM1 name-list fingerprint, XM2 working tree deployed for the pre-fix phase, XM3 deployed directory never swapped in) must each be killed.

## Prerequisites

- `bash`, `python3`, `git`, `tar`; a checkout whose history holds `85d5e3a0f` and `b6a9252b9` (a shallow clone is refused with exit 2).

## Usage examples

```bash
bash scripts/custody/record_custody_pairs_tree_subject_test.sh
```

## Edge cases

- Writes nothing to `docs/custody.db`, `config/custody_ratchet.tsv` or the tracker: the recorder is run with `--check`.
- The target process and its deployment root live in a mktemp station; the test stops the target and removes the station on exit.
- Takes a few minutes on a busy host (each mutant runs every W case).

## Internal behaviour

Each scenario has a private item table and deployment root (`CUSTODY_LIVE_DATA`) and may name a mutated target copy (`CUSTODY_LIVE_TARGET_PY`, a test seam of `live_artifact_probe.sh`).

## Related scripts

- `record_custody_pairs.sh`, `probes/live_artifact_probe.sh`, `probes/live_artifact_target.py`, `tree_fingerprint.py`.
- `guards/con252_mermaid_assets_complete_live.sh` — the guard the scenario runs.

## Last verified

2027-01-01 — X0 RED reproduced; X1..X3 PASS; XM1..XM3 KILLED. PR 208 round 1 adds X4 (a symlinked parent inside the deployment root cannot redirect deletes outside it), X5 (a git tree holding a symlink blob is refused), X6 (the recorder's directory fingerprint, printed as `subject_fp=` on the `--check` line, equals an independent computation), X7 (a FIFO is refused), X8 (no `.incoming` left after a refused deploy) and the mutants XM4 (containment check removed), XM5 (git mode check dropped) and RM1 (recorder directory fingerprint constant); 15 checks and 6 of 6 mutants. Round 3: W1..W10, X0b and X9 PASS; 13 of 13 mutants killed (see the run log in the PR body).
