# scripts/context/build_layers.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T10:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Generates the delivery layers of the context-efficiency plan (WP1) from `Constitution.md`: the L1 index `progressive/index.md` (one row per group: literal anchor ids, trigger words, no prose), the L2 cards `progressive/cards.json` (one verbatim canon excerpt per anchor, with the 16-hex sha256 of its rule file) and the derived `config/context/layer_limits.json`. It reuses `progressive/generate_split.py` (`parse`, `build`) for the catalog, the manifest and `progressive/rules/*.md`, and `scripts/anchors/anchor_lib.py` for the group of each anchor. The generated tree is a pure function of the canon plus `config/context/group_triggers.json`; nothing is hand-written. Nothing is switched: the carriers stay full.

## Prerequisites
`python3`; a checkout holding `Constitution.md`, `progressive/`, `scripts/anchors/anchor_lib.py` and `config/context/group_triggers.json`.

## Usage examples
```bash
nice -n 15 python3 scripts/context/build_layers.py --write
nice -n 15 python3 scripts/context/build_layers.py --check
nice -n 15 python3 -I scripts/context/build_layers.py --check --source Constitution.md --out progressive --config config/context
```

## Output and exit codes
Exit 0 ok; 1 drift, a missing card, a budget breach, a stale limits file, an unmapped group or a measured size over the ceiling; 2 canon or input unreadable (BLIND, never a pass).

## Edge cases
`--write` regenerates everything, deletes stale `rules/*.md` and seeds `group_triggers.json` into an empty `--config` directory; `--check` regenerates in memory, compares byte for byte and never writes. A card with no body takes the heading. A group with no trigger entry is a FAIL, not a default. The cards-form limit is the measured size + 10 %, never above 210,000 B; over the ceiling the tool fails (WP1 stops). A card is a heuristic excerpt, not a summary; comparing it with its rule is the reviewer's task.

## Internal behaviour
Parses with `generate_split.parse`, assigns groups with `anchor_lib.assign_group`, renders the L1 rows (ids without the section sign), selects the cards (the first sentence of at most 600 B, within a window of 8, that carries MUST, NEVER, FORBIDDEN, REQUIRED, MANDATORY or SHALL; headings, tables, quotes, narrative openers and sentences with an odd number of double quotes are skipped; a longer card is `long`, limit 2,000 B, a verbatim prefix), hashes each rule file and compares the sizes with the budgets (`L0_BUDGET=6144`, `L1_MAX=6144`, `CARD_TARGET=350`, `CARD_NORMAL_MAX=600`, `CARD_LONG_MAX=2000`). No canon hash is written into the index.

## Related scripts
[test_build_layers](test_build_layers.md), [test_build_layers_mutation](test_build_layers_mutation.md), [cm_context_layers](cm_context_layers.md), [session_usage](session_usage.md).

## Last verified
2026-12-25: `--check` reproducible and complete (326 progressive files, 322 cards); L1 4,792 B; cards.json 113,934 B; three `--write` runs give one hash (`docs/qa/ctx_wp1/green_run.txt`).

2026-12-25 (round 2): `--check` reproducible and complete (336 progressive files, 332 cards); L1 5,047 B; cards.json 141,863 B. Card text is chosen by `operative()` scoring with `bad_shape()` rejection, or taken from `config/context/card_overrides.json` (`{"cards":{"§id":{"spans":[verbatim...],"why":"...","see":["§id"]}}}`; spans joined by ` […] `; each span must be a verbatim substring of its rule file). Triggers in `config/context/group_triggers.json` are validated: at least 3 characters, not on the generic stoplist, grounded in the group's own anchors, no duplicates across groups.
