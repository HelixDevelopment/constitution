# cm_multitrack_ruler_supervisor_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:31:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Cases](#cases)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
§1.1 paired mutation test for `cm_multitrack_ruler_supervisor.sh`. It proves the gate CAN fail by mutating the CONDITION the
gate asserts inside the real ruler engine — D43 discipline: the mutation changes the condition, never an
artefact the gate merely reads incidentally. Mutants are written to a `mktemp -d` sandbox copied from the
real engine; the real engine is never modified.

## Prerequisites
bash, `mktemp`, `sed`, `grep`. No network, no tokens, no device.

## Usage
```
scripts/gates/cm_multitrack_ruler_supervisor_mutation_test.sh [--engine-dir <dir>]
```
`--engine-dir` defaults to the sibling `../multitrack`; it is read-only input for the sandbox copy.

## Cases
- **C1 control** — the pristine engine must PASS. A gate that also rejects the real tree would be the
  §11.4.201(1) false-positive refusal, and the mutant cases below would then prove nothing.
- **M1–M4 mutants** — point the region-marked state resolver at `/tmp` (the engine's own documented mutation), break `kill -0` liveness and the `rehydrate` path, and delete the region marker.
- **M5 benign control** — a comment-only edit must still PASS, proving the gate is not a
  reject-everything instrument.
- **M6/M7 needle cases** — an empty and a missing engine file must both report `BLIND` (exit 2), never
  PASS. This is the §11.4.273(7)(b) proof that "cannot verify" and "verified" stay distinct.

## Edge cases
- Missing engine or gate script → the test itself reports BLIND (exit 1) instead of scoring.
- The sandbox is removed on exit, through a `${dir:?}` guard (§11.4.287(C)); no unguarded recursive delete.

## Internal behaviour
Copies the engine into the sandbox per case, applies one `sed`/heredoc mutation, runs the gate with
`--engine-dir <sandbox>`, and compares the gate's own `VERDICT:` line against the expected one. Exit is
driven by case outcomes, never by a summary grep.

## Honest boundary (§11.4.6)
The test proves the gate detects the mutations it lists — not that it detects every conceivable
regression (an unlisted escape stays unlisted; §11.4.118). Its verdicts are only as good as the engine
copy it is pointed at.

## Related scripts
- `scripts/gates/cm_multitrack_ruler_supervisor.sh` — the gate under test.
- `docs/scripts/cm_multitrack_ruler_supervisor.md` — the gate's guide.

## Last verified
2026-12-06T21:31:49Z — mutation test PASS (all cases as required).
