# governance_subset.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-25T22:00:00Z |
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

`governance_subset.py` selects, **mechanically from an item's classification**, the minimal set of
governance anchors that item actually binds, renders only that set as the agent's governance context,
measures the bytes/tokens loaded, and can re-derive a recorded selection to detect drift.

The motivating measurement: a Claude Code agent loading the whole governance chain loads ~1.18 MB (~296k
estimated tokens), which blocks cheap-tier dispatch outright — a `haiku` dispatch was refused at ~421k
tokens. Selecting per item is what makes the light tiers reachable at all.

Subcommands: `select`, `render`, `measure`.

Contract: `contracts/governance-subset-selector.md` (GS-001 leaves two gaps the tool must fill);
guard `tests/test_governance_subset_red.sh` (T104). Plan task T-E01.

## Prerequisites

- `python3`, a rule table (`--config`), and `constitution_index.yaml` for `render`.
- An item identity — normally resolved through `docs/workable_items.db`; `--item-record` and `--diff` are the
  documented overrides.

## Usage examples

```bash
python3 scripts/fastcycle/context/governance_subset.py select \
  --config rules.json --item ATM-277 --out selection.json

# bounded fallback (WP3): when the item record is missing or unreliable, take the core ids plus the ids of every
# action class (config/context/action_classes.json) instead of the whole corpus; default stays --fallback superset
python3 scripts/fastcycle/context/governance_subset.py select \
  --config rules.json --item ATM-277 --out selection.json \
  --fallback bounded --action-classes config/context/action_classes.json

python3 scripts/fastcycle/context/governance_subset.py render \
  --selection selection.json --index constitution_index.yaml --out subset.md

python3 scripts/fastcycle/context/governance_subset.py measure \
  --selection selection.json --usage transcript-usage.json --out measure.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | A selection / render / measurement was produced. |
| `1` | A finding — a drift detected on re-derivation. |
| `2` | Usage error: missing or unparseable `--config`, bad selection shape, unresolvable rule table. |
| `4` | `BLIND` — the index or the item record could not be resolved, so no honest subset exists. |

`4` at the call site is a **refusal to guess**: with no resolvable index there is no defensible subset, and a
narrowed subset would silently under-bind the item — the agent would run without anchors it is actually
governed by, and nothing in the output would say so.

## Internal behaviour

- **Selection is driven by the classification, not by the file layout.** The rule table maps an item's
  class/attributes to anchor ids, so two items of the same class get the same subset even if they touch
  different files. `--path-class-map` exists because a path can imply a class when the item record is silent.
- **`measure` compares loaded bytes/tokens against `--bound-tok`**, which is how "the subset actually reduced
  the context" is proven rather than assumed. A selection that renders small but is loaded alongside the full
  chain has saved nothing.
- **Re-derivation is the drift check.** Rendering the same selection against a newer index, and diffing,
  catches an anchor that moved or was re-titled — the selection is a snapshot of anchor ids, and an index
  whose anchors changed invalidates it.
- **The rendered subset carries only the selected anchors**, so a reader can see the boundary of what the
  agent was told. Anything outside it is uncontracted context.

## Edge cases

- **An item whose class maps to an empty rule set** yields an empty subset with exit `0` — that is a
  legitimate answer for a documentation-only item, and it should be checked against the rule table rather
  than assumed to be a bug.
- **`--item` absent and `--item-record` absent** — the tool cannot classify; that is `4`, not "select
  everything".
- **A `--diff` spanning a class change** produces the union of both sides' anchors; the union is not the
  intersection, and it is deliberately the larger set.
- **`--bound-tok` unset** — no bound is enforced and `measure` only reports actuals.

## Related scripts

- `anchor_citations.py` — the other index consumer; also `BLIND` on an unresolvable index.
- `tier_route.py` — the tier decision that this tool's token measurement makes possible.
- `scripts/fastcycle/docs/render_keys.py` — the key half of doc-freshness, a different meaning of "drift".
