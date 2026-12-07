# test_gate_determinism_red.sh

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

T155 RED test (SpecKit-004 "fast-dev-cycles", Phase 9 / User Story 7; `plan.md` T-G07; `spec.md` FR-021, SC-008).

Task line (`tasks.md` T155, verbatim): *"[P] [US7] [TDD] [SUBAGENT] RED test
constitution/scripts/fastcycle/tests/test_gate_determinism_red.sh (golden-bad: a gate embedding a timestamp in its
body FAILs the double run; golden: a canonical-body gate passes) (plan T-G07; FR-021, SC-008)"*.

FR-021: *"Given the same repository state, the recursive verification and every gate MUST return byte-identical
output on two consecutive runs."*

**The gap, verified directly (2026-09-30, control-needle-proven — §11.4.201(7)(b) / §11.4.273, never assumed):**

- **(a) The generic single-command primitive already exists and is GREEN.** `fc_common.py determinism-check -- CMD...`
  runs an arbitrary command twice (the command writes its JSON doc to `$FC_OUT`), hashes each run's **canonical
  body** (schema + body, excluding `run_meta`/`body_hash` per `common-conventions.md` C-002) and exits `0` stable /
  `1` on a `body_hash` or rc mismatch (diff printed) / `3` self-test failed / `4` no honest verdict. Presence was
  confirmed via `grep -n determinism-check lib/fc_common.py` (the `cmd_determinism()` function, the
  `add_parser("determinism-check")` wiring and the dispatch table), and it is already exhaustively tested by
  `test_fc_common_red.sh`. **This file therefore does not reinvent that primitive** (§11.4.227
  reuse-not-reinvention) — Section B invokes it directly, for real, as its own non-vacuous reference computation.
- **(b) What genuinely does not exist is the SWEEP** across "the verifier and every new gate" that T-G07's Work line
  and `tasks.md` T160 describe. No file anywhere under `constitution/scripts/fastcycle/` matches
  `*determinism_sweep*` or `*gate_determinism*` (`grep -rln` over the whole fastcycle tree: zero hits besides this
  file and the existing per-command `determinism-check` support), and `qa-results/fastcycle/us7/determinism/` does
  not exist (only `us7/red/` does) — consistent with T160 never having run.

## Prerequisites

- `bash`, `python3`, `git`.
- A usable `TMPDIR` (`mktemp -d`, else `exit 2`).
- `lib/fc_common.py` present and GREEN — Section B depends on the real primitive, not a copy.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_gate_determinism_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every section held. |
| `1` | At least one section failed. |
| `2` | The scratch directory could not be created. |

The `0`/`1`/`3`/`4` values that appear **inside** the file are the **observed exit codes of
`fc_common.py determinism-check`**, asserted as data:

| `determinism-check` code | Asserted meaning |
| --- | --- |
| `0` | stable — the golden case (`gate_good_canonical.sh` is genuinely DETERMINISTIC) |
| `1` | body_hash mismatch — the golden-bad case (`gate_bad_timestamp.sh` is genuinely NONDETERMINISTIC, mismatch reported) |
| `3` | self-test failed |
| `4` | no honest verdict |

Reading a `3`/`4` in this file's transcript as the suite's own failure class is wrong; the suite itself only emits
`0`/`1`/`2`.

## Internal behaviour

- **Section B is the reference computation**: it invokes the **already-landed** `fc_common.py determinism-check`
  against two toy gates and requires exactly the recorded outcomes — `gate_good_canonical.sh` must be deterministic
  (`exit 0`), `gate_bad_timestamp.sh` must be non-deterministic (`exit 1`, with the body_hash mismatch reported).
  Using the real primitive means the reference cannot drift from the thing being swept.
- The **timestamp-in-body** fixture is the canonical golden-bad: a gate whose body output embeds a timestamp differs
  between two runs for a reason that has nothing to do with repository state, and the fix is to remove it from the
  **canonical body** — not to loosen the comparison.
- The sweep tool is expected to **reuse** `fc_common.py determinism-check` per gate, never to reimplement its
  process management. The absent-tool assertion therefore targets the *sweep*, not the primitive.
- The recorded `qa-results/fastcycle/us7/determinism/` absence is part of the evidence: it is checked as a
  filesystem fact, so the claim "T160 never ran" is measurable rather than inferred from a task line.

## Edge cases

- The file's RED polarity depends on the **sweep** being absent, not the primitive. If someone builds a partial sweep
  under a different path, the `grep -rln` needles stop matching and the absence finding becomes false — the
  documented needle paths are the guard.
- A non-deterministic gate whose output differs only in `run_meta` is correctly **stable**: `run_meta` is excluded
  from the canonical body by design (C-002), and that exclusion is what makes the comparison meaningful — hashing
  `run_meta` would make every run look different.
- `gate_bad_timestamp.sh` must actually be non-deterministic; a timestamp with second granularity that does not
  advance between two fast runs would make the golden-bad fixture stable and the row would fail for fixture reasons.
  The recorded `exit 1` is what proves it flipped on this host.
- `UNCONFIRMED:` whether the sweep, once implemented, will apply the same canonical-body exclusion to gates that do
  not emit `fc_common`-style JSON documents — the primitive's contract assumes a JSON doc at `$FC_OUT`.

## Related scripts

- `scripts/fastcycle/lib/fc_common.py` — the `determinism-check` primitive this file reuses.
- `scripts/fastcycle/tests/test_fc_common_red.sh` — the exhaustive regression suite for that primitive.
- `scripts/fastcycle/gates/lib/` — where a `determinism_sweep` would live (does not exist yet).
- `scripts/fastcycle/tests/fixtures/` — `gate_good_canonical.sh` and `gate_bad_timestamp.sh`.
