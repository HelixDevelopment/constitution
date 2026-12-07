# v76 triage of the 546 open workable items

**Revision:** 1
**Last modified:** 2026-12-07T12:31:41Z

Revision: 1
Last modified: 2026-12-07T00:00:00Z

Read-only triage. Nothing in `docs/workable_items.db` and nothing in
`docs/Issues.md` was modified by producing this document; the only writes are
this file and `docs/mission/v76/TRIAGE.tsv`.

## Source

- Database: `docs/workable_items.db`, table `items` (schema inspected with
  `sqlite3 docs/workable_items.db '.schema items'`).
- Population: 546 rows whose `status` is not one of `Fixed (→ Fixed.md)`,
  `Implemented (→ Fixed.md)`, `Completed (→ Fixed.md)`,
  `Obsolete (→ Fixed.md)`. Measured open distribution:
  `Queued 489`, `In progress 37`, `Ready for testing 16`, `Reopened 2`,
  `Operator-blocked 2`.
- Type split: `Task 393`, `Bug 133`, `Feature 20`.
- All 546 rows carry an EMPTY `closure_criteria`, which is why none of them can
  be closed mechanically by the engine.

## Per-bucket counts

```text
RELEASE-BLOCKING: 36
REAL-WORK: 499
STALE: 2
DUPLICATE: 2
CLOSEABLE: 7
total: 546
```

Bucket x Type:

```text
RELEASE-BLOCKING Bug= 30  Feature=  0  Task=  6
REAL-WORK        Bug=100  Feature= 19  Task=380
STALE            Bug=  0  Feature=  0  Task=  2
DUPLICATE        Bug=  0  Feature=  0  Task=  2
CLOSEABLE        Bug=  3  Feature=  1  Task=  3
```

## Bucket rules applied

- **RELEASE-BLOCKING** — one of:
  1. a gate or instrument that runs on `main` is **measured** RED or REFUSES now;
  2. the release evidence the constitution mandates is missing or unproducible
     for the current tree (§11.4.40 retest, §11.4.246 SLSA floor);
  3. a **shipped, operator-facing** tool or control (release path, forge legs,
     secret scanners, the safety guards, the tracker engine, the installer) has a
     defect that yields wrong output, a false PASS/FAIL, a bypass, or an unsafe
     write;
  4. a constitution-mandated mechanism is absent with no escape hatch.
- **REAL-WORK** — a genuine open engineering task. Deliberately the default:
  §11.4.6 forbids asserting falsity I did not measure, so anything I could not
  cheaply falsify stays here rather than being talked into STALE.
- **STALE** — the premise is measurably false; the measuring command is in the
  evidence column of `TRIAGE.tsv`.
- **DUPLICATE** — the same defect as another id; the canonical id is cited.
- **CLOSEABLE** — already satisfied; the evidence command is cited.

### Explicit scoping decision (flagged for the parent)

Clause 3 is read as **shipped, operator-facing** surfaces only. A defect in a
test harness, a mutation harness, a fixture or a documentation line is
REAL-WORK even when it is Type=Bug: there are 133 Bugs here and the large
majority are harness/coverage/leak/flake defects, so treating every Type=Bug as
release-blocking would put ~130 items in that bucket and the bucket would carry
no signal. If the parent wants a literal "any Type=Bug with a user-visible
effect" reading, the RELEASE-BLOCKING set grows and the split between it and
REAL-WORK should be re-cut on that rule.

## The two known-stale examples, re-verified here

- **CON-640** ("1283 scripts lack a docs/scripts companion guide") — **STALE.
  Measured**: of 2127 tracked `*.sh`, 753 lack `docs/scripts/<name>.md` and 1374
  have one. The claimed 1283 is false.
  `for f in $(git ls-files '*.sh'); do [ -f docs/scripts/$(basename $f .sh).md ] || echo miss; done | wc -l` → `753`.
  Its residual sub-claims are *separately* real and must be re-minted as their
  own items: 376 of 400 sampled `docs/**/*.md` still lack a `**Revision:**`
  header
  (`for f in $(git ls-files 'docs/**/*.md'|head -400); do head -8 $f|grep -q '^\*\*Revision:\*\*'||echo $f; done|wc -l` → `376`).
  Keeping the item in its current form is itself the problem: it cannot be
  actioned by its own number.
- **CON-644** ("a fresh checkout has 0 of 27 submodules initialised") —
  **STALE. Measured**: `.gitmodules` declares **29** paths and **29/29** carry a
  `.git` directory, with **0** uninitialised entries.
  `git config -f .gitmodules --get-regexp path | wc -l` → `29`;
  `git submodule status | grep -c '^-'` → `0`.

## Release-blocking set, with the basis for each

Measured in this session (command in the TSV evidence column):

| id | basis |
| --- | --- |
| CON-654 | `bash scripts/gates/cm_oracle_strategy_named_and_independent.sh` → **FAIL**, 10 files above the ratchet baseline |
| CON-669 | `grep -n REFUSED-RECENT-WORK scripts/run_full_suite.sh` → line 410, and no `.recent_work_validated` artefact: the §11.4.40 retest refuses with exit 12 |
| CON-641 | `grep -n 'CURRENT LEVEL' docs/security/SLSA_LEVEL.md` → "SLSA Build L0 — below L1, and therefore below the L2 minimum" |
| CON-642 | `ls docs/qa` filtered for retest → only `retest-partial-2026-12-04`; no full retest for the current tree |
| CON-645 | `.claude/settings.json` carries one `UserPromptSubmit` hook (label-sync only); §11.4.210 auto-capture absent |
| CON-650 | `scripts/install.sh` downloads `setup.sh` from `raw.githubusercontent.com` with **no** sha256/digest pin |
| CON-643 | `.mcp.json` registers only `codegraph` + `lumen`; `plugins/scheduled-work/build.sh` exists but nothing launches it |

Asserted by the item and **not** re-measured here (so the RB label rests on the
item's own claim, not on my command): CON-123, CON-328, CON-329, CON-334,
CON-343, CON-373, CON-374, CON-375, CON-402, CON-431, CON-446, CON-456,
CON-479, CON-485, CON-524, CON-531, CON-532, CON-585, CON-586, CON-587,
CON-589, CON-590, CON-591, CON-593, CON-595, CON-634, CON-649, CON-653,
CON-668. Each is a shipped control or a release-evidence seam; none was
falsified by any command I ran.

## Items I measured and deliberately did NOT mark stale

- **CON-646** (observability mechanisms "absent") — the gates exist and run:
  `bash scripts/gates/cm_correlation_id_threaded_across_boundaries.sh` → PASS +
  SKIP (no `config/observability_signals.tsv`) and
  `bash scripts/gates/cm_crash_free_release_gate.sh` → PASS + SKIP (no
  `config/crash_free_release.tsv`). The *mechanism* claim is false, but the
  substance — no declared inventory/config, so the thread-through is
  UNCONFIRMED for this tree — is open. Kept REAL-WORK with the narrowed scope.
- **CON-648** ("no machine check binds the four mandated status documents") —
  `bash scripts/gates/cm_capability_matrix_present_and_in_sync.sh` → PASS and
  `bash scripts/gates/cm_production_readiness_tracker_present.sh` → PASS, and
  `docs/security/SLSA_LEVEL.md`, `docs/services/CAPABILITY_MATRIX.md`,
  `docs/PRODUCTION_READINESS.md` all exist. Three of the four premises are
  false; only "no gate binds the SLSA record" survives. Kept REAL-WORK,
  narrowly scoped.
- **CON-291** — re-read the code: `scripts/full_suite/run_full_suite.py:3135`
  still ends the `git submodule` read with `.splitlines()`. Claim stands.
- **CON-290** — re-read the code: `ignored_digest()` has exactly one call site
  (`run_full_suite.py:3215`, the root). Claim stands.
- **CON-460 … CON-475** — the parked refs still exist with unique commits
  (`git for-each-ref --format='%(refname)' | grep wip/` → 16 refs; 1–15 unique
  commits each over `origin/main`). Claim stands, so they are REAL-WORK, not
  stale.
- **CON-386** — no stray `jev_server.py` process at measurement time, but a
  single clean sample cannot falsify an intermittent leak claim.

## Duplicates found

- **CON-553** → canonical **CON-413** (both: U3 `fg_scrub` multi-line compares
  substrings, mutants V2/V3 survive).
- **CON-523** → canonical **CON-446** (both: the drift check runs from the
  candidate/vehicle tree, so a candidate can weaken its own check).

No other pair reached the duplicate bar. The 16 `v73.5: land or retire …` items
share one title *shape* but name 16 distinct refs and are 16 distinct duties —
not duplicates.

## How to read TRIAGE.tsv

`id<TAB>bucket<TAB>type<TAB>title<TAB>evidence_command_or_reason`, 546 data rows
plus one header. Every STALE and CLOSEABLE row carries the command that proves
it; every RELEASE-BLOCKING row states whether it was measured here or rests on
the item's own claim; REAL-WORK rows carry the subsystem family and the reason
the item was not falsified.
