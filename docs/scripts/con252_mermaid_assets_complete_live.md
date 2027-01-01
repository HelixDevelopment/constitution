# con252_mermaid_assets_complete_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T00:00:00Z |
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

The LIVE regression guard for CON-252. Every mermaid block of the SPECKIT004 analysis document must have a non-degenerate rendered image; mmd-08 and mmd-09 were missing on main. The artifact is the image DIRECTORY `docs/optimization/.mermaid_assets`. CON-252 is a Bug (floor `runtime`), so it is declared in `record_custody_pairs.sh` as a runtime-only item whose directory subject is deployed and fingerprinted by the live target (`tree_fingerprint.py`). The guard itself reads the deployed document bytes through the docs-lane check (a doc/asset surface); it claims nothing about any other runtime behaviour.

## Prerequisites

- `bash`, `python3` (3.9+) and the repository checkout (resolved through `guard_paths.sh`, `$CUSTODY_GUARD_REPO` first).

## Usage examples

```bash
# the working-tree artifact (GREEN / control polarity)
bash scripts/custody/guards/con252_mermaid_assets_complete_live.sh

# the pre-fix artifact the custody sandbox materialises for the RED polarity
mkdir /tmp/pre && git archive '85d5e3a0f^' docs/optimization/.mermaid_assets | tar -x -C /tmp/pre
bash scripts/custody/guards/con252_mermaid_assets_complete_live.sh --artifact /tmp/pre/docs/optimization/.mermaid_assets   # FAIL one-image-per-block, images-non-degenerate

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-252 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-252 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- **Blind instrument.** A control needle (`N0`/`E0`) must see the item's assertions before a zero-failure result counts as a pass.
- **Exit 2** means the artifact, the repository or a prerequisite is unusable, never a pass.

## Internal behaviour

The artifact is handed to the repository's real docs-lane check (`docs/qa/docs_lane_2026_12_06/check.sh`) on a station by `scripts/custody/guards/lib/docs_lane_item.sh`, and only that item's assertion lines are read, with an identity needle, an instrument-count needle and a repeatability check. Output carries case ids and a `VERDICT:` line with no path or timing, so the harness's three GREEN iterations are verdict-identical (§11.4.50).

## Related scripts

- `scripts/custody/record_custody_pairs.sh` — runs both polarities and writes the §11.4.115(F) pair.
- `scripts/custody/custody_sweep.py` — Seam B, which re-checks the chain.
- `docs/qa/docs_lane_2026_12_06/check.sh` — the assertions the docs-lane guards grade (CON-008, CON-252, CON-271, CON-399).

## Last verified

2027-01-01 — RED on the asset directory at `85d5e3a0f^` (7 images for 9 blocks: `FAIL con252-one-image-per-block`, `FAIL con252-images-non-degenerate`, exit 1) and GREEN on the working tree (exit 0), observed by hand, and (after the directory-subject extension) through `record_custody_pairs.sh --check --item CON-252` in runtime class: RED exit 1, control exit 0, GREEN exit 0 x3 on distinct on-target tree fingerprints.
