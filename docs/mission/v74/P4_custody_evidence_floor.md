# P4 — Why CON-411 cannot be closed by the custody chain, and why that is correct

| Field | Value |
|---|---|
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:26:36Z |
| Status | active |

## Table of contents

- [What I tried](#what-i-tried)
- [Why — and this is the correct behaviour](#why-and-this-is-the-correct-behaviour)
- [What CON-411 actually needs](#what-con-411-actually-needs)
- [CON-313 has a different, structural blocker](#con-313-has-a-different-structural-blocker)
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

## Honest verdict

The 2 `new` claims are **not** wavable:

- raising the ratchet 61 → 63 is what a ratchet that never shrinks looks like
- fabricating runtime evidence for CON-411 would be the worst possible output
- registering CON-313 with a non-executable `guard_path` would fail link 3 immediately

The right next items are: runtime-class evidence for CON-411, and an executable wrapper (or a
schema extension) for CON-313's Go-test guard.
