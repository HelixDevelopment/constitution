# scripts/context/build_layers.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T21:00:00Z |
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
Generates the delivery layers of the context-efficiency plan (WP1) from `Constitution.md`: the L1 index `progressive/index.md` (one row per group: literal anchor ids, trigger words, no prose), the L2 cards `progressive/cards.json` (one verbatim canon excerpt per anchor, with the 16-hex sha256 of its rule file) and the derived `config/context/layer_limits.json`. It reuses `progressive/generate_split.py` (`parse`, `build`) for the catalog, the manifest and `progressive/rules/*.md`, and `scripts/anchors/anchor_lib.py` for the group of each anchor. The generated tree is a pure function of the canon plus `config/context/group_triggers.json`; nothing is hand-written. WP2 adds the L0 core `progressive/core.md`, generated from `config/context/core_anchors.json` (the always-on rules, the router status check, the pointers) and the cards of the anchors it names; it holds only rules and pointers, no date, host path or project-specific path, within L0 6,144 B and core form (L0 + L1) 12,288 B. Nothing is switched: the carriers stay full.

## Prerequisites
`python3`; a checkout holding `Constitution.md`, `progressive/`, `scripts/anchors/anchor_lib.py` and `config/context/group_triggers.json` and `config/context/core_anchors.json`.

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

2026-12-25 (round 2): `--check` reproducible and complete (336 progressive files, 332 cards); L1 5,047 B; cards.json 141,863 B.

2026-12-25 (round 3, review R2): 64 hand-reviewed overrides; cards.json 151,221 B, cards form 162,412 B (limit 178,654 B, ceiling 210,000 B). An override now also carries `reviewed_sha` (first 16 hex of the sha256 of the rule file it was reviewed against; the build fails when the rule changed, so a changed rule forces a re-review) and, with `see`, the card ends with `[governed by §id: where this card and that anchor differ, that anchor governs]` so the pointer has a defined meaning. `bad_shape()` normalises whitespace first and refuses an odd backtick count and a label-only text; hand-reviewed cards get the same two checks, and `--check` applies them to the committed files. A bold label alone is still expanded with the sentence after it. `see` pointers are held to an allow-list in the test (T21): card to the anchor that supersedes it, no cycles. Card text is chosen by `operative()` scoring with `bad_shape()` rejection, or taken from `config/context/card_overrides.json` (`{"cards":{"§id":{"spans":[verbatim...],"why":"...","see":["§id"]}}}`; spans joined by ` […] `; each span must be a verbatim substring of its rule file). Triggers in `config/context/group_triggers.json` are validated: at least 3 characters, not on the generic stoplist, grounded in the group's own anchors, no duplicates across groups.

2026-12-25 (WP2): `core.md` is generated and checked with the other layers; core data is validated (rules non-empty and unique, status check and pointers non-empty, no date or host path in any string); a core rule uses its card text, or `spans` (verbatim substrings of its rule file) bound to a `reviewed_sha` of that file, so a changed rule forces a re-review. L0 4,973 B (limit 6,144 B); core form 10,020 B (limit 12,288 B). `layer_limits.json` now records `l0_bytes`, `core_form_bytes` and `core_form_limit_bytes`. A missing `core_anchors.json` is exit 2. The footprint gate `CM-CONTEXT-FOOTPRINT-BUDGET` ([footprint](footprint.md)) measures all of it.
