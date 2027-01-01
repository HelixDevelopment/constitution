# test_review_record_store_tier_all_entries_regression.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2027-01-01T14:30:00Z |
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

CON-033 round 2, review I4: the store tier (`_store_tier` in `review/review_record.py`) must cover **EVERY**
entry of the evidence store — sub-directories and non-record files, not only `*.json` records (guard
`G-T-STORE-ALL-ENTRIES`, reviewer mutant R4-C "store tier from records only").

**Why a separate suite.** The R4-CAP cases of
`test_review_record_gate_authority_r4_regression.sh` do kill R4-C, but they need `podman unshare` **and** a
writable directory whose whole chain is root-owned; with `TMPDIR` under a home directory (as on the reviewer's
and the fixer's host) there is none, R4-CAP1..7 are SKIPPED, and R4-C survived every suite. This suite needs
neither: it calls the real module in-process with an injected runner uid, so the evidence owner can be the uid
that created the files, and it makes an entry foreign-writable with `chmod` (no `chown`).

## Prerequisites

- `bash`, `python3`, the real `review/review_record.py`.
- No `podman`, no `setfacl`, no root: everything is `chmod`-based, and the file notes it is **not** one of the
  suites the sub-clause kill ledger hashes, so adding it does not make that ledger stale.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_store_tier_all_entries_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case held and the store's modes were restored (`N2`). |
| `1` | Any case failed. |
| `2` | Scratch/setup error (4 occurrences guard the tool, the module import, and the temp base). |
| `77` | SKIP — the `TMPDIR` chain above the scratch dir has a group/other-writable ancestor, so the capability controls cannot hold (prints its own `SKIP: the chain above … reason=topology_unsupported` line). Only when the independent chain checker answered exactly `0`. |

The chain checker must answer exactly `0` or `1`; any other answer (a crash, an empty or junk answer) is a FAIL (`N:`), never a skip (covered by `S1`-`S3` of `test_review_record_skip_status_red.sh`).

As with its siblings the suite ends with `[ "$FAIL" -eq 0 ]`, so `0`/`1` come from that expression.

## Internal behaviour

| Case | Setup | Expected |
| --- | --- | --- |
| **N** | every entry owner-only (needle) | `capability` — without it every `instance` below would prove nothing |
| **E1** | a group-writable NON-record file (an archive) | `instance`, naming that file |
| **E2** | a group-writable SUB-DIRECTORY holding a record | `instance` |
| **E2b** | a group-writable **empty** sub-directory (a drop box) | `instance` — only the walk over directories can see this |
| **E3** | an other-writable file with no extension | `instance` |
| **E4** | control: a group-writable `*.json` record | `instance` too |
| **L1** | a group-writable ledger | `instance`, naming the ledger |
| **L2** | an absent ledger | `instance` (does not resolve), naming it |
| **L3** | a ledger resolving to another uid's file (a symlink to root-owned `/etc/passwd`) | `instance` |
| **D1** | a sticky, other-writable `--records` dir whose entries are all owner-owned | `instance`, naming the records directory — only the records directory as a leaf of its own sees this (RVM-B2) |
| **N2** | after all cases | `capability` again — proves every mode was restored |

The `L1`–`L3` cases exist because the two ROOTS of the store (`paths = [records_dir, ledger_path]`, guard
`G-T-STORE-ROOTS`) were previously proven only by R4-CAP5, which skips; reviewer mutant RVM-B (ledger dropped
from `paths`) survived every suite.

## Edge cases

- `L3` depends on `/etc/passwd` existing and being root-owned; on a system without it the case cannot be built
  and reads as a FAIL rather than a SKIP.
- `chmod`-based foreign writability is a weaker model than a real foreign owner: a guard that checks ownership
  only (and ignores mode) can pass these cases wrongly. The `podman`-based r4 suite is what covers real
  ownership, and it is the one that skips.
- `N2` is the only proof that the suite leaves the store as it found it; a FAIL there means a mode leaked into
  a later case, not that the tier is wrong.

## Related scripts

- `test_review_record_gate_authority_r4_regression.sh` — the `podman`-dependent tier suite this one exists to
  complement.
- `test_review_record_store_tier_noncanonical_tmpdir_red.sh` — runs THIS suite under a non-canonical TMPDIR.
- `test_review_record_resolution_ground_truth.sh` — the kernel-oracle validation of `_resolution_chain`.
