# test_handoff_red.sh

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

T125 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 5) for `orchestration/handoff.py` `write` / `validate`
(T133's own, separate, later implementation task), per `plan.md` T-B04 and contract
`contracts/agent-registry-and-handoff.md` clauses **HO-001** (write) and **HO-002** (partial-artefact
re-hash-and-flag).

`tasks.md` T125's own task line, as committed at HEAD when the test was authored (2026-09-30): *"RED test
constitution/scripts/fastcycle/tests/test_handoff_red.sh with fixtures
constitution/scripts/fastcycle/tests/fixtures/handoff/ (a killed fixture agent leaves no handoff; golden: record
round-trips; golden-bad: artefact hash not matching disk is flagged; negative control — the CT-5 addition: a partial
artefact legitimately re-written with its recorded hash updated validates PASS)"*.

**Honest note (§11.4.6):** T133's own task line calls the subcommand `validate`; the contract's Components section
names the same subcommand `verify` (*"`handoff.py write|verify|resume-check ...`"*; HO-002: *"verify re-hashes them
and exits 1 on any difference"*). Both names are used **verbatim**, so no wording is invented: `validate` in the
file's own prose and derivation function names (tasks.md's and this dispatch's wording), `verify` when quoting the
contract clause. The dormant real-tool invocation block at the bottom tries the subcommand literally named
`validate` (T133's own task-line wording) — if T133 lands under the name `verify`, that block needs the rename, and
the header says so rather than leaving the reader to discover it.

## Prerequisites

- `bash`, `python3`, `git`.
- `fixtures/handoff/` — the killed-agent fixture, the round-trip record, the hash-mismatch artefact, and the partial
  artefact for the CT-5 negative control.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_handoff_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held. |
| non-zero | At least one check failed; the file's final statement is `exit $fail`. |

`$fail` is the **failure count**, not C-001's `1` — so two failures exit `2` (C-001 usage/config) and three exit `3`
(C-001 self-test failed). Read the status as zero/non-zero. There is no `4`/BLIND path, so an unreadable fixture is a
plain failing assertion.

## Internal behaviour

- **Four fixture classes**, one per clause of the task line. The first — *a killed fixture agent leaves no handoff* —
  is a **negative** assertion about absence, which is the class most easily satisfied accidentally: a `find` that
  returns nothing because the fixture was never created looks identical to a record correctly not written. The
  fixture therefore must genuinely simulate the kill.
- **Golden round-trip**: a record is written and read back, asserting content equality rather than mere successful
  exit.
- **Golden-bad**: an artefact hash that does not match disk is **flagged** — the re-hash is performed against the
  file, not against a stored value.
- **CT-5 negative control**: a partial artefact that is **legitimately re-written with its recorded hash updated**
  must **PASS**. This is the false-positive guard for HO-002: re-hashing and flagging must not refuse a legitimate
  partial-artefact change, or every partial write becomes a defect report.
- Separate derivation function names for `validate` vs `verify` keep the two wordings from being silently merged —
  the same finding pattern this project records elsewhere as an anchor-number collision, applied to a subcommand
  name.

## Edge cases

- The `validate` / `verify` naming discrepancy is **unresolved by design**. The file's dormant invocation block
  tries `validate`; a T133 implementation under `verify` leaves that block unreachable, so the RED baseline would
  stay red for a naming reason rather than a behavioural one.
- The "killed agent leaves no handoff" assertion proves absence **for that fixture**. A handoff written to a
  different path than the fixture inspects is not covered.
- `UNCONFIRMED:` whether HO-002's re-hash covers artefacts whose `mtime` changed but whose bytes did not — the
  contract clause speaks of hashes, and the fixtures pin hashes.
- `exit $fail` count semantics as in the rest of this tree; the C-001 `2`/`3` meanings are shadowed.

## Related scripts

- `scripts/fastcycle/tests/test_handoff_i4_regression.sh` — the round-1 `I4` guard on `resume-check` failing open.
- `scripts/fastcycle/tests/test_handoff_r6_regression.sh`, `_r7_`, `_r8_`, `_r9_`, `_r11_` — the subsequent
  per-round guards.
- `scripts/fastcycle/orchestration/handoff.py` — the tool this RED baseline targets.
- `specs/004-fast-dev-cycles/contracts/agent-registry-and-handoff.md` — HO-001, HO-002.
