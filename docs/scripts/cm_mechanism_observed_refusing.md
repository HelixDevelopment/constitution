# cm_mechanism_observed_refusing.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **FR-007** — the evidence layer behind §11.4.115(F): a mechanism the project declares must carry a
**resolvable first-refusal record**, and a mechanism whose pointer resolves to nothing must be refused exactly
like one with no pointer at all.

Anchor: **§11.4.115(F)** — "a guard never observed FAILing on the genuinely-broken artifact is unvalidated
instrumentation and mints no verdicts." This gate is the registry-level enforcement of that rule; FR-022's
per-token check is its sibling (`cm_first_refusal_observed.sh`).

Six checks, with the declared class of each:

| Check | Class | Asserts |
| --- | --- | --- |
| `MOR-A0` | structural | the E3 mechanism registry is present |
| `MOR-A1` | RUNTIME | GOLDEN-BAD: a mechanism with **no** `first_refusal_ref` mints no verdict |
| `MOR-A2` | RUNTIME | NEGATIVE CONTROL: a mechanism **with** a resolvable first-refusal record IS accepted |
| `MOR-A3` | RUNTIME | GOLDEN-BAD: a `first_refusal_ref` that resolves to nothing is refused like an absent one |
| `MOR-A4` | structural | every mechanism in the **real** registry resolves |
| `MOR-A5` | run-time oracle | the acceptance seam is OBSERVED printing the refusal reason when a sandboxed bash calls `cbg_validate_waiver` under seven probe drives (`lib/cbg_seam_drives.sh`); PASS means printed under those drives, FAIL means not observed printing under them, BLIND means undecided; a lexical scan is only a pre-filter and never decides PASS |

`MOR-A2` is the load-bearing half: without it FR-007 degenerates into "no mechanism is ever trusted", and a gate
that refuses everything is not stricter, it is broken — §11.4.201(1) rates a false refusal exactly as seriously as
a false pass. `MOR-A3` exists because a pointer to no record is not a record; accepting a merely non-empty
`first_refusal_ref` would make the requirement satisfiable by typing a path.

## Prerequisites
- POSIX `sh`, `grep`, `mktemp`.
- `--registry` — the E3 mechanism registry, default `docs/requests/verification_mechanisms.jsonl` under the
  repository root (JSON Lines: one mechanism per line).
- `--reader` — the acceptance-seam reader, default `scripts/lib/critical_blocker_gate.sh`.
- Read-only with respect to the repository; all fixtures are written under `mktemp -d`.

## Usage examples
```bash
# the release-gating check with both defaults
sh scripts/gates/cm_mechanism_observed_refusing.sh

# point at an explicit registry and seam (how a consumer isolates its own data)
sh scripts/gates/cm_mechanism_observed_refusing.sh \
  --registry docs/requests/verification_mechanisms.jsonl \
  --reader scripts/lib/critical_blocker_gate.sh

# run only the golden fixtures
sh scripts/gates/cm_mechanism_observed_refusing.sh --selftest
```
**There is no `--quiet` and no `--root`.** An unknown argument exits `2`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Nothing FAILed and nothing was BLIND — every check PASSed or honestly SKIPped. |
| `1` | At least one check FAILed **or** was BLIND (the header states: "Exit 0 only when nothing FAILed or was BLIND"). |
| `2` | Usage / bad argument. |

This is a deliberate deviation from the house `1 = FAIL / 2 = BLIND` split: here a BLIND check is folded into
exit `1`. The distinction is still visible in the machine-readable lines, which is why you must read them.

## Edge cases
- **Registry absent or unreadable** → `MOR-A4` FAILs (naming the path) and `MOR-A5` is BLIND. Measured on this
  checkout, where the file does not exist:
  ```text
  CN-VERDICT	MOR-A4-REAL-REGISTRY-RESOLVES	FAIL	registry unreadable at .../docs/requests/verification_mechanisms.jsonl
  CN-VERDICT	MOR-A5-WIRED-AT-SEAM	BLIND	the acceptance seam is unreadable at .../scripts/lib/critical_blocker_gate.sh — the wiring question is UNDECIDED
  CN-SUMMARY	CM-MECHANISM-OBSERVED-REFUSING	PASS=3 FAIL=2 BLIND=1 SKIP=0
  ```
  exit `1`. The three PASSes are the golden fixtures, which run regardless of the real registry — that is the point
  of running the controls first.
- **`MOR-A5` may FAIL honestly.** §11.4.108: a registry no acceptance seam consults refuses nothing. If A5 FAILs,
  the honest reading is that the reader-seam wiring has not landed — not that this gate is broken.
- **A registry line whose `first_refusal_ref` is present but unresolvable** → refused exactly like an absent one
  (`MOR-A3`'s real-registry counterpart is `MOR-A4`).
- **The output is a verdict/summary pair, not a single banner.** Parse `CN-VERDICT` / `CN-SUMMARY`; there is no
  `PASS —` banner line to grep.

## Internal behaviour
1. Parses `--registry`, `--reader`, `--selftest`.
2. `MOR-A0`: requires the registry path to exist.
3. `MOR-A1` / `MOR-A2` / `MOR-A3`: writes fixture mechanisms into a `mktemp -d` registry and drives the reader
   over three cases — no ref, resolvable ref, unresolvable ref — asserting refuse / accept / refuse.
4. `MOR-A4`: resolves the `first_refusal_ref` of every mechanism in the REAL registry.
5. `MOR-A5`: checks the acceptance seam file for the wiring that consults the registry.
6. Emits one `CN-VERDICT` line per check plus a `CN-SUMMARY` line, and exits `0` only if nothing FAILed or was
   BLIND.

## Paired mutation
`scripts/gates/cm_mechanism_observed_refusing_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It removes the reader's refusal branch and relaxes the unresolvable-ref case, requiring
`MOR-A1` and `MOR-A3` to flip to FAIL — the proof that the golden-bad fixtures are load-bearing and that `MOR-A2`
is not passing by refusing everything.

## Related scripts
- `scripts/gates/cm_first_refusal_observed.sh` — FR-022, the per-token first-refusal check.
- `scripts/lib/critical_blocker_gate.sh` — the acceptance seam the reader lives in.
- `docs/requests/verification_mechanisms.jsonl` — the E3 mechanism registry (consumer-owned data, §11.4.35).
- `scripts/gates/cm_mechanism_observed_refusing_selftest.sh` — the golden-fixture-only entry point, if present.
- `Constitution.md` §11.4.115, §11.4.108, §11.4.201 — the anchors.

## Last verified
2026-12-18 — `bash scripts/gates/cm_mechanism_observed_refusing.sh --reader scripts/lib/critical_blocker_gate.sh` → exit `1` on this checkout (`PASS=3 FAIL=3 BLIND=0 SKIP=0`). `A0` and `A4` FAIL because the consumer-owned registry is absent in the canon layout. `A5` is a certified FAIL: it counts non-carrier text only inside the body of `cbg_validate_waiver` (seam-only needle, count 1), and that body does not yet emit `mechanism_NEVER_OBSERVED_REFUSING` (owed wiring, `CON-PENDING-NEEDLE-GATES`).

A green run requires the consumer-owned registry and seam to exist and is **UNCONFIRMED** from this checkout.

Older run, 2026-12-04, with registry and seam both absent: `PASS=3 FAIL=2 BLIND=1 SKIP=0`.
