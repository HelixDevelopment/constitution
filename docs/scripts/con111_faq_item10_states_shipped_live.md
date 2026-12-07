# con111_faq_item10_states_shipped_live.sh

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

The LIVE regression guard for CON-111. The extensions FAQ's item 10 answered
"Planned (design plan), not landed: UNCONFIRMED" about the `/constitution` slash
command while `scripts/constitution_cmd/` already shipped the dispatcher and the
subcommand list it generates (ownership wave 2 follow-up, review round 4). The
item's acceptance criterion is the ANSWER: item 10 must state what ships and
point at the dispatcher and its tests.

Layer (§11.4.226(1)): a process-doc Task, floor `source`. The guard grades the
deployed FAQ bytes it is handed (`--artifact`) and claims nothing about runtime
behaviour. It deliberately does NOT require the doc to overclaim: item 10's
honest residue ("the per-agent plugin/installer wiring stays UNCONFIRMED")
remains legal (§11.4.6) — only the claim that the COMMAND is not landed is the
defect.

## Prerequisites

- `bash`, `python3` (3.9+). Read-only; no temporary directory (§11.4.287).

## Usage examples

```bash
# the working-tree FAQ (manual look, and the GREEN/control polarity)
bash scripts/custody/guards/con111_faq_item10_states_shipped_live.sh

# the pre-fix blob the custody sandbox materialises for the RED polarity
git show 'ff5f6e16^:docs/faq/extensions_faq.md' > /tmp/pre_faq.md
bash scripts/custody/guards/con111_faq_item10_states_shipped_live.sh \
     --artifact /tmp/pre_faq.md   # FAIL L2/L3/L4

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-111

# a consumer pointing the same guard at a differently-named pointer
bash scripts/custody/guards/con111_faq_item10_states_shipped_live.sh \
     --dispatcher scripts/other/dispatcher.sh --tests tests/other
```

## Edge cases

- **Item markers.** The FAQ marks each question as a bold numbered token at the
  start of a line (`**10. …**`, `**12b. …**`). The guard splits on those markers,
  not on blank lines, so a multi-paragraph answer stays whole.
- **Blind splitter.** `N1` requires item 12b's body to carry the known phrase
  "review round 3". If the splitter cannot reach bodies, the run reports `N1` and
  nothing else — a zero is never read as an absence (§11.4.273).
- **Exit code 2** when the artifact is unusable, or when item 10 is absent
  entirely (the guard prints `VERDICT: FAIL` and exits 1 for a missing item 10
  after the needle passed).

## Internal behaviour

One `python3` read; sections are keyed by their marker so a duplicate number
keeps its first occurrence. `N1`/`L1` are the needles. `L2` (no "not landed" /
"planned (design plan)" phrasing), `L3` (dispatcher named) and `L4` (tests
named) are discriminating and all three fail on `ff5f6e16^`. Output is case ids
plus a `VERDICT:` line only, so the verdict signature is deterministic across
the harness's three GREEN iterations (§11.4.50).

## Related scripts

- `scripts/custody/record_custody_pairs.sh` — the harness that runs both
  polarities and writes the verdict pair.
- `scripts/constitution_cmd/constitution_cmd.sh` and `tests/constitution_cmd/` —
  the artifacts the answer must name (the item's declared acceptance).
- Sibling documentation guards from the same batch:
  `con272_readme_fixed_cell_revisions_live.sh`,
  `con428_secscan_readme_red_note_live.sh`,
  `con078_carrier_immune_block_honest_live.sh`.

## Last verified

2026-12-06 — RED on `ff5f6e16^:docs/faq/extensions_faq.md`
(`FAIL L2`, `FAIL L3`, `FAIL L4`, exit 1), control and GREEN on the working tree
(`VERDICT: PASS`, exit 0); the pair was recorded and the sweep counts the item
`complete`.
