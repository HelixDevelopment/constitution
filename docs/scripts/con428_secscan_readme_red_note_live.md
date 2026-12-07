# con428_secscan_readme_red_note_live.sh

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

The LIVE regression guard for CON-428. The CON-423 evidence README said the RED
run "passed 4/16" while the GREEN suite has 17 cases, and never said which case
set either run executed — so a reader could not tell that the two counts are not
a like-for-like comparison (review F4). The item's acceptance criterion is the
note's wording, so this guard grades the deployed README bytes it is handed.

Layer (§11.4.226(1)): a process-doc Task, floor `source`. The guard does NOT
guard the deadlock fix (that is CON-423's own item); it guards the CLARITY of the
note that reports it, which is exactly what CON-428 closed.

## Prerequisites

- `bash`, `python3` (3.9+). Read-only; no temporary directory (§11.4.287).

## Usage examples

```bash
# the working-tree note (manual look, and the GREEN/control polarity)
bash scripts/custody/guards/con428_secscan_readme_red_note_live.sh

# the pre-fix blob the custody sandbox materialises for the RED polarity
git show 'ff5f6e16^:docs/qa/secscan_deadlock_2026_11_16/README.md' > /tmp/pre_sec.md
bash scripts/custody/guards/con428_secscan_readme_red_note_live.sh \
     --artifact /tmp/pre_sec.md   # FAIL L1b/L2/L3/L4

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-428
```

## Edge cases

- **"16 cases" is NOT discriminating on its own.** The pre-fix note already says
  the first GREEN run had 16 cases, so `L1a` is explicitly labelled an
  accept-direction needle, not a discriminator, and `L1b` is the assertion that
  actually ties a case count to the RED run ("when the RED ran, 16 cases", or a
  RED row naming `**16**`). This distinction was measured, not assumed: an
  earlier revision of this guard treated "16 cases" as discriminating and it
  passed both polarities.
- **`17/17` is not a case count.** It is a pass ratio; `L2` requires the count
  phrasing (`17 of 17 cases`).
- **Whitespace and line wrapping** are normalised before matching, so a wrapped
  table cell does not change a verdict.
- **Exit 2** when the artifact is unusable, or `python3` is missing.

## Internal behaviour

One `python3` read, flattened with `" ".join(text.split())` so a fact split
across lines is still one string. `N1` (the per-file table names
`red_deadlock_test_on_prefix.txt`) and `L1a` are the needles; `L1b`, `L2`, `L3`
and `L4` are discriminating. Output is case ids plus a `VERDICT:` line only, so
the verdict signature is deterministic across the harness's three iterations
(§11.4.50).

## Related scripts

- `scripts/custody/record_custody_pairs.sh` — the harness that runs both
  polarities and writes the verdict pair.
- `docs/qa/secscan_deadlock_2026_11_16/README.md` — the subject.
- Sibling documentation guards from the same batch:
  `con272_readme_fixed_cell_revisions_live.sh`,
  `con111_faq_item10_states_shipped_live.sh`,
  `con078_carrier_immune_block_honest_live.sh`.
- §11.4.292(E) — the RED/GREEN pair discipline the guarded note documents.

## Last verified

2026-12-06 — RED on `ff5f6e16^:…/README.md` (`FAIL L1b`, `FAIL L2`, `FAIL L3`,
`FAIL L4`, exit 1), control and GREEN on the working tree (`VERDICT: PASS`, exit
0); the pair was recorded and the sweep counts the item `complete`.
