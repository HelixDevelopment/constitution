# precheck.sh — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-28 |
| Last modified | 2026-12-29 |
| Status | active |

## Overview

Run the mechanical checks a reviewer should never have to find by eye, for one head, and write a receipt bound to that head. The delivery engine RUNS this check itself for the pull request's own base and head and records a review only when it is green.

Tools: `scripts/review/precheck.sh` (thin dispatcher), `scripts/review/lib/precheck_run.py` (the checks and the receipt), `scripts/hooks/guard-review-precheck.sh` (reviewer-dispatch guard, shipped and not registered). Plan: work package S3 of the review-speed plan v3. Task guide: [precheck receipt guide](../guides/precheck_receipt_guide.md).

## Usage

```
precheck.sh run    --base REV [--head REV] [--repo DIR] [--protocol old|v3]
                   [--class-inventory PATH --scope-manifest PATH] [--size-target N]
                   [--pack auto|off|require] [--out-dir DIR] [--config FILE]
precheck.sh verify --receipt FILE --head SHA [--repo DIR --base REV]
```

Range: the check judges `merge-base(BASE, HEAD)..HEAD`, the pull request's own commits, never the history behind its base and never changes that landed on the base after the fork. Exit codes: `0` green or receipt valid; `1` red or receipt refused; `2` usage error or BLIND (an instrument that cannot see is never green). BLIND, with no receipt written, also covers: an empty range (`--base HEAD`, a base that is a descendant of the head), no merge base, an unreadable or malformed consumer data file, a bad `--config`, and `--pack off` while shell files changed.

## Checks

| Check | FAIL when | SKIP reason |
| --- | --- | --- |
| `trailers` | a non-merge commit has no `Roadmap-Item:` trailer line (outside the subject), or has a `Co-Authored-By:` that is above it or not in the same trailer block directly below it (other trailers such as `Out-of-scope:` may sit between; a commit with no `Co-Authored-By:`, such as one the delivery engine makes, is fine); a commit listed in the exceptions file is excused | `no_non_merge_commits_in_range` |
| `revision_headers` | a modified document with a `Revision` row keeps the same value | `no_modified_doc_with_revision_row` |
| `stated_counts` | `Stated-Files:` or `Stated-Commits:` in a commit message differs from the real count of the range up to and including that commit (so it stays true when later commits are added); an excepted commit is excused | `no_stated_counts_in_range` |
| `readme_reachability` | a new in-scope `docs/` file is not reachable by links from `README.md` (prefixes in the repository's own `config/doc_entrypoint_exempt.tsv` are out of scope; the file is optional) | `no_new_in_scope_doc` |
| `shared_rows` | an added path matching a rule of the repository's own `config/precheck_shared_rows.tsv` (glob, row file, reason; TAB separated) has no first-column row in the named row file | `no_added_path_needs_a_shared_row`, `no_shared_rows_file_declared` (a consumer with no rows file is not RED) |
| `size` | changed lines (twins and binaries excluded) exceed the target (default 1500; `size_target` in `--config`; the engine passes `precheck_size_target` from `config/delivery.conf`); a PR-level exception in `config/precheck_size_exceptions.tsv` excuses it up to a stated limit | — |
| `class_inventory`, `scope_manifest` | protocol `v3` and the file is not given or absent at the head | `protocol_old` |
| `shellcheck_pack` | `scripts/fastcycle/review/precheck_pack_build.sh` reports a failing check | `pack_off` (only when no shell file changed), `no_shell_script_touched`; BLIND when `shellcheck` is missing, when the pack says BLIND (for example no hard memory cap, which needs a user systemd scope), or when the pack is off over changed shell files |

The consumer data files are read from the head tree of the repository under review, never from the tool's own tree: `config/precheck_shared_rows.tsv`, `config/doc_entrypoint_exempt.tsv`, `config/precheck_commit_exceptions.tsv`, `config/precheck_size_exceptions.tsv`. A `--config` file may rename them (`shared_rows_file`, `exempt_file`, `exceptions_file`, `size_exceptions_file`) and set `size_target`; a file that is named but absent, or malformed, is BLIND.

A SKIP carries a reason and is never counted as a PASS. Overall: any BLIND gives BLIND, else any FAIL gives RED, else GREEN.

## Receipt

JSON file `<git common dir>/precheck-receipts/<head>.json` (or `--out-dir`): `schema` (2), `head`, `base`, `merge_base`, `range_commits`, `protocol`, `tool` (sha256 of `precheck_run.py`), `checks`, `exceptions`, `result`, `sha256`. `verify` accepts a receipt only when its hash matches, its tool hash is the current tool, its head equals the given head (and, with `--repo` and `--base`, its merge base equals the merge base of that base and head), its result follows from its checks and is GREEN. The engine (`scripts/pr/lib/steps.sh`, `pr_precheck_gate`) runs `run` itself and then `verify` on the receipt it just wrote. Codes: `precheck_blind`, `precheck_red`, `receipt_invalid:sha256`, `receipt_invalid:tool_changed`, `receipt_invalid:range`, `receipt_invalid:merge_base_differs_from_the_pull_request_base`, `receipt_invalid:result_not_derived_from_checks`, `receipt_head_mismatch`, `receipt_unreadable`.

## Exceptions for old commits

A commit is immutable (§11.4.113), so a bad trailer or a wrong stated count in it can never be fixed by a new commit. `config/precheck_commit_exceptions.tsv` (TAB separated: commit sha of 10 to 40 hex digits, check, reason) excuses one commit from one check, and only the checks `trailers` and `stated_counts`: a current-state check (size, revision headers, reachability, rows, shellcheck) cannot be excused by that file. A row with an empty reason, a bad sha or another check name makes the run BLIND. The file is part of the head tree, so it is reviewed with the diff; every applied exception is printed, written into the receipt and announced by the engine.

## Size exception for one pull request

`config/precheck_size_exceptions.tsv` (TAB separated: one commit sha of the PR's own range, allowed changed lines, reason) lets a PR exceed the size target up to the stated limit. The row names the PR by one of its commits, so it stays true when commits are added; a row for a commit outside the range excuses nothing; an empty reason, a bad sha or a non-numeric limit is BLIND; a real size above the limit stays RED. Applied rows are printed, written into the receipt and announced by the engine. The reason is shown with `;` and `]` replaced by `,` (the receipt keeps it raw).

## Configuration

`config/delivery.conf`: `precheck_size_target` (default 1500, the engine passes it as `--size-target`), `precheck_required` (`on` default, `off` is the rollback; a skip is journalled as an event on the current state, and not at all in a dry run) and `precheck_receipt_dir`.

## Honest boundary (section 11.4.6)

- A receipt is not a review (§11.4.240) and is not a signature: it is a hash, and a producer able to recompute it can forge one. It proves only that these checks were green for this head when it was written. The engine does not trust a receipt it did not write in the same call: it overwrites the file by running the check.
- Without the dispatch hook registered (operator decision D7 is open), a review can still be started without a receipt; it cannot be recorded by the engine.
- The engine passes the configured base branch itself, so a wrong `--base` cannot widen or empty the range there; a manual `run` with a deliberately wrong `--base` still records a receipt for that range (its `merge_base` is on the receipt, and `verify --repo --base` checks it).
- Known limits, owned by follow-up placeholders (no id minted): CON-PENDING-SPEED-S3-FU-RULES (the PR's own head tree supplies the rule files, so a PR that deletes `config/precheck_shared_rows.tsv` or marks files `binary` changes what is judged; visible in the diff, but not yet read from the merge base); CON-PENDING-SPEED-S3-FU-SHEBANG (a shell script without a `.sh` or `.bash` name is not sent to shellcheck); CON-PENDING-SPEED-S3-FU-JOURNAL (a RED `review --dry-run` appends state `refused` to the journal, so `recover` reports the task as parked; the skip line says "journalled" even with no journal state).
- The checks are mechanical. They find no defect of design and replace no part of §11.4.142 review.

## Evidence

Tests: `tests/review/test_precheck.sh` (18 seeded defects D01-D18 with clean twins, the BLIND cases, the range, exception, consumer-data and path cases, receipt refusals), `tests/review/test_precheck_mutations.sh` (paired mutations of every check, the verifier, the engine seam and the hook), `tests/pr/test_pr_precheck.sh` (engine seam), `scripts/hooks/test_guard_review_precheck.sh` (hook).
