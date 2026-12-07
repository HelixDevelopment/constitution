# repo_verify.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`repo_verify.py` is the **recursive clean-and-pushed verifier**: one command that proves, for the main
repository and every submodule to any depth, that

- the working tree is **clean**,
- **nothing is unpushed**, and
- each upstream's **live tip equals the local tip**.

Three properties make it trustworthy rather than merely reassuring:

1. **Remote state is read live.** It never trusts cached remote-tracking refs. A stale
   `refs/remotes/origin/main` is exactly how "everything is pushed" becomes false without anyone lying.
2. **Output is byte-identical on two runs of the same state.** Determinism is a requirement (FR-021), not
   a nicety — a verifier whose output drifts cannot be diffed across a change.
3. **It observes only.** It never fixes, never force-pushes, never stashes, resets or cleans (C-006). A
   verifier that mutates the thing it verifies cannot be run casually, and this one is meant to be run
   often.

The control needle is the fourth safeguard: before trusting any verdict on the real `--root`, it builds a
**throwaway synthetic repo containing one known-present untracked file** that MUST be detected dirty. If
the detector cannot see a file it planted itself, it has no business reporting on your repository.

## Prerequisites

- `python3`.
- `git`, with the repositories and remotes reachable.
- A `--root` that is a repository.
- Optionally a remotes config (`--remotes-config`) to declare the upstream set rather than inferring it.
- No credentials are read from files; git's own transport authentication applies.

## Usage examples

```bash
# full recursive verification
python3 scripts/fastcycle/verify/repo_verify.py \
  --recursive --root /abs/path/to/repo --out report.json

# also emit a human-readable summary
python3 scripts/fastcycle/verify/repo_verify.py \
  --recursive --root /abs/path/to/repo --out report.json --md report.md

# prove the verifier itself is deterministic
python3 scripts/fastcycle/verify/repo_verify.py \
  --recursive --root /abs/path/to/repo --out report.json --determinism-check

# bound each remote probe (a slow remote must not hang the sweep)
python3 scripts/fastcycle/verify/repo_verify.py \
  --recursive --root /abs/path/to/repo --out report.json --timeout-per-remote 60

# declare the upstream set explicitly
python3 scripts/fastcycle/verify/repo_verify.py \
  --recursive --root /abs/path/to/repo --remotes-config remotes.yaml --out report.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Overall **CLEAN**. |
| `1` | Overall **NOT_CLEAN** — the reasons per repository are in the written report. |
| `2` | Usage/config error. |
| `3` | **Needle failure.** The throwaway synthetic repo with one known-present untracked file was not detected dirty. No honest verdict on the real `--root` is possible until the detector itself is proven (§11.4.201, §11.4.273). **Nothing is written.** |
| `4` | Overall **UNVERIFIED** — at least one repository's remote could not be verified (DEC-26). The report is still written **in full**, flagged BLIND, per C-001's *"partial output … never read as 0"*. Also used when `git` cannot resolve `HEAD` (a genuinely unreadable repository — no honest verdict at all). |

The `3` / `4` pair is what keeps this tool honest about its own limits:

- `3` means **the instrument is broken**, so no report is produced at all.
- `4` means **the measurement was incomplete but the data is real**, so the full report is produced and
  labelled BLIND.

A caller must not collapse those two into "failed". In particular, `4` is not a clean exit and must never
be read as `0`.

## Edge cases

- **A remote that times out.** That repository is UNVERIFIED (`4`) with the partial report written; the
  others' verdicts remain valid and are reported.
- **A repository where `git` cannot resolve `HEAD`.** No verdict is possible at all → `4`.
- **A submodule checked out at a detached HEAD on a commit that is on `main`.** Clean by the "recorded
  commit is reachable from the upstream" reading; a detached checkout is not, by itself, a defect.
- **A freshly `--bare`'d repo whose default branch still points at `refs/heads/master` before anything
  was ever pushed.** A known shape that the verifier handles explicitly rather than reporting a phantom
  "unpushed main".
- **An unpushed commit.** `1` (NOT_CLEAN) with the offending repository and ref named in the report.
- **A dirty working tree.** `1`, with the paths named.
- **`--determinism-check`.** Two runs of the same state must produce identical output; a difference is a
  verifier defect, not a repository finding.
- **An unreachable remote versus an absent remote.** Different: an absent remote is a configuration fact;
  an unreachable one is UNVERIFIED (`4`).

## Internal behaviour

1. Validates arguments; usage/config errors exit `2`.
2. Runs the control needle: builds a throwaway synthetic repository with one known-present untracked file
   and asserts it is detected dirty. Failure → `3`, nothing written.
3. Enumerates the main repository and every submodule recursively.
4. For each repository: checks the working tree is clean, checks for unpushed commits, and fetches the
   live upstream tip (bounded by `--timeout-per-remote`) to compare against the local tip.
5. Marks any repository whose remote could not be verified UNVERIFIED.
6. Writes the full report (`--out`, and `--md` when given), flagging BLIND if anything was unverified.
7. Exits `0` / `1` / `4` per the aggregate, or `3` if the needle failed earlier.

## Related scripts

**Sibling of** `scripts/fastcycle/verify/gate_determinism_sweep.py` — together they cover plan.md T-G07:
the recursive verifier, and every new gate, must be deterministic.

**Related observability**: `scripts/sync/verify_upstream_parity.sh` reads back upstream parity for the
push path; `repo_verify.py` covers the repository state including working-tree cleanliness.

Contract: `specs/004-fast-dev-cycles/contracts/recursive-verification.md`; `contracts/common-conventions.md`
C-001..C-007; data-model #12; FR-020, FR-021, SC-008; `research.md` DEC-26 (remote liveness).

See also `docs/scripts/gate_determinism_sweep.py.md` and `docs/scripts/fc_common.py.md`.

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/fastcycle/verify/repo_verify.py').read())"` →
exit `0`. `python3 scripts/fastcycle/verify/repo_verify.py` with no arguments exits `2` (required
`--recursive`, `--root` and `--out` absent).
