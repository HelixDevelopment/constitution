# cm_commit_docs_exists — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |
| Anchor | §11.4.22 |
| Script | `scripts/gates/cm_commit_docs_exists` |

## Overview

Asserts that the project provides a LIGHTWEIGHT doc-sync commit path — a wrapper distinct from the full-tree commit wrapper that stages, commits and pushes ONLY the status-tracking doc set — and that the wrapper carries the eight invariants §11.4.22 states.

## Checks

- **I1** the wrapper exists and is executable\n- **I2** its operator guide exists (`docs/scripts/<wrapper>.md`, §11.4.18)\n- **I3** the full-tree wrapper exists and advertises the declared delegation flag\n- **I4** the doc-set enumeration lists at least the declared minimum of entries\n- **I5** the wrapper never uses `git add -A` / `-all` / `.` (§11.4.22(2))\n- **I6** the wrapper takes its own flock, disjoint from the full-tree wrapper\n- **I7** nothing-to-commit exits 3, informational rather than an error\n- **I8** the export-regeneration pipeline runs before staging

## Edge cases

- Invariants I2 and I4–I8 are properties OF the wrapper, so they are only EVALUABLE once it exists. With no wrapper the gate reports I1 and I3 only; reporting the rest would triple-count one missing file, and a fixed total would overstate how much was checked.\n- The baseline carries a count AND the invariant IDs already accepted as unmet. An unmet ID outside that set is a REGRESSION even when the count did not grow — a count-only ratchet lets one invariant rot while another improves.\n- `--strict` ignores the baseline and demands all eight.

## Honest boundary

Proves the eight invariants hold as stated. It does not prove the wrapper actually commits the right bytes at run time — that is the wrapper own test. A project with no wrapper FAILs `--strict`, by design: the anchor is a mandate, not a preference.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding §11.4.96).

The gate prints a single machine-readable verdict line so a caller parses that rather than an exit code alone.

## Usage

```
bash scripts/gates/cm_commit_docs_exists [--root <dir>] [--help]
```

`--help` prints the in-source header. Every path is consumer DATA (§11.4.35).

## Prerequisites

bash; the files the declaration names. No network, no device, read-only.

## Related

- Paired §1.1 mutation test: `scripts/gates/cm_commit_docs_exists_mutation_test.sh`
- §11.4.22 (the anchor enforced)
- §11.4.201(1)/(4)/(6) (dual guard, conservative default, no FALSE-NULL)

