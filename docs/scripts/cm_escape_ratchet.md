# cm_escape_ratchet.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:21:10Z |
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
Asserts **§11.4.238** (FR-043 / FR-044 / SC-008): reads the **discovery-channel ledger** and answers one question
per cycle — did the **automated** regime discover the defects, or did a human, operator, end-user or code-reading
agent find them first? Everything in the second group is an **escape**. The escape count is ratcheted against a
checked-in baseline, and an increase REFUSES.

Anchor: §11.4.238 — automated QA must be the *discoverer*; manual QA is meant to find **nothing new**.

The three ways this measurement can be gamed, and what stops each:
1. **Don't look.** A cycle where the manual pass never ran would record zero escapes and ratchet the baseline
   *down* — rewarding not looking. FR-044's false-null guard: `manual_qa_ran: false` is **no data point** and never
   lowers the baseline, not even under `--ratchet`.
2. **Narrow the definition.** Classifying escapes as `should_have_been_caught_by: none` would deflate the count
   invisibly. `none` rows are tallied **separately and always printed**, and `none` without a written justification
   is refused outright.
3. **Write your own record.** A producer grading its own escape is self-attestation. A row whose `authored_by` equals
   its `produced_by` is **refused** — the ledger is the verifier seam's to write (FR-043).

## Prerequisites
- POSIX `sh`, `awk`, `mktemp`. **No `jq`** — the ledger is parsed by an in-file scanner, so the gate has no
  dependency a host might lack.
- `--ledger` — discovery-channel JSONL, default `<repo>/docs/requests/discovery_channel.jsonl`.
- `--baseline` — baseline file, default alongside this script.
- `--cycle` — the cycle to evaluate (default: the last `cycle` row).

## Usage examples
```bash
# the release-gating check on the last recorded cycle
sh scripts/gates/cm_escape_ratchet.sh

# a specific cycle, terse
sh scripts/gates/cm_escape_ratchet.sh --cycle 2026-W49 --quiet

# explicit ledger and baseline, lowering the baseline if the count fell
sh scripts/gates/cm_escape_ratchet.sh --ledger docs/requests/discovery_channel.jsonl \
  --baseline scripts/gates/escape_ratchet_baseline.txt --ratchet

# golden-TRUE / golden-FALSE / negative-control self-validation
sh scripts/gates/cm_escape_ratchet.sh --selftest
```
Flags: `--ledger`, `--baseline`, `--cycle`, `--ratchet`, `--quiet`, `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS (count within baseline) **or** honest SKIP (baseline unset / no cycle recorded / no data point). |
| `1` | FAIL — a malformed or producer-authored row, or an escape **increase**. |
| `2` | Usage / unreadable input. |

A SKIP is exit `0`; read the verdict line (`SKIP` vs `PASS`) rather than the code alone.

## Edge cases
- **Baseline unset** → SKIP with reason `operator_decision_pending (§11.4.66)` — the initial baseline value is the
  operator's to set and the gate refuses to invent a gating metric (§11.4.201(8)). Measured 2026-12-04:
  ```text
  ESC-VERDICT	BASELINE	SKIP	operator_decision_pending (§11.4.66) — the initial baseline value is the operator's to set; the gate refuses to invent a gating metric (§11.4.201(8))
  ```
- **`manual_qa_ran: false`** → no data point; never lowers the baseline, even under `--ratchet`.
- **A row where `authored_by == produced_by`** → FAIL (self-attestation).
- **A `should_have_been_caught_by: none` row without justification** → FAIL; with justification, tallied separately
  and printed.
- **`--ratchet` is the only writing mode.** It rewrites the baseline's value line; `--selftest` writes only inside a
  `mktemp -d` it removes. Every other run is read-only.
- **Honest boundary (§11.4.6):** the gate measures **what was recorded**. It cannot see a defect nobody wrote down,
  so it proves the ratchet was respected — never that the escape set is complete (§11.4.118 discovery pressure is a
  separate job). Portability is asserted by construction: POSIX `sh`, parses under `sh -n` and `bash -n`, but no
  dash/busybox exists on this host, so dash-portability is not *proven*.

## Internal behaviour
1. Parses the arguments; unreadable input is exit `2`.
2. Selects the cycle (`--cycle`, else the last `cycle` row) and parses the ledger with the in-file scanner.
3. Validates each row: well-formedness, `authored_by != produced_by`, `none` justification present.
4. Classifies rows into discovered-by-automation vs escape; tallies `none` rows separately.
5. Applies the false-null guard (`manual_qa_ran: false` ⇒ no data point ⇒ no baseline movement).
6. Compares the escape count with the baseline; `--ratchet` lowers the baseline only on a real data point with a
   lower count.
7. Emits `ESC-VERDICT` line(s) plus the summary/verdict.

## Paired mutation
`scripts/gates/cm_escape_ratchet_mutation_test.sh` is the §1.1 paired mutation and the file the release suite invokes.
It records a producer-authored row (must FAIL), a `manual_qa_ran: false` cycle presented as a baseline-lowering data
point (must be refused), and an escape increase (must refuse) — proving all three gaming channels are closed.

## Related scripts
- `docs/requests/discovery_channel.jsonl` — the discovery-channel ledger (consumer-owned data, §11.4.35).
- `scripts/gates/cm_zero_findings_monotone_ratchet.sh` — the same ratchet pattern over the findings ledger.
- `scripts/gates/cm_every_finding_closed_or_tracked.sh` — disposition discipline for findings.
- `Constitution.md` §11.4.238, §11.4.66, §11.4.201, §11.4.118 — the anchors.

## Last verified
2026-12-04T19:21:10Z — `bash scripts/gates/cm_escape_ratchet.sh` → exit `0`, honest SKIP because no initial baseline
has been set by the operator:

```text
ESC-VERDICT	BASELINE	SKIP	operator_decision_pending (§11.4.66) — the initial baseline value is the operator's to set; the gate refuses to invent a gating metric (§11.4.201(8))
```
