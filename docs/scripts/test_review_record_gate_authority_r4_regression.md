# test_review_record_gate_authority_r4_regression.sh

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

T048 restart, independent review **round 4**, area V3
(`docs/qa/t048_restart_round4_20261008/V3_review_record.md`) — structural round 4 of `R_max` 5
(§11.4.276(E)). Three same-class recurrences, each closed by replacing a structure rather than patching a
member:

- **R4-F1** — class *"the tier is rated on principals the producer controls"* (R2-F3, R3-F1, R4-F1).
  Capability is now a **POSITIVE ALLOWLIST**: every inode of the store must be owned by an
  operator-declared evidence-owner uid (`--evidence-owner-uid`) that is a passwd account, neither producer
  nor runner, and in **no** subordinate-id range; nothing else (but root) may write or replace any of it.
  The reviewer's actual attack — `chown` the forged tree to one of the user's own subordinate uids with
  `podman unshare chown` — is reproduced here and must now yield `instance`.
- **R4-F2** — class *"the gate trusts supplied fields to pick the record that counts"* (R1-B1, R2-F1,
  R3-F2, R4-F2). Backfill rows can only ADD blockers; the live chain of a batch is decided from live units
  only; the tier covers the WHOLE store.
- **R4-F3** — isolating cases for the reviewer's mutations R4-A/D/F/H (R4-E/I were already killed;
  R4-B/R4-C target structures this round replaced).
- **m1** — an unlistable sub-directory (`chmod 000`) is exit `4`, never skipped.

## Prerequisites

- `bash`, `python3`, the real `review/review_record.py`, `lib/review_record_genuine.sh`.
- `podman` for the subordinate-uid legs (`podman unshare chown`), and the host's REAL `/etc/subuid`.
- A scratch base that is **not** under a home directory for the all-root-owned-chain legs; without it
  those legs cannot run and are SKIPPED rather than faked.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_gate_authority_r4_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks pass and nothing skipped. |
| `1` | Any check failed. |
| `2` | Scratch dir unusable. |
| `77` | Every check that ran passed, but at least one proof leg SKIPPED (`SKIP reason=proof_legs_skipped`): SKIP, never PASS. |

`FAIL` is tested before `SKIPPED`, so a run with both a failure and a skip exits `1` — a skip never
excuses a failure.

## Internal behaviour

- The in-process cases call the real module's own `_store_tier` / `_path_tier` on REAL files with REAL
  owners; `podman unshare` creates genuine subordinate-uid ownership and the host's real `/etc/subuid` is
  read, never synthesised.
- `ranges` / `getpw` are injected **only** to isolate one sub-clause at a time (unit level,
  §11.4.27(A)). The CLI never accepts them, so this injection cannot become a production bypass.
- CLI cases drive `record`, `backfill` and `gate` end to end; nothing re-implements gate logic
  (§11.4.276(D)).
- The unlistable-sub-directory case (`chmod 000`) proves an unreadable store is exit `4` rather than being
  silently walked past.

## Edge cases

- **The whole R4-CAP family skips on a typical developer host**: `TMPDIR` under a home directory means no
  directory with an all-root-owned chain exists, so R4-CAP1..R4-CAP7 are SKIPPED and the suite exits `77`.
  That gap is exactly why `test_review_record_store_tier_all_entries_regression.sh` was written — it needs
  neither `podman` nor a root-owned chain.
- `chmod 000` on a directory is not enforced for root, so a run as root cannot exercise m1.
- The subordinate-uid range check reads the host's `subuid` database; a container without one makes the
  case undecidable.

## Related scripts

- `test_review_record_store_tier_all_entries_regression.sh` — the dependency-free replacement coverage for
  the cases that skip here.
- `test_review_record_gate_authority_r3_regression.sh` — the round whose capability structure this one
  replaced.
- `test_review_record_resolution_ground_truth.sh` — the kernel-oracle suite that validates
  `_resolution_chain`, the primitive the tier stands on.
- `test_review_record_guard_table.sh` — binds these guards to their isolating cases and mutants.
