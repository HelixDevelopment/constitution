# test_consumer_audit_red.sh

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

The T167 RED test for `consumers/audit.py` — SpecKit-004 "fast-dev-cycles", Phase 10 / User Story 8, plan
T-G04, FR-024, SC-010. Binding contract is *not* invented here: it is
`specs/004-fast-dev-cycles/contracts/consumer-audit-and-migration.md` **CA-010 (report count) … CA-012
(read-only)**, and the suite exercises exactly those rows.

Three claims, matching its sections:

- **(A)** the tool is genuinely absent today — a measured control needle (§11.4.6): at authoring time
  `scripts/fastcycle/consumers/` held nothing but `.gitkeep`.
- **(B)** the mechanism CA-011's "constitution pointer distance" rests on —
  `git -C constitution rev-list --count <gitlink>..HEAD` against a **real, non-trivially-behind** local
  consumer checkout — is sound on this host, proven by a real git invocation and **re-measured live, never
  hardcoded**, so the file self-flips GREEN as the project's own history grows.
- **(C)** once T-G04 lands, invoking the real tool against the 3-project fixture
  `fixtures/consumer_audit/consumers_3.json` produces the CA-010 report count and CA-011 behind count the live
  measurements predict — **and never mutates the audited checkouts** (CA-012).

Most of the file's 1346 lines are not cases but a mutation harness: `f_mutant` and `f_pair` copy the tool,
substitute one unique anchor, and require the mutated copy to fail where the real one passes.

## Prerequisites

- `/bin/sh`, `python3`, `git`, `mktemp`.
- A **local consumer checkout that is genuinely behind** its recorded gitlink. The suite measures that distance
  rather than asserting a number, so a fully up-to-date checkout makes the Section B claim vacuous while still
  reporting `ok`.
- `fixtures/consumer_audit/consumers_3.json`, and a scratch audits/migrations tree the suite writes under its
  own fixture directory (`$F_DIR/aud`, `$F_DIR/<case>.sum`).
- Optional but meaningful: a `--reviews` archive directory. Round 6 (I5) added the flag; Round 9 (I2) made
  `review_ref_verification` disclose `verified` only when `--reviews` is supplied.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_consumer_audit_red.sh
```

```bash
# the two subcommands the contract fixes, invoked the way the suite invokes them
python3 scripts/fastcycle/consumers/audit.py audit   --consumers consumers_3.json --out /tmp/a.json
python3 scripts/fastcycle/consumers/audit.py summary --consumers consumers_3.json \
  --audits aud --migrations mig.json --out /tmp/s.json --reviews reviews/
```

No flags of its own and no environment variables are documented in the header. `$5` of the internal helper
(the `--reviews` directory) is optional and "omitted by every existing caller (unchanged CLI contract)".

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held: `== Summary: ok N / NOT ok 0 ==`. |
| `1` | Any `FAIL` recorded (`FAIL -gt 0` at the tail). On a tree without `audit.py` this is the expected result — the tool-invocation checks cannot find their subject. |

Caller-relevant points:

- **`2` is used, but only by the harness.** `f_mutant`'s embedded Python exits `2` when the anchor it must
  replace does **not** occur exactly once (`if s.count(a) != 1: sys.exit(2)`). That is a *self-test* refusal —
  the mutation could not be built — and it is reported as a failed check, never as a verdict on the tool. It
  is not C-001's "usage/config" row and it is not the SUT's code.
- One embedded fixture assertion exits with a **message only** (`sys.exit('fixture precondition violated:
  backup_marker.path exists on disk')`), i.e. a non-zero status with no numeric code the shell can classify.
- The suite never emits `3` or `4`, and it does not distinguish "the SUT was BLIND" from "the SUT was wrong" —
  any unexpected SUT `rc` is folded into one `bad` line that quotes it, so the number survives only in stdout.
- Two opposite polarities live in this file: `exit 0` is the *correct* answer for CA-012's read-only proof and
  for the negative controls, while `exit 1` naming a missing id is the correct answer for a tainted
  enumeration. A log reader must not treat every `1` as a harness failure.

## Internal behaviour

- `f_run` invokes `audit.py summary` with `--consumers`, `--audits`, `--migrations`, `--out` and the optional
  `--reviews`, capturing `F_RC`; `f_get` then extracts one value from the emitted `.sum` JSON with `eval`ed
  Python expressions, so a case can assert a nested field without a bespoke parser.
- `f_mutant` writes `$F_DIR/mut_<label>.py` from the real tool with **exactly one** anchored textual
  substitution, and sets `F_MUT_OK`; `f_pair` runs the real and the mutated copy against the same fixture and
  requires them to disagree. A mutation that cannot be built fails the case rather than being skipped.
- **E4 negative control (§11.4.201(1))**: a *complete* enumeration with 19 valid closed-set records must give
  `coverage 1.0`, `coverage_trusted=true`, exit `0` — proving the new checks do not refuse a genuinely complete
  run. Without this the suite would be a false-positive engine.
- **F15 guard-viability**: with the force removed, omitting `--reviews` leaves `coverage_trusted=true` on an
  unverified `review_ref`, which is precisely what F15 exists to catch — the check is validated by reproducing
  the bug it guards.
- Read-only safety (CA-012) is proven by hashing/inspecting the audited checkout before and after, not by
  reading the tool's source.

## Edge cases

- **Anchor fragility is systemic.** Every mutation is an exact-string match against `audit.py`; a rename or
  reformat inside the tool turns several cases into "anchor may have changed" failures that look like product
  regressions. The failure text says so, but a status-only reader cannot tell the difference.
- **Section B's live measurement makes the case host-dependent** — the file's stated purpose for that is to
  avoid rotting, and its cost is that the expected number is unknown before the run.
- **Not covered:** what the tool does when the same project appears in two sources with conflicting gitlinks
  *and* no closed-set record (only the `e-org/p00` conflicting/uncovered/`coverage_trusted=false` shape is
  exercised), and any behaviour on a shallow clone.
- Producer ≠ verifier is explicit in the header: this file authors the RED test and `consumers_3.json` only; it
  never implements `audit.py` (T-G04/T171) and never fabricates a tool-invocation result.

## Related scripts

- `scripts/fastcycle/consumers/audit.py` — the tool under guard (T-G04).
- `test_consumer_enumerate_red.sh` — the upstream producer of the consumer list this tool audits; note it asserts
  SUT exit `5`, which audit's contract has no equivalent of.
- `test_consumer_migrate_red.sh` — the third member of the consumer-audit family, same harness idiom
  (`f_mutant` over exact anchors) at four times the size.
- `docs/scripts/fc_common.md` — the C-001 table this suite's `0`/`1` expectations follow.
