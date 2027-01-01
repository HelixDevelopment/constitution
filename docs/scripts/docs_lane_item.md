# docs_lane_item.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T16:11:27Z (revision 2: wrapper list corrected to what exists in this tree); 2027-01-01T15:19:41Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Related scripts](#related-scripts)

## Overview

`scripts/custody/guards/lib/docs_lane_item.sh` is the one implementation behind the docs-lane custody guards (CON-252 in this tree; CON-008, CON-271 and CON-399 are planned users, their wrappers are not here). It stages the artifact under test, runs `docs/qa/docs_lane_2026_12_06/check.sh --root <station>` twice and reads only the item's assertion lines, with an identity needle (`E0`), an instrument-count needle (`N0`: exactly the expected number of assertion lines) and a repeatability check (`N2`). The four wrappers differ in data only (§11.4.251).

## Usage examples

```bash
. scripts/custody/guards/lib/docs_lane_item.sh
docs_lane_item_run CON-008 docs/scripts/cm_killpg_pgid_guard.md con008- 2 "$PWD/docs/scripts/cm_killpg_pgid_guard.md" "$PWD"
```

## Related scripts

- `scripts/custody/guards/con252_mermaid_assets_complete_live.sh` — the only wrapper present in this tree. The CON-008, CON-271 and CON-399 wrappers are named in the example and in the Overview as intended users of this library; they are not in this tree (they arrive with their own changes).
- `docs/qa/docs_lane_2026_12_06/check.sh` — the graded assertions.
