# cm_control_needle_required.sh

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
Asserts **FR-005 / FR-006** — the general control-needle rule behind **§11.4.201(7)(b)** and **§11.4.273**: a
reported **absence** is not evidence until the *same instrument*, through the *same path*, has been shown to see a
known-present value of the same class. An uncertified zero is reported `BLIND`, never as a clean result.

| Id | Class | Asserts |
| --- | --- | --- |
| `CNR-A0` | structural | the E4 control-needle evaluator is present |
| `CNR-A1` | RUNTIME | GOLDEN-GOOD: a **needled** zero is ACCEPTED |
| `CNR-A2` | RUNTIME | GOLDEN-BAD: an **unneedled** zero is REFUSED |
| `CNR-A3` | RUNTIME | GOLDEN-BAD: a **blind** needle is REFUSED with a reason **distinct** from the absent-needle one |
| `CNR-A4` | RUNTIME | NEGATIVE CONTROL: a same-path needle certifies; a different-path needle does not |
| `CNR-A5` | run-time oracle | the acceptance seam is OBSERVED printing the refusal reason when a sandboxed bash calls `cbg_validate_waiver` under seven probe drives (`lib/cbg_seam_drives.sh`); PASS means printed under those drives, FAIL means not observed printing under them, BLIND means undecided; a lexical scan is only a pre-filter and never decides PASS |

`A1` and `A4`'s positive leg exist because a gate that refused every zero would satisfy `A2`/`A3` while being a
false-refusal engine — §11.4.201(1) rates that exactly as seriously as a false pass.

`A3` requires **distinct** reasons: `control_needle_ABSENT` means nobody certified the instrument; `control_needle_BLIND`
means somebody did and it could not see. Collapsing them hides which of the two occurred and therefore who has to fix
what.

## Prerequisites
- `bash` (see the shebang caveat under Edge cases — the file declares `#!/bin/sh` but needs bash).
- `grep`, `mktemp`.
- The E4 evaluator library and, for `A5`, the acceptance seam `scripts/lib/critical_blocker_gate.sh`, run through `cn_certified_emission` (`scripts/gates/lib/chain_control_needle.sh`) with the drives of `scripts/gates/lib/cbg_seam_drives.sh`.
- Read-only w.r.t. the repository; fixtures live in a `mktemp -d`.

## Usage examples
```bash
# the release-gating check, default reader
bash scripts/gates/cm_control_needle_required.sh

# point at a different reader (how the paired mutation test isolates itself)
bash scripts/gates/cm_control_needle_required.sh --reader /tmp/mutant/critical_blocker_gate.sh

# run only the golden fixtures
bash scripts/gates/cm_control_needle_required.sh --selftest
```
Flags are `--reader <path>` and `--selftest`. There is no `--quiet` and no `--root`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Nothing FAILed and nothing was BLIND. |
| `1` | At least one assertion FAILed **or** was BLIND. |

There is no distinct BLIND code: `CNR-A5` going BLIND yields exit `1`. Read the `CN-VERDICT` lines.

## Edge cases
- **Shebang vs interpreter (real, measured).** The file declares `#!/bin/sh`, but it sources
  `scripts/lib/default_scan_root.sh`, which uses bash-only redirection. Invoked as `sh scripts/gates/cm_control_needle_required.sh`
  it dies with:
  ```text
  scripts/gates/cm_control_needle_required.sh: 48: .../scripts/lib/default_scan_root.sh: Syntax error: redirection unexpected
  ```
  Run it with `bash`, which is what the suite does. This is a shebang/portability defect worth reporting, not a
  documentation preference.
- **Acceptance seam unreadable** → `CNR-A5` reports BLIND with the reason
  `the acceptance seam is unreadable at ... — the wiring question is UNDECIDED, and undecided is never reported as
  wired`, and the gate exits `1`. Measured 2026-12-04 in this worktree, where `scripts/lib/critical_blocker_gate.sh`
  does not exist:
  ```text
  CN-SUMMARY	CM-CONTROL-NEEDLE-REQUIRED	PASS=5 FAIL=0 BLIND=1 SKIP=0
  ```
  The five PASSes are the golden fixtures, which run regardless of the real seam.
- **`A5` may FAIL / go BLIND honestly.** §11.4.108: a rule implemented in a library that no acceptance seam consults
  refuses nothing. The honest reading is that the reader seam is not yet wired, not that the gate is broken.
- **A5's absence is itself certified** by a class-matched needle through the same tool and flags; an uncertified
  zero is BLIND and fails the gate (§11.4.201(6): undecided reported as intact is the bluff).

## Internal behaviour
1. Parses `--reader` and `--selftest`.
2. `A0`: requires the E4 evaluator library to be present.
3. `A1`/`A2`/`A3`: drives the evaluator with a needled zero, an unneedled zero and a blind needle, asserting
   accept / refuse / refuse-with-a-distinct-reason.
4. `A4`: drives a same-path needle (must certify) and a different-path needle (must not).
5. `A5`: checks whether the acceptance seam consults the rule, certifying that absence with a class-matched needle.
6. Emits `CN-VERDICT` lines and `CN-SUMMARY`.

## Paired mutation
`scripts/gates/cm_control_needle_required_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It collapses the `ABSENT` and `BLIND` reasons into one string and makes the evaluator accept an
unneedled zero; the first must flip `A3` to FAIL and the second `A2` — proving the gate distinguishes the two
defects and does not pass a certified-nothing instrument.

## Related scripts
- `scripts/lib/critical_blocker_gate.sh` — the acceptance seam `A5` checks.
- `scripts/gates/cm_instrument_trap_scan.sh` — applies this needle rule to its own scanner.
- `scripts/gates/cm_machine_evidence_at_every_gate.sh`, `cm_evidence_analyzer_self_validated.sh` — the evidence
  chain this rule underpins.
- `Constitution.md` §11.4.201, §11.4.273 — the anchors.

## Last verified
2026-12-18 — `bash scripts/gates/cm_control_needle_required.sh --reader scripts/lib/critical_blocker_gate.sh` → exit `1`. The acceptance seam is readable and `A5` is a certified FAIL: A5 counts only non-carrier text inside the body of `cbg_validate_waiver` (seam-only needle `cbg_validate_(waiver)(\(|[[:space:]])`, count 2), and the body does not yet emit the refusal codes (owed wiring, `CON-PENDING-NEEDLE-GATES`):

```text
CN-VERDICT	CNR-A5-WIRED-AT-SEAM	FAIL	... (cbg_validate_waiver) never emits control_needle_ABSENT or control_needle_BLIND in non-comment code (0 matches, CERTIFIED by control needle ...)
CN-SUMMARY	CM-CONTROL-NEEDLE-REQUIRED	PASS=5 FAIL=1 BLIND=0 SKIP=0
```

Older run, 2026-12-04, before the seam existed in this tree: `A5` BLIND, `PASS=5 FAIL=0 BLIND=1`.
