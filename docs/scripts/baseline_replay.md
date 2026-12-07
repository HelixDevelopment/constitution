# baseline_replay.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
  - [The trusted-parent rule (a real precondition, not a formality)](#the-trusted-parent-rule-a-real-precondition-not-a-formality)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`baseline_replay.sh` produces the **"before" baseline** that every later gate-speed (SC-002) and
cycle-time (SC-005) claim in the fast-dev-cycles initiative is measured against.

It does this in two halves:

1. **Freeze** — record the commit and tree hash of "the relevant work landed here" for a sample item, so
   the baseline is anchored to an immutable point rather than to a moving branch.
2. **Replay** — check out that frozen commit in isolation and run a caller-named gate command against it
   at least N times cold and at least N times warm, recording per-run timing, per-run verdict, and
   per-type medians.

The isolation is the point. Measuring a gate in the live working tree measures the working tree; the
number would not be reproducible and would drift as unrelated work landed. Measuring it against a frozen
commit in a throwaway worktree yields a figure someone else can re-obtain.

This is an **OPEN-GAP tool**: `contracts/common-conventions.md`'s own "Tool map" note lists
`$FC/cycle/baseline_replay.sh` among the tools *"no contract in this directory covers"*, so this file
and its usage text are the source of truth.

## Prerequisites

- `bash` (the shebang is `#!/bin/bash`; it uses arrays and `BASH_SOURCE`).
- `python3` (the supervisor is `cycle/fc_supervisor.py`).
- `git`, and a repository with the frozen commits still reachable.
- Free disk, bounded by `--min-free-kb` **and** `--min-free-kb-objects`.
- No environment variables are read directly.

### The trusted-parent rule (a real precondition, not a formality)

Every directory on the path of `--repo-root`'s worktree root, `--worktree-root`, `--out`'s directory,
`TMPDIR`, and the lock directory must be **owned by root or by you and not writable by another user**:

- a world-writable directory needs the **sticky bit**;
- a **group**-writable one is accepted only when its group holds nobody but you (a user-private group —
  the umask-002 default on RHEL/Fedora-style hosts).

A refusal is **BLIND (exit 4)** with the reason on stderr — never "made safe". `mkdir -p` and a plain
`>"$file"` in a directory another user can write is how a shared temp directory turns into a hijack.
Remedy: `chmod g-w` (or `o-w`) the named directory, or choose a directory outside it.

`--worktree-root` (default `<repo-root>/.fc_worktrees`, created `0700`) is a **namespace** and must be
yours alone: a sticky shared directory (`1777`) is refused *there*, although such a directory is fine as
a *parent*. A path argument containing a newline is refused, because the shell could not read it back
unchanged.

## Usage examples

```bash
# freeze an item's commit + tree
bash scripts/fastcycle/cycle/baseline_replay.sh freeze \
  --item ATM-953 --repo-root /abs/path/to/repo --out frozen.json

# sanity-check the harness itself
bash scripts/fastcycle/cycle/baseline_replay.sh selfcheck --out selfcheck.json

# replay a gate against a frozen commit: 3 cold, 3 warm
bash scripts/fastcycle/cycle/baseline_replay.sh replay \
  --commit <sha> --tree <sha> \
  --gate-cmd "bash scripts/gates/cm_fetch_before_edit_audit.sh" \
  --cold-runs 3 --warm-runs 3 --timeout-s 600 \
  --repo-root /abs/path/to/repo --out replay.json

# replay every item in a select_sample.py document
bash scripts/fastcycle/cycle/baseline_replay.sh replay-sample \
  --sample sample.json \
  --gate-cmd "bash scripts/gates/cm_zero_findings_sweep.sh" \
  --cold-runs 3 --warm-runs 3 --out replay.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Success. For `freeze`, also the honest `UNMEASURED` case: the absence of a resolvable commit is recorded as UNMEASURED, not invented. |
| `1` | Determinism mismatch — both invocations did not give one identical verdict per phase. Compared over the runs' `verdict_set` fields **only**, never the timing fields. |
| `2` | Usage or configuration error (`die`). |
| `3` | A failure isolating the run (C-001 row 3). |
| `4` | BLIND — a trusted-parent refusal, a second `replay` attempted while one holds the lock, some run never produced a verdict, or a worktree/submodule failure. |
| `129` / `130` / `131` / `143` | Trapped `HUP` / `INT` / `QUIT` / `TERM`. Untrapped signals surface as `128+N`. |

Two codes worth calling out:

- **`4` for a concurrent replay.** A second replay is refused while the first is running (the lock), rather
  than interleaving two timed measurements on one host and reporting both as clean.
- **`1` only for verdict divergence.** Timing differences are expected and never fail the run; a
  *verdict* that differs between phases is a genuine instability.

## Edge cases

- **No resolvable commit for an item.** `freeze` records `UNMEASURED` and exits `0`. Absence of evidence
  is recorded as absence.
- **`--cold-runs` or `--warm-runs` of zero.** Refused (exit `2`); zero runs cannot yield a median.
- **A directory failing the trusted-parent rule.** Exit `4` with the offending path named.
- **A newline in any path argument.** Refused (the shell could not round-trip it).
- **Disk below `--min-free-kb` or the object floor.** Refused before starting the replay loop.
- **A gate that hangs.** Bounded by `--timeout-s`.
- **A worktree/submodule failure.** `4` (BLIND), never a timings document built on an unchecked-out tree.

## Internal behaviour

1. Dispatches on the subcommand: `freeze`, `selfcheck`, `replay`, `replay-sample`; anything else prints
   usage and exits `2`.
2. Validates the trusted-parent rule for every directory on the relevant paths.
3. **`freeze`**: reads the item's closure event from the tracker DB, resolves the landing commit and tree,
   writes the frozen document (or `UNMEASURED`).
4. **`replay`**: creates an isolated worktree at `--commit`, verifies `--tree`, then runs `--gate-cmd`
   `--cold-runs` times and `--warm-runs` times under `cycle/fc_supervisor.py`, capturing per-run timing and
   verdict.
5. Computes per-type medians and writes `--out`.
6. **`--determinism-check`**: compares `verdict_set` fields across runs; `0` identical, `1` divergent, `4`
   if some run never produced a verdict.

## Related scripts

**Called by** `scripts/fastcycle/cycle/collect_baseline.py` (the T045 orchestrator).

**Calls** `scripts/fastcycle/cycle/fc_supervisor.py` (process supervision under the safepath rule).

**Guarded by** `scripts/fastcycle/tests/test_baseline_replay_red.sh` (T024).

**Related**: `scripts/fastcycle/cycle/select_sample.py` produces the `--sample` document.

See also `docs/scripts/collect_baseline.py.md`, `docs/scripts/select_sample.py.md`,
`docs/scripts/fc_common.py.md` (the C-001 table) and `docs/scripts/cycle_report.py.md`.

## Last verified

2026-12-04 — `bash -n scripts/fastcycle/cycle/baseline_replay.sh` → exit `0`. `bash
scripts/fastcycle/cycle/baseline_replay.sh` with no subcommand prints the usage block on stderr and exits
`2`.
