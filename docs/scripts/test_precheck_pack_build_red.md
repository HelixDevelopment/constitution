# test_precheck_pack_build_red.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-24T13:00:00Z |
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

Two guards in one 900-line file, both regression-protecting a **real, measured recurring bottleneck** in the
SpecKit-004 fast-dev-cycles review pipeline (**RB-001/RB-002**, `contracts/review-batch-and-precheck.md`),
built out of T085/T048/T177's own review-round history.

The manual sequence being made mechanical and cheap, quoted from the header: *"write a `config.yaml`,
hand-construct per-change descriptor JSON files with real sha256-verified sibling diffs, run `slicer.py`,
create a git worktree, run `precheck_pack.sh`, interpret an `all_pass: false` caused by a whole-checkout-scan
limitation, clean up the worktree"* — repeated by hand on every review round.

**Section B is the root-cause fix.** `review/lib/precheck_pack_run.py`'s parse / shellcheck / secret-scan
checks used to unconditionally walk the **entire `--clean-checkout` tree**, so any batch — however clean its
own changes — inherited every pre-existing, unrelated repo-wide finding and reported `all_pass: false`.
`all_pass: true` was therefore **structurally unachievable on a real multi-thousand-file checkout**. Fixed by
scoping those three checks to exactly the files the batch's own slices declare changed
(`_batch_scoped_files()`), falling back to the full checkout **only** when the slice set cannot be resolved.

## Prerequisites

- `sh`, `python3` — plus whatever the pack's own checks need (`shellcheck` for the shellcheck check).
- `git` (the file creates and cleans up a worktree).
- An external timeout is sensible: this suite manipulates worktrees and child processes.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_precheck_pack_build_red.sh
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | Every check held — `[ "$FAIL" -eq 0 ]`. |
| `1` | suite | Any FAIL. |
| `77` | suite | Honest SKIP (`reason=topology_unsupported`): no hard memory cap (`systemd-run --user --scope`, e.g. no user bus in a stripped unit environment), so `precheck_pack.sh` is BLIND by design (triage B10; probe in `fixtures/memory_cap_probe.sh`). |
| `2` | suite | Early exit: `mktemp` could not create a temp dir (`TMPDIR` unusable). |
| `130` | suite | The `INT` trap: `reap_children; cleanup_worktrees; cleanup_modes; rm -rf "$TMP"; exit 130`. |
| `143` | suite | The `TERM` trap, same cleanup with `exit 143`. |
| `2` | **the wrapper**, asserted | `C4`: an unresolvable `--commit` refuses with exit `2` and writes no output. |
| `1` | **the wrapper**, asserted | A refusal path in another case: the wrapper exits `1` (not `0`, not a crash) with a written document. |

**Flagged:** `130`/`143` are conventional signal-derived statuses, **outside C-001's `0..4`** closure. The
file also deliberately distinguishes wrapper `exit 1`-with-document from wrapper crash — reading any nonzero
as "the check found a problem" is the mistake this suite prevents.

## Internal behaviour

- **Section B** proves the scoping fix: a batch whose own slices are clean must report `all_pass: true` on a
  checkout that contains unrelated pre-existing findings. That is the assertion the old whole-tree scan made
  impossible.
- **Section C** is a **wrapper-presence guard**, wrapped in its own `fi` block with a comment naming it. The
  header's `shellcheck disable=SC2016` is justified inline: the printf fixtures write literal shell text with
  dollar signs **on purpose**, so `$…` must not be expanded by the harness.
- Cleanup is layered: `reap_children`, `cleanup_worktrees`, `cleanup_modes`, then `rm -rf "$TMP"`, run from
  both signal traps and the normal exit path. Worktrees left behind by an interrupted run would otherwise
  poison later runs.
- Fixtures include real sha256-verified sibling diffs, so the slicer is exercised with the file shapes it
  actually receives rather than hand-waved descriptors.

## Edge cases

- **Slice set unresolvable.** Then the checks fall back to the full checkout — the original
  `all_pass: false` behaviour returns, deliberately, because scanning nothing would be worse.
- **A genuinely unrelated repo-wide finding.** If the batch's own files are clean it must still pass; a suite
  (or implementation) that failed here would have re-created the bottleneck.
- **Worktree cleanup on abort.** The `INT`/`TERM` traps run the full cleanup; a `KILL` would not.
- **`shellcheck` absent.** The shellcheck check cannot run, and the pack's own honesty about that is what
  the sibling `test_precheck_shellcheck_red.sh` covers.

## Related scripts

- `docs/scripts/precheck_pack.md`, `docs/scripts/precheck_pack_build.md`, `docs/scripts/precheck_pack_run.md`
  — the pack, its builder and its runner.
- `docs/scripts/test_precheck_shellcheck_red.md` — the shellcheck check's own RED baseline.
- `docs/scripts/test_precheck_pack_multi_slice_sibling_search_r5_regression.md` — the multi-slice
  first-slice-only sampling defect in the same runner.
- `docs/scripts/precheck_common.md` — shared precheck conventions.
