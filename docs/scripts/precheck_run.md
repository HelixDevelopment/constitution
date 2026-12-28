# precheck_run — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28 |
| Status | active |

## Overview

The implementation behind `scripts/review/precheck.sh` (work package S3 of the review-speed plan). It is a stdlib-only Python program with two subcommands, `run` and `verify`; the shell file only dispatches to it. User-level description, exit codes and the check table: [precheck.sh](precheck.md).

## Inputs

- `run --repo DIR --base REV [--head REV] [--protocol old|v3] [--class-inventory P] [--scope-manifest P] [--size-target N] [--pack auto|off|require] [--out-dir D] [--config F]`
- `verify --receipt FILE --head SHA`
- Read from the tree it lives in: `config/doc_entrypoint_exempt.tsv`, `config/precheck_shared_rows.tsv`, and `scripts/fastcycle/review/precheck_pack_build.sh`.

## Outputs

One line per check (`PASS`, `FAIL`, `SKIP` with reason, `BLIND`), `RESULT: GREEN|RED|BLIND`, and `RECEIPT: <path>`. The receipt is written atomically (`.partial` then rename) to `<git common dir>/precheck-receipts/<head>.json` unless `--out-dir` is given.

## Side effects

Writes the receipt file only. The shellcheck pack builds a temporary worktree through `precheck_pack_build.sh` and removes it. No network, no push, no change to any repository.

## Dependencies

`git`, `python3`; `shellcheck` for the pack (absent means BLIND, never green).

## Honest boundary

A receipt is a hash, not a signature. `verify` re-derives the overall result from the checks, so an edited result is refused; a producer who recomputes the hash can still forge a receipt. The checks are mechanical and prove nothing about design. See [precheck.sh](precheck.md).

## Evidence

`tests/review/test_precheck.sh`, `tests/review/test_precheck_mutations.sh`.
