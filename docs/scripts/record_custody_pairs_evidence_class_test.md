# record_custody_pairs_evidence_class_test.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-06 |
| Last modified | 2026-12-23T18:52:48Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What each discriminator proves](#what-each-discriminator-proves)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview

The paired **end-to-end test** for the §11.4.226 evidence-class derivation in
`scripts/custody/record_custody_pairs.sh`, and the §1.1 paired mutation for the
refusal that makes that derivation load-bearing.

It exists because of a measured release-blocking defect: the recorder hard-coded
`evidence_class: source` on both verdict rows, while
`config/custody.conf` declares `evidence_floor.Bug = runtime` and
`evidence_floor.Feature = runtime`. An item of those types could therefore never
close — however perfect its guard and however genuine its RED/GREEN pair on
distinct fingerprints — because the only harness that writes pairs could not
produce runtime-class evidence at all. Measured: 47 of the 86 guard-required
items were unclosable by construction, and `complete` was frozen at the four
`Task` items that a `source` floor permits.

The test builds a disposable fixture store holding **one `Bug` item** and drives
the **real** recorder and the **real** sweep against it. It writes nothing into
this repository: fixture runs point `CUSTODY_CONFIG` at the fixture config (whose
`custody_db` and `evidence_dir` are fixture paths) and the zero-regression run
uses `--check`, which writes nothing.

## Prerequisites

- `bash`, `python3`, `sqlite3`, `git`, `awk`, `sha256sum`.
- `scripts/custody/record_custody_pairs.sh`,
  `scripts/custody/custody_sweep.py`,
  `scripts/custody/custody_schema.sql`.
- For the zero-regression assertions: `config/custody.conf` and `docs/custody.db`
  (both read-only; both optional — the assertions are skipped if absent).

## Usage examples

```bash
# The whole suite
bash scripts/custody/record_custody_pairs_evidence_class_test.sh

# Reproduce the RED: run the suite against the PRE-change artifact. It must
# FAIL, which is the proof the discriminators are load-bearing rather than
# decorative.
# CAUTION: the pre-change artifact does not read `evidence_dir`, so its fixture
# run writes into the REAL docs/qa/custody/<ID>/ tree. Restore it afterwards;
# the GREEN run of the current artifact writes only into the fixture.
git show <pre-fix-ref>:scripts/custody/record_custody_pairs.sh > /tmp/orig_recorder.sh
CUSTODY_RECORDER=/tmp/orig_recorder.sh \
  bash scripts/custody/record_custody_pairs_evidence_class_test.sh
git checkout -- docs/qa/custody/
```

## What each discriminator proves

| Discriminator | What it asserts |
| --- | --- |
| `BASELINE-SOURCE` | the default run records `class=source` on **both** verdict rows (the historical behaviour, preserved) |
| `REPRODUCE-BEFORE` | a *perfect* `source`-class chain on a `Bug` is still rejected by the sweep with `L5-EVIDENCE-CLASS-BELOW-FLOOR` naming "below the runtime floor for type Bug" — the defect, reproduced through the real harness |
| `RUNTIME-DERIVED` | `--evidence-class runtime` with a live probe succeeds, stores `runtime` on both rows, and the evidence files carry `evidence_class: runtime`, the `evidence_class_derivation:` line and the LIVE target serial read at run time |
| `FINGERPRINT-FROM-TARGET` | the recorded fingerprint is the target's own (`runtime:`-prefixed), not the working-tree hash |
| `RUNTIME-CLOSES` | the sweep then reports the `Bug` item COMPLETE and ends `VERDICT: PASS` |
| `REFUSED-NO-PROBE` | `--evidence-class runtime` alone is REFUSED (exit 2, `CUSTODY-PAIR-REFUSED:`, naming `--runtime-probe`) and does **not** downgrade to `source` |
| `REFUSED-NO-TARGET` | a probe that captured no `target=` is refused (exit 1) naming the missing field |
| `REFUSED-PROBE-FAILS` | a probe that exits non-zero is refused, reporting the probe's own exit |
| `REFUSED-PLACEHOLDER-TARGET` | `target=unknown` is a placeholder, not a live target (§11.4.6) |
| `REFUSED-SAME-TARGET-FINGERPRINT` | the target reporting the same fingerprint for RED and GREEN means the fixed build was never deployed on it |
| `ARTIFACT-DERIVED` | `--artifact` derives `artifact` and records the artifact identity |
| `ARTIFACT-BELOW-RUNTIME-FLOOR` | `artifact` is still below a `runtime` floor — the middle tier is derived, and is not a substitute for runtime evidence |
| `REFUSED-MISSING-ARTIFACT` | an `--artifact` that does not exist is refused, naming the file |
| `MUTATION` | the §1.1 pair: a copy carrying the "silently downgrade instead of refuse" mutation passes the `REFUSED-NO-PROBE` fixture, so that assertion discriminates |
| `ZERO-REGRESSION-CHECK` | the default `source` path is unperturbed — the GREEN fingerprint equals a value recomputed independently from the live subject file (`sha256("<rel>\tsha256:<file sha256>\n")`, first 16 hex), RED differs from GREEN, two `--check` runs agree (and are non-empty), same exit codes. No literal is pinned: the hash tracks the live file |
| `ZERO-REGRESSION-REAL-TREE` | the real sweep still reports `complete>=4` and none of `CON-220/236/256/260` carries an L4/L5 finding |
| `ZERO-REGRESSION-STORE` | the real `docs/custody.db` is untouched (8 verdict rows, none rewritten as `runtime`) |

## Edge cases

- **A GUI/CI host with no `sqlite3`** → exit 2 (environment error), never a
  partial pass.
- **`docs/custody.db` absent** → the real-tree assertions are announced as
  skipped; the fixture assertions still run.
- **The real repository's sweep is not green** — it currently reports
  `RATCHET-GROWTH` for unrelated done-claims outside this test's scope. The
  test therefore asserts the four existing closures specifically (no L4/L5
  finding, `complete>=4`) rather than a global `VERDICT: PASS`.
- **The `complete=1` match is anchored on ` complete=1 `** so `incomplete=1`
  can never be read as `complete=1` (§11.4.273 false-match class).

## Internal behaviour

1. Build `$TMP/fx` with `ssot.db` (one `Bug` item at a closed status),
   `custody.db` from the schema, an empty ratchet, an empty permanent-exit
   ledger and a config whose every path is **absolute** (the recorder and the
   sweep both resolve a relative path against their root, and this fixture's
   root is the real repository so L3 and the git history resolve while every
   write lands in the fixture).
2. Model two rigs under `$TMP/fx/live/{prefix,fixed}`, each with its own serial,
   its own deployed artifact and the guard that reads those bytes; the probe
   reads all three at run time.
3. Record a source-class chain, then a runtime-class chain, then each refusal
   fixture, asserting exact exit codes **and** machine lines.
4. Apply the mutation to a copy of the recorder in `$TMP` and require the
   refusal fixture to pass under it.
5. Run the real recorder with `--check` and the real sweep, asserting the
   independently recomputed GREEN fingerprint and the four existing closures.

Nothing outside `$TMP` is written. The recorder is run with `CUSTODY_ROOT` set
to the real repository (so `git` and the declared guards resolve) and
`CUSTODY_CONFIG` set to the fixture config (so every write is redirected).

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every discriminator behaved — `META: ALL DISCRIMINATORS BEHAVED` |
| 1 | at least one discriminator did not behave — `META: FAIL` |
| 2 | environment error: a required file or tool is missing |

## Related scripts

- `scripts/custody/record_custody_pairs.sh` — the harness under test
  (`docs/scripts/record_custody_pairs.md`).
- `scripts/custody/custody_sweep.py` — the Seam-B sweep that judges the chain
  (`docs/scripts/custody_sweep.md`).
- `scripts/custody/custody_sweep_mutation_test.sh` — the sweep's own §1.1 pair.
- `scripts/custody/custody_schema.sql` — the store schema
  (`docs/scripts/custody_schema.md`).

Cross-references: §11.4.146(D3), §11.4.226(1)/(2), §11.4.115(F), §11.4.289(D),
§11.4.50, §11.4.201(1)/(4)/(6), §11.4.273, §11.4.287, §11.4.224, §1.1.
