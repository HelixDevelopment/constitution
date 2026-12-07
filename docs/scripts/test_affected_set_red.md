# test_affected_set_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

`test_affected_set_red.sh` is the T053 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 2) for
`constitution/scripts/fastcycle/gates/affected_set.py`, per
`contracts/affected-set-and-verdict-cache.md` (clauses AS-010/AS-010a/AS-011/AS-012, plan task T-C03).

Two things distinguish it from a file-existence stub. It proves the tool is absent today by **genuinely
invoking it** (never merely `[ -f ... ]`), and it ships a real fixture corpus under
`fixtures/affected_set/` covering the five behaviours T053's own task line names.

## Prerequisites

- `bash`, `python3`, `mktemp -d`. No network.
- The fixture corpus under `scripts/fastcycle/tests/fixtures/affected_set/`.
- Write access to a scratch directory only.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_affected_set_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every fixture behaved as the contract requires — the GREEN target once T-C03 lands. |
| `1` | A fixture diverged. **Today this is the expected verdict**: the header states `exit 1 today = correct` while the tool is absent. |
| `2` | `mktemp -d` failed (`TMPDIR` unusable), or a setup precondition failed. |

The honesty detail worth noting is at line 49: the harness **refuses to open the nonexistent script file**
(which would itself be `exit 2` with no output written), so the absence check cannot be satisfied by an
accident of the shell. `1` in RED phase is the correct result, not a broken test.

## Internal behaviour

The fixture corpus covers the five behaviours, each a named fixture:

| Fixture | Behaviour (contract clause) |
| --- | --- |
| `as_good_single_component` | known affected sets → skip list matches exactly with machine reasons (AS-011) |
| `as_bad_unmapped_path` | unmapped changed path → full applicable suite + `"affected-set undeterminable: <path>"` (AS-010) |
| `as_metamorphic_grow_only` | adding an unrelated changed path never **shrinks** the selected set |
| `as_selfchange` | changing a gate's own script always selects it (AS-010a) |
| `as_negctrl_docs_only` | docs-only change selects exactly the doc-sync and integrity gates (AS-012) |

Plus the contract's own additional RED-fixture rows this file also exercises: `as_bad_undeclared_read`
(AS-001/AS-010), `as_bad_stale_map` (AS-003), `as_determinism`, and `as_concurrent` (AS-014).

- **The metamorphic fixture is the one a naive implementation fails**: a rule that recomputes from scratch can
  legitimately produce a *smaller* set for a superset of changed paths, and this fixture forbids that.
- **`as_negctrl_docs_only` is the false-positive guard** against a rule that widens to everything.
- **`as_bad_stale_map` and `as_bad_undeclared_read`** are the two map-integrity shapes: a map that no longer
  matches the tree, and a gate that reads what it never declared.

## Edge cases

- **The tool being absent** is itself the pinned state; the file is designed to stay RED until T-C03.
- **A fixture directory missing** fails as a setup error rather than silently passing.
- **`as_determinism` and `as_concurrent`** require the tool to be re-runnable and safe under parallel
  invocation, which no single-run check can prove on its own — `UNCONFIRMED:` whether they repeat the run or
  merely assert a declared property.
- **Not covered:** the reverse direction of the metamorphic rule (a *smaller* change set may legitimately select
  less), and any cost/performance property.

## Related scripts

- `scripts/fastcycle/gates/affected_set.py` — the absent tool this baseline pins (T-C03).
- `shard_ref.py` — the write-set grouping rule that consumes the same affected-set declarations.
- `test_anchor_citations_red.sh`, `test_alias_spread_red.sh` — sibling RED baselines in this batch.
