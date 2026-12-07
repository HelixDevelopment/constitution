# cm_storage_floor_and_scratch_budget.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T15:17:11Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Proves that the §12.9 DISK guard — the sanctioned mechanism `scripts/lib/storage_budget.sh` — is not only
**present** but actually **refuses**. It is the runtime half of §12.9 (`CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET`).

**Why the mechanism exists.** §12 bounds four independent host-exhaustion axes and they must be checked
independently, because a host can have abundant RAM, free threads and a full disk at the same time: §12.6
bounds memory, §12.11 bounds build parallelism across the container boundary, §12.12 bounds threads, and
**§12.9 bounds DISK**. The forensic basis recorded in the anchor (FACT, 2026-12-03) is that the host root
filesystem filled to **100% (893 MB free)** because agent scratch, transcripts, logs and temp directories
defaulted to `/`. Nothing in the §12 family measured free space before writing, so the fill was discovered
mid-write, after the damage. §12.9 therefore demands a free-space floor checked **before** a write, a byte
budget per scratch area, and no full clone or worktree inside a scratch area.

**Why a gate on top of that mechanism.** A library file that exists and parses proves nothing about
enforcement. A stub whose three functions each `return 0` satisfies every presence check while enforcing
nothing at all — the §11.4.108 layer-3 gap (source exists, artifact exists, runtime does nothing) and exactly
the bluff §11.4.201 forbids. This gate therefore drives the real mechanism and asserts it **refuses** the
unsatisfiable case, and — symmetrically — asserts it **accepts** the satisfiable counterpart of each, so the
gate cannot be satisfied by a library that simply refuses everything either (§11.4.201(1): a guard that
refuses valid work is a FAIL-bluff, not a safe default).

The paired mutation test makes that distinction load-bearing: one of its six cases replaces the mechanism with
an **ALWAYS-RETURN-0 STUB** and requires the gate to FAIL on it. A presence-only gate would have passed that
fixture; this one does not.

## Prerequisites
- `bash` and coreutils `df`, `stat`, `du`, `dd`, `mktemp`, plus `grep` and `awk`.
- `Constitution.md` at the root being checked (without it the gate cannot run: exit 2).
- `scripts/lib/storage_budget.sh` — the only mechanism §12.9 names. The gate refuses to look anywhere else.
- No network, no privileges, no state on the repository.

## Usage examples
```bash
# the release-gating check, default root = the repository this script lives in
bash scripts/gates/cm_storage_floor_and_scratch_budget.sh
# → exit 0

# same check, terse: suppress the per-check narration lines
bash scripts/gates/cm_storage_floor_and_scratch_budget.sh --quiet
# → exit 0

# check a different checkout
bash scripts/gates/cm_storage_floor_and_scratch_budget.sh --root /path/to/repo --quiet
# → exit 0 on a clean tree, 1 on a violation, 2 if /path/to/repo has no Constitution.md

# print the in-source documentation block
bash scripts/gates/cm_storage_floor_and_scratch_budget.sh --help
# → exit 0
```
Exit codes: `0` PASS, `1` FAIL (at least one assertion failed), `2` configuration error — the gate could not
run at all (no `Constitution.md` under the root, or an unknown argument).

`--quiet` suppresses only the `say()` narration lines. `FAIL` lines are always written to stderr, so a quiet
run on a broken tree is still diagnosable.

## Edge cases
- **No `Constitution.md` under `--root`** → exit `2` and `no Constitution.md under <root>` on stderr. The gate
  does not guess a root and does not report a vacuous PASS.
- **§12.9 has no normative block in the canon** → FAIL, in these words: `a citation of §12.9 resolves to
  nothing`. A reference to a section that does not exist is not a weaker PASS; it is the defect.
- **§12.9 block-start occurs more than once** → FAIL, naming the count, because duplicated anchor text is a
  §11.4.227(B) block-integrity violation.
- **The mechanism file is missing** → FAIL naming `scripts/lib/storage_budget.sh` and stating that §12.9 names
  no other mechanism. The behavioural probes are then **skipped** (they are guarded by `[ -f "$LIB" ]`), so the
  verdict rests on the presence assertion alone.
- **The mechanism does not parse** → FAIL from `bash -n`.
- **The mechanism is an always-return-0 stub** → the three *refuse* probes fail and the gate exits `1`. This is
  the case a presence-only gate would have missed.
- **The mechanism refuses everything** → the three *accept* probes fail and the gate exits `1`. A blanket
  refusal is a false-positive guard, not a safe one.
- **The companion guide `docs/scripts/storage_budget.md` is missing** → FAIL. Note the direction of this check:
  it verifies the **mechanism's** §11.4.18 guide, not this file. This document is the gate's own companion and
  is not asserted by the gate itself.
- **An unknown argument** → exit `2` with `unknown argument <arg>`, never a silent ignore.

## Internal behaviour
1. Resolves `ROOT` from its own location (`../..` from `scripts/gates/`), then lets `--root` override it.
2. Counts block-starts of `§12.9` in `Constitution.md` with `grep -c '^### §12\.9 '` and requires **exactly
   one**; zero and greater-than-one are different FAIL messages.
3. Requires `scripts/lib/storage_budget.sh` to exist, then requires it to pass `bash -n`.
4. Creates a `mktemp -d` scratch directory with a trap that removes it, writes a **64 KiB blob** into it so the
   budget probe has a known non-trivial size, and drives the real library through a `probe` helper that
   sources the library and evaluates one call, comparing the exit status against an expected class:
   - `STORAGE_FLOOR_MIN_BYTES=100000000000000000 storage_check_floor "$TD"` must **refuse** (rc ≠ 0);
   - `STORAGE_FLOOR_MIN_BYTES=1024 storage_check_floor "$TD"` must **accept** (rc = 0);
   - `storage_check_budget "$TD" 1024` must **refuse** (the blob is larger than the budget);
   - `storage_check_budget "$TD" 100000000` must **accept**;
   - `storage_check_no_clone "$TD"` must **accept** on a clean scratch area;
   - `storage_check_no_clone "$TD"` must **refuse** once a `.git` file exists inside the scratch root.
5. Requires the mechanism's companion guide `docs/scripts/storage_budget.md` to exist.
6. Prints `FAIL  <reason>` per failure to stderr, then either the FAIL verdict line (exit 1) or the PASS
   verdict line (exit 0).

Nothing is ever written outside the `mktemp -d` directory that the trap removes.

## Related scripts
- `scripts/lib/storage_budget.sh` — the sanctioned §12.9 mechanism this gate drives: `storage_preflight`,
  `storage_check_floor`, `storage_check_budget`, `storage_check_no_clone`, `storage_free_bytes`,
  `storage_dir_bytes`, `storage_floor_bytes`, and the stable exit-code contract `0` ok / `1` violated /
  `2` usage or configuration / `3` cannot determine (never a pass).
- `docs/scripts/storage_budget.md` — that mechanism's user guide, which the gate requires to exist.
- `scripts/gates/cm_storage_floor_and_scratch_budget_mutation_test.sh` — the §1.1 paired mutation test: six
  cases, including the always-return-0 stub described above. The gate's own header still cites the older
  `tests/` path for this test; the executed file is the `scripts/gates/` one.
- `scripts/gates/cm_covenant_12_9_propagation.sh` — the sibling §12.9 gate that keeps the DISK axis in the
  governance carriers' axis lists.
- `scripts/codegraph/disk_tripwire.sh` — the runtime pause-on-low-space watcher §12.9 composes with. This gate
  covers the pre-flight seam; it does not duplicate or replace the watcher.
- `scripts/lib/helix_work_dir.sh` — where scratch SHOULD live (§12.9 clause 3).
- `Constitution.md` §12.9 — the normative anchor.

## Last verified
2026-12-04T15:17:11Z — `bash scripts/gates/cm_storage_floor_and_scratch_budget.sh` → exit 0, final line:

```text
CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET: PASS — §12.9 text present, mechanism present and it really refuses.
```

Paired mutation test in the same run: `bash scripts/gates/cm_storage_floor_and_scratch_budget_mutation_test.sh`
→ `total: PASS=6 FAIL=0` (golden-GOOD, block removed, block duplicated, always-return-0 stub, companion guide
removed, mechanism file removed).
