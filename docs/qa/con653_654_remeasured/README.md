# CON-653 / CON-654 — re-measured, both REPRODUCE, neither fixed in this pass

Read-only re-measurement on HEAD `bf7eb1a0` (clean tree apart from the CON-450 fix),
captured so the corrected numbers are not lost. **Neither item is closed.**

## CON-653 — real, and materially WORSE than the item states

Command (§11.4.292 green command for this item):

```bash
python3 scripts/validation/git_env_class_census.py
```

| | item's claim | measured now |
| --- | --- | --- |
| exit | 1 | **1** (FAIL) |
| unscrubbed | 171 | **328** |
| members | 979 | 1159 |
| hermetic | 615 | 638 |
| exempt | 193 | 193 |

Verdict: premise TRUE, but the scale is now ~1.9x the recorded figure, so this is not a
regression of the CON-402 fix — the whole-tree class is growing because, as the item itself
says, **no seam runs the census**. Fixing it means scrubbing 328 files (117 shell, 50 python,
2 js, 2 ts by the item's own breakdown) plus landing the missing seam. That is a bulk
mechanical change across hundreds of files, not a scoped root-cause fix, and it was not
attempted here rather than half-applied.

## CON-654 — real but RED at a much smaller scale than the item states

Command:

```bash
bash scripts/gates/cm_oracle_strategy_named_and_independent.sh
```

The item says "221 files are above the committed ratchet baseline at HEAD". Measured now:

```
ratchet total=328 files_over_baseline=10 new_or_modified_unannotated=0
lowerable=0 stale_entries=0 excluded=3 voided=0
FAIL — 10 file(s) above baseline
```

So the gate is **still RED (exit 1)** and the premise stands in kind, but the "221" figure is
obsolete: the gap is 10 files / 328 unannotated test functions.

The 10 files and their unannotated test-function counts are in
`con654-files-over-baseline.txt`; the largest are `tests/sync/test_unit.py` (149) and
`scripts/issue_sync/tests/test_review_fixes.py` (50).

Not fixed here, deliberately: §11.4.245 requires each test's oracle to be IDENTIFIED and its
strategy named from the closed set (SPECIFIED / DERIVED / METAMORPHIC / GOLDEN-MASTER /
INVARIANT / STATISTICAL / HUMAN) with structural independence from the code under test.
Bulk-annotating 328 functions without doing that per-test judgment would satisfy the gate's
counter while violating the rule it enforces — a §11.4.245 bluff, which is worse than the
honest RED. It needs its own dedicated pass.

## Files

| file | content |
| --- | --- |
| `con653-git-env-class-census.txt` | full census output, FAIL, unscrubbed=328 |
| `con654-oracle-ratchet-gate.txt` | full gate output, FAIL, files_over_baseline=10 |
| `con654-files-over-baseline.txt` | the 10 offending files with per-file counts |
