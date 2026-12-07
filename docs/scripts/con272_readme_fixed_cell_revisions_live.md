# con272_readme_fixed_cell_revisions_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T22:51:00Z |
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

The LIVE regression guard for CON-272. The README metadata table's `Fixed`
history cell recorded this document's revisions only up to R14, so R15 to R23
grew the document while staying invisible to a reader of the metadata table
(review F4 of the README-link pass). The acceptance criterion is the CONTENT OF
THAT ONE CELL, so this guard grades the deployed README bytes it is handed
(`--artifact`) and nothing else.

Layer (§11.4.226(1)): a process-doc Task, whose evidence floor is `source`, so a
source-class oracle is the class-matched layer. The guard claims nothing about
runtime behaviour — it proves the deployed README still discloses which revisions
changed it, and stops a cell that silently loses revisions from passing.

## Prerequisites

- `bash`, `python3` (3.9+). Nothing else: the guard is read-only and creates no
  temporary directory (§11.4.287).

## Usage examples

```bash
# the working-tree README (manual look, and the GREEN/control polarity)
bash scripts/custody/guards/con272_readme_fixed_cell_revisions_live.sh

# the pre-fix blob the custody sandbox materialises for the RED polarity
git show 'ff5f6e16^:README.md' > /tmp/pre_readme.md
bash scripts/custody/guards/con272_readme_fixed_cell_revisions_live.sh \
     --artifact /tmp/pre_readme.md        # FAIL L3/L4, "highest recorded: R14"

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-272
```

## Edge cases

- **Two `Fixed` rows exist.** The metadata table has a `Fixed` history cell and
  the doc-link table has a `Fixed` row naming last-modified/revision/links. The
  guard keys on the cell that opens with `initial creation (R1`, so it does not
  depend on which table comes first.
- **Revisions are listed out of order** (R11 precedes R9 in the current cell).
  The guard collects the set of `(Rnn` tokens and compares membership and the
  maximum, never the order.
- **Blind instrument.** `N1` requires three metadata cells to be visible; `L2`
  requires R14, which is present on BOTH polarities. A run whose failure came
  from an unreadable file therefore reports `N1`, not `L3`.
- **Exit 2** means the artifact is absent, unreadable or undecodable, or
  `python3` is missing — a PASS in that state would be a bluff.

## Internal behaviour

One `python3` read of the artifact. `N1`/`L0`/`L1`/`L2` are the needle set
(they hold on both polarities); `L3` (R15..R23 all recorded) and `L4` (highest
recorded revision ≥ R23) are the discriminating assertions, and both fail on
`ff5f6e16^:README.md` measured. Output is case ids plus a `VERDICT:` line with
no path or timing, so the harness's verdict signature is byte-identical across
its three iterations (§11.4.50).

## Related scripts

- `scripts/custody/record_custody_pairs.sh` — the harness that runs both
  polarities and writes the §11.4.115(F) verdict pair.
- `scripts/custody/custody_sweep.py` — Seam B, which re-checks the chain.
- Sibling documentation guards from the same batch:
  `con111_faq_item10_states_shipped_live.sh`,
  `con428_secscan_readme_red_note_live.sh`,
  `con078_carrier_immune_block_honest_live.sh`.
- §11.4.44 / §11.4.61(A) — the revision-header and rotation discipline whose
  metadata cell this guards.

## Last verified

2026-12-06 — RED on `ff5f6e16^:README.md` (`FAIL L3` + `FAIL L4`, exit 1),
control and GREEN on the working tree (`VERDICT: PASS`, exit 0); the pair was
recorded by the harness and the sweep counts the item `complete`.
