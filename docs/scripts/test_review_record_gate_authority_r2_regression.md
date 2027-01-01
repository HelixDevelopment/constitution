# test_review_record_gate_authority_r2_regression.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2027-01-01T10:32:29Z |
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

T048 restart, independent review **round 2**, area V3
(`docs/qa/t048_restart_round2_20261008/V3_review_record_gate_authority.md`). Regression suite for the
defect class **"the gate lets a producer obtain COVERED for its own work at ordinary seams"** in
`review/review_record.py`.

The class members are enumerated per §11.4.276(C) and each has a case below:

| Member | Attack | Cases |
| --- | --- | --- |
| P1 | replay of a genuine reviewer GO onto a different batch/change set | F1, m1 |
| P1x | the binding fields themselves: `batch_id`, `change_ids`, `round` (mandatory, integer, non-bool), `review_base`/`review_head` (commit-shaped, equal to the record's copies and the batch's declaration) | F1, N8 |
| P2 | an invented/unfinished dispatch authenticating through the ledger | m4 |
| P3 | a reviewer NO-GO bypassed by another batch listing the same change | F2 |
| T | the independence tier | F3, N1, N2 |
| S | remaining single-condition guards (precheck batch binding, gate-side producer==reviewer, record-vs-evidence consistency) | N4, N11, N6, N12, m3 |

For P2 the rule is exact: only `dispatched -> complete` ledger rows authenticate; crashed, failed and
in-flight-latest never do; each row carries exactly one §11.4.182 label and every row of a dispatch must
name the same designated model/effort.

For T (revised V3 round 3, R3-F1): neither the PRODUCER uid nor the uid running `gate` may own, write or
replace the evidence — the round-2 version trusted the declared producer uid alone, so a single-uid
producer passing a foreign uid obtained capability.

## Prerequisites

- `bash`, `python3`, the real `review/review_record.py`, `lib/review_record_genuine.sh`.
- `setfacl` for the ACL legs; without it those legs SKIP and the suite exits `77`.
- An owner-only `TMPDIR` ancestor chain for the tier legs `T` and `T-ACL`: when the chain above the scratch dir has a
  group/other-writable ancestor (checked by an independent chain checker that must answer exactly `0` or `1`;
  anything else, for example a crash, is a FAIL), leg `T` still requires the tier result to be `instance` in all eight
  rows (a fail-open result is a FAIL) and only its capability control is the SKIP, and `T-ACL` is a SKIP
  (`reason=topology_unsupported`, suite exit `77`).
- Real file ownership matters: the tier cases call the real module's own `_path_tier` in-process on real
  files with real modes and owners — no `os.geteuid` substitution and no re-implemented logic.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_gate_authority_r2_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks pass and nothing skipped. |
| `1` | Any check failed. |
| `2` | Scratch dir unusable. |
| `77` | Every check that ran passed, but ≥ 1 proof leg SKIPPED (named on its `SKIP:` line): SKIP, never PASS. Causes: no `setfacl`, no `nobody`/`daemon` account, running as root, or a non-owner-only `TMPDIR` chain (legs `T`, `T-ACL`). |

Ordering detail that matters: the suite tests `FAIL` **before** `SKIPPED`
(`[ "$FAIL" -eq 0 ] || exit 1` then `if [ "$SKIPPED" -gt 0 ]; then … exit 77`). A suite with both a real
failure and a skip reports `1` — the honest reading, since a FAIL is never excused by a skip.

## Internal behaviour

- The forged-record cases edit the real artifacts `record` wrote and **re-hash them exactly as an attacker
  would**, then run the real gate; a forgery that would be caught by an incidental parse error is not
  counted as a good case.
- The tier cases call the module's own tier function in-process (round 4: `_path_tier`) rather than
  shelling out, because the CLI exposes no way to select a tier.
- `rr_record`/`rr_gate` wrappers come from `lib/review_record_genuine.sh`, so the genuine-record path is
  identical here and in the sibling rounds.
- Cases labelled `N*` are single-condition guards that had no isolating case in earlier rounds; `m*` are
  the reviewer's mutants adopted verbatim.

## Edge cases

- Without `setfacl`, `T-ACL` skips and the whole suite degrades to `77` — so a CI job that requires `0`
  will read a partially-covered run as broken.
- The tier result depends on the host's real ownership of the scratch tree; a TMPDIR under a home
  directory (the reviewer's and fixer's own host) yields `instance` for reasons the case never intended,
  which is why `test_review_record_store_tier_all_entries_regression.sh` exists to cover the same guards
  without `podman` or root-owned chains.
- Round 3 replaced the round-2 capability structure; these cases still hold but exercise it indirectly.

## Related scripts

- `test_review_record_store_tier_all_entries_regression.sh` — the dependency-free replacement coverage for
  the tier/root guards (R4-C, RVM-B) that skip here.
- `test_review_record_gate_authority_r3_regression.sh` / `_r4_regression.sh` — the structural rounds that
  replaced the decision structure.
- `test_review_record_gate_authority_mutations.sh` — mutates the guards these cases isolate.
