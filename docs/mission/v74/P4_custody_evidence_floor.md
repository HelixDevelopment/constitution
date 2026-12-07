# P4 — Why CON-411 cannot be closed by the custody chain, and why that is correct

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T01:15:49Z |
| Status | active |

## Table of contents

- [What I tried](#what-i-tried)
- [Why — and this is the correct behaviour](#why-and-this-is-the-correct-behaviour)
- [What CON-411 actually needs](#what-con-411-actually-needs)
- [CON-313 has a different, structural blocker](#con-313-has-a-different-structural-blocker)
- [Round 2 (2026-12-07): three closed, the rest measured instead of faked](#round-2-2026-12-07-three-closed-the-rest-measured-instead-of-faked)
- [Honest verdict](#honest-verdict)

## What I tried

`cm_status_custody_sweep.sh` reports `done=67 complete=4 incomplete=63 ratchet=61 new=2`.
The two `new` claims are CON-313 and CON-411, closed by agents with real evidence bundles.
I attempted to build the missing custody rows.

For CON-411 everything looked satisfiable:

- guard: `scripts/gates/cm_full_suite_manifest_complete.sh`, mode `775`, executable
- RED: `docs/qa/con411_manifest_verify_2026_12_06/live_red_reconstruction.txt`, a clean
  export of commit `549451ce`, `RESULT: MANIFEST-MISMATCH`, exit 3
- GREEN: re-run at current HEAD after catching that the committed GREEN was **stale** —
  `config/full_suite_manifest.tsv`, the very artifact this guard checks, had changed in the
  10 commits since. Fresh run: exit 0, PASS.
- fingerprint distinctness (§11.4.115(F)(2)): `artifact:commit:549451ce` vs
  `artifact:commit:4417e593` — distinct.
- GREEN iterations ≥ 3 (§11.4.50): satisfied.

I inserted the registry row and the verdict pair. **The gate still reported `complete=4`.**

## Why — and this is the correct behaviour

`config/custody.conf` declares a per-type evidence floor:

```
evidence_floor.Bug     = runtime
evidence_floor.Feature = runtime
evidence_floor.Task    = source
```

CON-411 is a **Bug**. Its evidence is **artifact**-class: gate runs against a clean export,
evidence files on disk. §11.4.226 says a user-visible defect can never close on
artifact-class evidence, and the chain enforces exactly that. The row was accepted into the
store but does not satisfy the floor, so the item stays `incomplete`.

I removed the row rather than leave a non-qualifying verdict in the store looking like
progress.

## What CON-411 actually needs

Runtime-class evidence: the guard exercised against the running suite, not only the manifest
files. Until then the honest status is "fixed, awaiting runtime-class custody", which is
`complete=4`, not 5.

## CON-313 has a different, structural blocker

Its guard is `scripts/workable-items/cmd/workable-items/created_at_r3_test.go` — a Go test at
mode `644`. The schema requires `guard_path` to be an **executable** the sweep re-checks for
existence and executability. A Go test file has no executable path, so CON-313 cannot register
a guard under the current schema at all.

This is a schema gap, not an item defect: the custody schema assumes shell-executable guards
and has no representation for a Go/pytest-style test entry point. Closing it needs either a
thin executable wrapper per such guard, or a schema extension for runner-invoked guards.

## Round 2 (2026-12-07): three closed, the rest measured instead of faked

`custody_sweep.py --config config/custody.conf` moved from
`complete=46 incomplete=58 ratchet=47 new=11` to
`complete=49 incomplete=55 ratchet=45 new=10`.

Closed with a real five-link chain each (`runtime` class, live target identity, distinct
fingerprints, three identical GREEN iterations):

| Item | Guard | RED (pre-fix) | GREEN (current) |
| --- | --- | --- | --- |
| CON-269 | `scripts/custody/guards/con269_doc_reachability_index_live.sh` | `94770bb6^` index: 1320 of 1556 docs unreached, exit 1 | 0 unreached, exit 0 |
| CON-144 | `scripts/custody/guards/con144_env_census_blk_read_order_live.sh` | `77553d02^`: `BLK  read-before-assign  118`, exit 1 | no row, exit 0 |
| CON-631 | `scripts/custody/guards/con631_env_census_ambient_read_live.sh` | `e324a532^`: `DOCS_CHAIN_BIN  ambient  17`, exit 1 | `DOCS_CHAIN_BIN  guarded  23`, exit 0 |

CON-144 and CON-631 were in the ratchet snapshot and are now `SHRINKABLE`. The snapshot could
**not** be lowered in this pass: `--write-baseline` refuses (`RATCHET-WRITE-REFUSED`) because the
live unguarded set still contains the 10 `new` items that are not in the snapshot, and the
tool refuses to write a set that is not a subset of the committed one (§11.4.135(5)). The
snapshot therefore still holds 47 entries, 2 of them resolved.

The remaining items were measured rather than closed. Each row is a command that was run in
this session and the result it printed:

| Item | Measured blocker |
| --- | --- |
| CON-096 | `sh scripts/multitrack/test_multitrack_supervisor_wiring.sh` exits **77**: "the RB-05 mock claude is not reachable (no outer project root above /home/milosvasic/Projects/constitution, no MT_TEST_MOCK_CLAUDE)" — the consumer fixture `scripts/multitrack/rb05_fixtures/mock_claude.sh` does not exist in this repository, and §11.4.289(B) forbids a double-served PASS as evidence outside unit tests |
| CON-009 | `bash scripts/fastcycle/tests/test_fc_supervisor_v4r5_findings.sh` prints `SUMMARY pass=112 fail=1` and exits **1** after **3m03s**; a guard asserting GREEN cannot pass at HEAD, and one pair is 4 runs (about 15 minutes) |
| CON-436 | its existing guard `con436_fetched_ref_collision_live.sh` exits **2**: "FAIL L2: SKIPPED-INSTRUMENT-BLIND — no gitleaks channel is available on this host" |
| CON-313 | the schema gap recorded above: its guard is a Go test at mode 644 and the schema requires an executable `guard_path` |
| CON-399 | `git show 5da39508^:docs/qa/engine_created_at_2026_11_13/apply_restore_plan.sh` — the **pre-fix blob does not exist** (the file first appears in the fix commit), and the current header still documents "Rows are applied ONE BY ONE": the item was closed as a documented limit, so there is no behavioural polarity to observe |
| CON-271 | the item-level seam is the deferred gate `CM-COMMIT-NAMES-ROADMAP-ITEM` (`OWED-GATE-175` in `scripts/gates/gate_ledger_deferrals.tsv`), i.e. no executable detector exists to observe |

CON-008, CON-176, CON-252 and CON-171 were **not** investigated far enough in this pass to
state a blocker, and no pair was written for them. They stay `new` honestly rather than
closed by invention.

## Honest verdict

The 2 `new` claims are **not** wavable:

- raising the ratchet 61 → 63 is what a ratchet that never shrinks looks like
- fabricating runtime evidence for CON-411 would be the worst possible output
- registering CON-313 with a non-executable `guard_path` would fail link 3 immediately

The right next items are: runtime-class evidence for CON-411, and an executable wrapper (or a
schema extension) for CON-313's Go-test guard.
