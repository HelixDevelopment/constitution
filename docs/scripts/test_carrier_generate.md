# tests/context/test_carrier_generate.sh and test_carrier_generate_mutation.sh (WP5b)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-26 |
| Last modified | 2026-12-28T00:50:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The test builds scratch trees and checks: determinism, thin text properties, lockstep refusal, flip and byte-exact rollback including symlinks, a canon change surviving a flip, stale-layer refusal, injected-failure rollback (after N roots, after the full texts), SIGKILL recovery from the journal, SIGTERM and SIGINT rollback, refusal of a thin root declared full, `--emit` refusals (repository root, carriers, symbolic links), exactly-one-mode usage errors, `--check --form full` against the recorded sha256 (an emptied or thin full text fails), symlinked roots, the lock and clean errors, a damaged journal, and `context_mode.sh` (empty or unparseable router, stale record, operator-owned monolith file). The mutation test runs the same suite with `CG_FAILFAST=1` against 95 deliberately broken copies (M01 to M43, R3A to R3G, N01 to N23 without the equivalent N18, RV1 to RV12 adopted from the round-1 review, R2-* for the round-2 changes; the list in the file) of the generator (M01 to M30 without M16, an equivalent mutant removed: root written before the full text, index dropped, QWEN body differing, core truncated, rollback without sha verification, recorded sha not compared, symlink target followed, and so on) and requires each to fail; an unmutated control must pass first.

## Prerequisites

`bash`, `python3`, `git`; the tree must carry `config/carrier_forms.tsv`, `progressive/` and `scripts/gates/lib/carrier_body.sh` (context-efficiency WP1, WP2, WP5a).

## Usage examples

```bash
bash tests/context/test_carrier_generate.sh
bash tests/context/test_carrier_generate_mutation.sh   # many hours under load (107 mutants, each killed by FAIL-fast)
```

## Exit codes

`0` all checks pass (mutation: every mutation killed); `1` a check failed or a mutation survived.

## Edge cases

The test builds every fixture from the FULL text of the four carriers (the root files, or `carriers/full/*.full.md` on a flipped checkout), so it passes on a thin checkout too (round 3, D4). Round 3 adds: refusal to overwrite a file that is not in a journalled state after a kill, a git checkout or a concurrent edit (C29 to C32, C40); `--emit` refusing foreign targets (C33); the one-rename journal retirement and stale-directory cleanup (C34); exclusive temp files (C35); the recorded sha256 on `--write` (C36); a failed or unverified rollback keeping the journal (C37, C38); the fresh-clone NOTE (C39). The test accepts `CG=` to point at a copy of the tool. The mutation test is heavy (full-suite tier).

## Related scripts

`docs/scripts/carrier_generate.md`, `docs/scripts/context_mode.md`.

## Interrupt fuzz

`tests/context/test_carrier_generate_interrupt.sh` (with `tests/context/carrier_fuzz_runner.py`) kills or interrupts the generator at every file operation (env `CGI_STRIDE`, `CGI_KSTRIDE` limit the points), including recovery and `--abandon-journal`, injects ENOSPC and an editor race between plan and journal, and asserts that the full text survives at every point and that a concurrent edit is refused and intact. See `docs/scripts/test_carrier_generate_interrupt.md`.

## Last verified

2026-12-28 (round 3, N1/N2/N5): generator test 257 passed, 0 failed; 107 of 107 mutants killed; interrupt fuzz 1011 points, 0 failed (`docs/qa/ctx_wp5b/*round6*`).
2026-12-28 (round 2 of the review): generator test 251 passed, 0 failed (full and flipped tree); 95 of 95 mutants killed; interrupt fuzz 1474 points, 0 failed. Earlier: 215 passed; mutation pass and fuzz results in `docs/qa/ctx_wp5b/README.md` (round 4). Earlier: see `docs/qa/ctx_wp5b/` for the recorded runs; the real carriers of the repository are NOT flipped by this work item (that is WP9).
