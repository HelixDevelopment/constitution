# cm_full_suite_manifest_complete_mutation_test.sh — the §1.1 proof for the manifest gate, over a real throwaway git repository

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:51:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Green control](#green-control)
  - [golden-FALSE (must pass)](#golden-false-must-pass)
  - [RED mutations (must exit `1` and name the problem)](#red-mutations-must-exit-1-and-name-the-problem)
  - [BLIND (must exit `2`, never `0`)](#blind-must-exit-2-never-0)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_full_suite_manifest_complete.sh`. The gate asserts that
`config/full_suite_manifest.tsv` — the §11.4.40 declared set of test entry points — has exactly one
row per census file and one file per row, and that it *judges HEAD*, not the working tree.

The test is unusual and worth copying: every case builds a **throwaway git repository that uses the
real runner** (`scripts/run_full_suite.sh`, copied with its engine `scripts/full_suite/run_full_suite.py`
and `scripts/lib/safe_rm.sh` + `protected_paths.list`, which the engine uses to remove its own temp
dirs), writes its manifest with the runner's own `--generate-manifest --write`, commits it, and runs
the gate on it. Because the gate judges HEAD, **every RED mutation is committed**.

### Green control

The generated, committed fixture must pass (exit `0`) and stay **unchanged** — the test compares
paths, sizes, mtimes, modes and inodes of the whole fixture including `.git`. Then:

- `RO2` a tracked file that is only *stat-dirty* must pass with **no** NOTE and its index must not
  be rewritten (a `git diff` refresh would rewrite it);
- `RO3` an unreadable index must still pass, with a NOTE that the state is unknown.

### golden-FALSE (must pass)

`G1` a committed non-census file; `W1`–`W6` working-tree-only or index-only changes HEAD does not
carry (an untracked census file; an untracked `test_[o]ne.sh` beside a committed `test_one.sh`; an
untracked dangling test symlink; a test deleted only on disk; a staged rename; a guide edited only
on disk). Each must pass **and** print the NOTE that the work tree was not judged.

### RED mutations (must exit `1` and name the problem)

`M1` a committed census file with no row (the `bd0036bd` incident shape), `M2` a row deleted,
`M3` a stale row, `M4` a stale guide census block, `M5` three census files with no rows (all named,
count right), `M6` an excluded row without an accepted lock, `M7` a row whose file was
`git rm --cached` and committed while the file stays on disk, `W7` a committed defect with an
uncommitted runner that answers OK (HEAD's runner is the one used: FAIL + NOTE), `D1` a duplicated
row, `D2` a six-column row, `D3` HEAD without a manifest, `D4` a manifest line with a vertical tab,
`D5` an excluded lock with a vertical tab, and `RM4a/b/c` an excluded set whose last acceptor is no
longer on the committed operator roster (the runner answers exit 0 + a NOTE; the gate MUST FAIL).

### BLIND (must exit `2`, never `0`)

`B1` HEAD has a manifest but no runner; `B2` a stub runner answering `MANIFEST-OK` to anything;
`N1`–`N7` a runner missing one member of the control needle (exit code, each of the four problem
lines, the result line, the duplicated row, a failed generate); `R1`–`R7` a runner whose answer on
HEAD is not trustworthy (exit 0 without the OK line, a census total of 0, exit 5, exit 3 without a
result line, a "census instrument blind" refusal, a malformed manifest-line refusal, a
`MANIFEST-MISMATCH` with no problem line); `X1`–`X4` environmental shapes (`--root` a subdirectory
that holds a runner, an unborn HEAD, not a git repository, no git on `PATH`).

`N1`–`N7` are the **control-needle** half: a runner whose answer has gone blind must produce BLIND,
not PASS. `X3`/`X4` with neither file on disk are SKIP (nothing inspected), and the test says so
rather than treating them as failures.

## Prerequisites

`bash`, `git`, `python3`, the real runner and its engine. A trap-cleaned temp dir; the real
repository is only read. Like the gate, it clears the caller's repository-locating git variables
first (`CL_GIT_SCRUB_VARS`), and every fixture repository is created from scratch.

## Usage examples

```bash
bash scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `MUTATION PAIR VALID` — every control and every mutation behaved as required |
| `1` | at least one mutation survived, or a control case did not hold |
| `2` | setup failure (missing input, no-op mutation — a mutation operator that changed nothing), or a defect of the containment helper (a probe refusal) |
| `77` | no usable sandbox on this host (no bubblewrap, user namespaces off, libseccomp unusable): nothing was run; the runner records SKIP `topology_unsupported`. A SKIP is not a pass |

Containment: the script re-runs itself in a sandbox (`scripts/lib/fixture_contain.sh`, `scripts/lib/fixture_launch.py`; see `fixture_contain.md`). The closed list of covered channels and the KNOWN-UNCOVERED list are in `docs/findings/fixture_containment_inventory.md`.

House convention including `2`, and note it is used for **setup failure** rather than BLIND; the
gate's own BLIND code is also `2`, so read the message, not just the number. The script prints
`[mutation:manifest-complete] passed=<n> failed=<n>` and, at the end, a TMPDIR leak check.

## What a FAIL means, and the top three causes

1. **`N1`–`N7` passed** — the runner's answer went partially blind and the gate still answered. That
   is the "read only the exit code" defect this family exists to prevent.
2. **`W7` passed** — the gate used the working-tree runner rather than HEAD's, so an uncommitted
   "fix" can make a committed defect look fine.
3. **`RO2` rewrote the index** — a stat-dirty check is refreshing git state it should only observe.

## Related scripts

- `scripts/gates/cm_full_suite_manifest_complete.sh` — the gate.
- `scripts/run_full_suite.sh`, `scripts/full_suite/run_full_suite.py` — the runner and engine the fixture uses.
- `config/full_suite_manifest.tsv`, `config/full_suite_excluded.lock`, `config/full_suite_operators.roster` — the three registries.
- `Constitution.md` §1.1, §11.4.40, §11.4.201(6), §11.4.84.

## Last verified

2026-12-05T03:51:00Z — read directly from
`scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh` (header block, lines 1–62, and the tail). Not executed here.
