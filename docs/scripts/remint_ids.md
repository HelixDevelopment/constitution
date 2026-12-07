# remint_ids.py — land a vehicle's tracker changes onto a target tracker, three-way

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:24:00Z |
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

Two vehicles that branch from one base both mint ids from the base's maximum, so their ids **collide**
when the second lands — and the binary tracker database cannot be merged by git. A vehicle also
changes items it did not mint. This tool plans a landing from a three-way row diff (`base` B,
`vehicle` V, `target` T): it moves the ids the vehicle minted onto the next free numbers of the
target, replays every vehicle change (its own items and the base items it changed) through the
`workable-items` engine, and reports a change both sides made as a **conflict** instead of silently
choosing a side.

It never writes a tracker database itself. The engine is the only writer.

## Prerequisites

Python 3 standard library. Three SQLite databases readable at plan time (`--vehicle-db`, `--base-db`,
`--target-db`) and, for a replay landing, a built `workable-items` engine. `--repo-root` is needed
only for the path-reference check.

## Usage examples

```bash
python3 -I scripts/workable-items/remint_ids.py plan \
  --vehicle-db V.db --base-db B.db --target-db T.db \
  --out plan.json --map-out map.tsv --prefix CON --repo-root .
```

```bash
# declare that a moved id is used by a foreign item, so a test file naming it is not refused
python3 -I scripts/workable-items/remint_ids.py plan ... --foreign CON-661,CON-669

# declare that the vehicle's own item is the SAME defect as a target item (§11.4.214)
python3 -I scripts/workable-items/remint_ids.py plan ... --supersede CON-700=CON-704
```

`plan` is **read-only**: it writes the plan (JSON) containing the sha256 of all three databases, the
id map, every base-item change, every conflict, every refusal and the engine steps. When the target
equals the base table for table, the plan is `FAST-FORWARD` (the vehicle database *is* the landed
database) unless `--no-fast-forward` asks for the replay anyway.

## Edge cases

**A red/green command that names a moved id is refused.** With `--repo-root`, a command that runs a
file naming an id this landing moves would test the wrong item, so it is refused — unless the id is
*foreign*: declared by the item's own `Foreign` line, by `--foreign`, or by a comment line in the file
(`# Foreign ids (…): …`, also `//` and `--`).

**`--supersede VID=TID` requires backing.** The vehicle item `VID` and the target item `TID` are the
same defect, so no row is minted for `VID` and every reference is rewritten to `TID`; the vehicle row
is kept in the plan marked `superseded` for audit. The claim must be backed — the target's `TID` names
`VID`, or a `--dup-resolution` row gives the pair `SAME-DEFECT`. `VID=VID` is refused without that
row: a shared number is not a shared defect.

**Cross-references are flagged by identity, never by absence.** Every id token of a target item the
landing leaves as-is, that is a vehicle id this landing moves, is flagged `XREF-SUPERSEDED`,
`XREF-AMBIGUOUS` or `XREF-REBOUND`; a flagged id is refused until the lander declares it with
`--annotate-foreign`.

**`Refusal` and `Blind` are distinct exception classes.** A refusal is a defect in the input the
operator can fix; `Blind` means the tool could not see enough to decide — and the two must not be
reported as each other.

## Internal behaviour

`plan` reads the three databases read-only (`ro()` opens SQLite in URI read-only mode), validates the
schema and version of each, derives the row diff per table, computes the id map from the target's
maximum per prefix, and replays the vehicle's changes into a plan of engine steps. Classification of
each base item as unchanged / changed-by-vehicle / changed-by-target / changed-by-both drives the
conflict list. `git_env()` scrubs the calling process's repository-locating `GIT_*` variables so a
sibling repository's environment cannot redirect a git call made during planning.

## Related scripts

`intake_lint.py` (content lint for an intake batch) · the `workable-items` engine under
`scripts/workable-items/cmd/workable-items/` (the only writer) · `--dup-resolution` input format
documented in `docs/guides/remint_ids_guide.md`.

## Last verified

2026-11-14 (round 6 class inventory).
