# cm_every_finding_closed_or_tracked.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:18:50Z |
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
Asserts **§11.4.261(D)**: every finding in the zero-findings ledger is either **CLOSED** (with `mitigation_evidence`)
or **TRACKED** (with `tracker_ref` **and** `mitigation_evidence`). A persisted `open` row, or any row with no
disposition at all, is the silent-absorption bluff the anchor forbids. A tracked finding is where §11.4.197's
completion obligation attaches; a closed one must carry evidence at the defect layer (§11.4.226).

## Prerequisites
- `bash`, `grep`, `sed`.
- `--root` — project root (default `$CONSUMER_ROOT`, else `.`); the only environment variable read.
- `--ledger` — JSONL findings ledger, default `docs/findings/zero_findings_ledger.jsonl` — deliberately the **same
  path** `cm_zero_findings_monotone_ratchet.sh` reads, so the two gates audit one ledger, not two.
- Read-only; nothing is written.

## Usage examples
```bash
# the release-gating check
bash scripts/gates/cm_every_finding_closed_or_tracked.sh

# a different project root
bash scripts/gates/cm_every_finding_closed_or_tracked.sh --root /path/to/project

# an explicit ledger
bash scripts/gates/cm_every_finding_closed_or_tracked.sh --root /path/to/project \
  --ledger docs/findings/zero_findings_ledger.jsonl
```
Flags are `--root` and `--ledger`. No `--quiet`, no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Ledger absent/empty (vacuous clean state) **or** every row is `tracked` with both fields or `closed` with evidence. |
| `1` | At least one row is `open`, has an unrecognised/missing `status`, or is `tracked`/`closed` missing a required field. |
| `2` | Environment error — root not found. |

## Edge cases
- **An absent or empty ledger PASSES vacuously**, and that is deliberate: a genuinely clean "zero findings
  outstanding" ledger is the **target state** §11.4.261 aims at, not a bluff. The mechanism's existence is
  `cm_zero_findings_audit_sweep.sh`'s assertion, not this one's.
- **`status` is a closed set `{tracked, closed}`.** Any other value — including `open` — FAILs naming the offending
  `finding_id`. There is no implicit "wip" state.
- **A row that does not parse** (no `status` field) FAILs rather than being skipped.
- **Honest boundary (§11.4.6):** this gate checks the ledger's **own internal disposition discipline**. It does not
  verify that the cited `tracker_ref` exists in the tracker system, nor that the `mitigation_evidence` path is real
  or supports the claim. Those deeper checks are the consuming project's to layer on.

## Internal behaviour
1. Resolves `--root` and `--ledger`; a missing root is exit `2`.
2. If the ledger is absent or empty, PASS.
3. For each JSONL row: require a `status` field in `{tracked, closed}`; a `tracked` row needs non-empty `tracker_ref`
   **and** non-empty `mitigation_evidence`; a `closed` row needs non-empty `mitigation_evidence`.
4. Prints one `OK`/`FAIL` line per offending finding plus `SUMMARY ... checked=<n> fail=<n>` and the banner.

## Paired mutation
`scripts/gates/cm_every_finding_closed_or_tracked_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It adds an `open` row and a `tracked` row missing `tracker_ref`, requiring this gate to FAIL
on both — proving the disposition check is not a presence-only pass over an existing file.

## Related scripts
- `scripts/audit/zero_findings_sweep.sh` — the sweep that emits the ledger.
- `scripts/gates/cm_zero_findings_monotone_ratchet.sh` — the count-ceiling half, reading the same ledger.
- `scripts/gates/cm_zero_findings_audit_sweep.sh` — the mechanism-existence half.
- `scripts/gates/cm_escape_ratchet.sh` — the §11.4.238 escape ratchet over a different ledger.
- `Constitution.md` §11.4.261, §11.4.197, §11.4.226, §11.4.6 — the anchors.

## Last verified
2026-12-04T19:18:50Z — `bash scripts/gates/cm_every_finding_closed_or_tracked.sh` → exit `1` on this checkout, a
live measurement of outstanding disposition debt:

```text
CM-EVERY-FINDING-CLOSED-OR-TRACKED: SUMMARY ledger=.../docs/findings/zero_findings_ledger.jsonl checked=1311 fail=568
CM-EVERY-FINDING-CLOSED-OR-TRACKED: FAIL — 568 finding(s) not properly dispositioned (§11.4.261)
```
