# precheck.sh — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28 |
| Status | active |

## Overview

Run the mechanical checks a reviewer should never have to find by eye, for one head, and write a receipt bound to that head. The delivery engine refuses to record a review for a head without a green receipt.

Tools: `scripts/review/precheck.sh` (thin dispatcher), `scripts/review/lib/precheck_run.py` (the checks and the receipt), `scripts/hooks/guard-review-precheck.sh` (reviewer-dispatch guard, shipped and not registered). Plan: work package S3 of the review-speed plan v3. Task guide: [precheck receipt guide](../guides/precheck_receipt_guide.md).

## Usage

```
precheck.sh run    --base REV [--head REV] [--repo DIR] [--protocol old|v3]
                   [--class-inventory PATH --scope-manifest PATH] [--size-target N]
                   [--pack auto|off|require] [--out-dir DIR] [--config FILE]
precheck.sh verify --receipt FILE --head SHA
```

Exit codes: `0` green or receipt valid; `1` red or receipt refused; `2` usage error or BLIND (an instrument that cannot see, for example no `shellcheck`, is never green).

## Checks

| Check | FAIL when | SKIP reason |
| --- | --- | --- |
| `trailers` | a non-merge commit has no `Roadmap-Item:` line, or it is not directly above `Co-Authored-By:` | `no_non_merge_commits_in_range` |
| `revision_headers` | a modified document with a `Revision` row keeps the same value | `no_modified_doc_with_revision_row` |
| `stated_counts` | `Stated-Files:` or `Stated-Commits:` in a commit message differs from the real count | `no_stated_counts_in_range` |
| `readme_reachability` | a new in-scope `docs/` file is not reachable by links from `README.md` (prefixes in `config/doc_entrypoint_exempt.tsv` are out of scope) | `no_new_in_scope_doc` |
| `shared_rows` | an added path matching `config/precheck_shared_rows.tsv` has no first-column row in the named shared file | `no_added_path_needs_a_shared_row` |
| `size` | changed lines (twins and binaries excluded) exceed the target (default 1500, `size_target` in `--config`) | — |
| `class_inventory`, `scope_manifest` | protocol `v3` and the file is not given or absent at the head | `protocol_old` |
| `shellcheck_pack` | `scripts/fastcycle/review/precheck_pack_build.sh` reports a failing check | `pack_off`, `no_shell_script_touched`; BLIND when `shellcheck` is missing |

A SKIP carries a reason and is never counted as a PASS. Overall: any BLIND gives BLIND, else any FAIL gives RED, else GREEN.

## Receipt

JSON file `<git common dir>/precheck-receipts/<head>.json` (or `--out-dir`): `schema`, `head`, `base`, `protocol`, `checks`, `result`, `sha256`. The engine (`scripts/pr/lib/steps.sh`, `pr_precheck_gate`) accepts a receipt only when its hash matches, its head equals the pull request head, its result follows from its checks and is GREEN. Refusal codes: `precheck_receipt_absent`, `precheck_red`, `receipt_invalid:sha256`, `receipt_invalid:result_not_derived_from_checks`, `receipt_head_mismatch`, `receipt_unreadable`.

## Configuration

`config/delivery.conf`: `precheck_required` (`on` default, `off` is the rollback; every skip is journalled) and `precheck_receipt_dir`.

## Honest boundary (section 11.4.6)

- A receipt is not a review (§11.4.240) and is not a signature: it is a hash, and a producer able to recompute it can forge one. It proves only that these checks were green for this head when it was written.
- Without the dispatch hook registered (operator decision D7 is open), a review can still be started without a receipt; it cannot be recorded by the engine.
- `base` is recorded, not checked against the pull request base.
- The checks are mechanical. They find no defect of design and replace no part of §11.4.142 review.

## Evidence

Tests: `tests/review/test_precheck.sh` (20 seeded defects with clean twins, BLIND, receipt refusals), `tests/review/test_precheck_mutations.sh` (paired mutations of every check, the verifier, the engine seam and the hook), `tests/pr/test_pr_precheck.sh` (engine seam), `scripts/hooks/test_guard_review_precheck.sh` (hook).
