# custody_sweep.py

**Revision:** 1
**Last modified:** 2026-12-05T07:11:00Z

## Overview

`custody_sweep.py` enforces **status custody**: a workable item's status may not move to a done/ready value
without the evidence chain behind it — a registry row keyed by the item's exact id, an executable registered
guard, a RED/GREEN verdict pair, and class-matched evidence. It offers `propose` (build a proposal from an
inventory) and `verify-proposal` (check a proposal against that chain).

It exists because a measured 173 of 182 done-claiming items had no registered regression guard, and an operator
sampling six of them found six broken. The sweep is the mechanical form of that question.

§11.4.146(D3); probe order matters and is documented in the tool (see below).

## Prerequisites

- `python3`, a git checkout (or `--repo-root`), and an `--inventory` document listing items and statuses.

## Usage examples

```bash
python3 scripts/fastcycle/orchestration/custody_sweep.py propose \
  --inventory inventory.json --repo-root . --out proposal.json
python3 scripts/fastcycle/orchestration/custody_sweep.py verify-proposal \
  --proposal proposal.json --repo-root . --out verify.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Success / `ALLOWED` — the chain is intact. |
| `1` | A finding: `REFUSED`, or a disagreement between a supplied `expected_verdict` and the independently computed verdict. |
| `2` | Usage / configuration error: bad args, unreadable or invalid JSON — **including a missing or unparseable `propose --inventory` document and a missing or unparseable `verify-proposal --proposal` document**. |

**Check order is part of the contract, and the docstring records a corrected claim about it:** for `propose`
the repo root is resolved **first**, so outside a git checkout with no `--repo-root` the run fails there
(`rc=2`, internal-error document) *before* the `--inventory` file is ever opened. An earlier version of the exit
table claimed a missing `--inventory` was `BLIND (exit 4)`; the live code and a regression test say `2`, and the
table was corrected (T140 Round 13, round-12 finding M-3). A caller branching on `4` for a missing inventory will
never take that branch.

## Internal behaviour

- **`expected_verdict` is independently recomputed.** The tool does not trust a supplied verdict; it computes its
  own and exits `1` when the two disagree. That is the §11.4.240 separation inside one process.
- **"No honest verdict" is exit `1` here, not `4`** — this tool's C-001 rows do not include a `BLIND` path for the
  verification itself; an inability to resolve the repo is a config error (`2`).
- The proposal document is a **plan**, not an assertion: `verify-proposal` re-derives from the repo rather than
  reading the proposal's conclusions.

## Edge cases

- **An item whose registry row is keyed by a legacy id** fails the join and satisfies nothing — the id must be
  the item's exact stable id.
- **A guard that exists but cannot fail** does not satisfy the chain; the sweep requires an executable guard, and
  `gate_audit.py transfer-proof` is how "can fail" is proven.
- **`--repo-root` outside a git checkout** is `2`, before any inventory parsing.
- **An inventory with zero items** proposes an empty plan and verifies trivially — not evidence of a clean repo.

## Related scripts

- `scripts/fastcycle/gates/gate_audit.py` — proves the guard that custody requires can actually fail.
- `scripts/fastcycle/closure/escape_classify.py` — the closure-refusal side of the same discipline.
- `limit_class.py` — the sibling orchestration classifier for crashed agents.
