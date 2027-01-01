# docs_lane_item.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Related scripts](#related-scripts)

## Overview

`scripts/custody/guards/lib/docs_lane_item.sh` is the one implementation behind the docs-lane custody guards of CON-008, CON-252, CON-271 and CON-399. It stages the artifact under test, runs `docs/qa/docs_lane_2026_12_06/check.sh --root <station>` twice and reads only the item's assertion lines, with an identity needle (`E0`), an instrument-count needle (`N0`: exactly the expected number of assertion lines) and a repeatability check (`N2`). The four wrappers differ in data only (§11.4.251).

## Usage examples

```bash
. scripts/custody/guards/lib/docs_lane_item.sh
docs_lane_item_run CON-008 docs/scripts/cm_killpg_pgid_guard.md con008- 2 "$PWD/docs/scripts/cm_killpg_pgid_guard.md" "$PWD"
```

## Related scripts

- `scripts/custody/guards/con008_killpg_unrecorded_gitlink_limit_live.sh`, `con252_mermaid_assets_complete_live.sh`, `con271_roadmap_item_token_rule_live.sh`, `con399_restore_plan_decision_recorded_live.sh` — the wrappers.
- `docs/qa/docs_lane_2026_12_06/check.sh` — the graded assertions.
