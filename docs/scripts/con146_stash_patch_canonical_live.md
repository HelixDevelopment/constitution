# con146_stash_patch_canonical_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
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

The LIVE regression guard for CON-146. `custody_sweep.py` derived a stash's
patch with `git stash show -p <CANONICAL_PATCH_OPTS>`. On git 2.53.0 that
command IGNORES `--src-prefix`/`--dst-prefix` and prints `diff --git` headers
whose prefixes are mangled — and mangled DIFFERENTLY on every run
(`diff --git one.txt ~one.txt`, then `diff --git wone.txt one.txt`). Two
consequences, both measured live:

- the file list parsed out of those headers comes back EMPTY, and
- the patch bytes are not reproducible, so no backup can ever byte-match and
  every stash land is REFUSED (fail-closed, no data loss — but the sweep can
  never land a stash).

The fix derives the patch with `git diff <CANONICAL_PATCH_OPTS> <ref>^1 <ref>`
and self-checks that every header carries the `a/` `b/` prefixes.

The pre-fix line is an ordinary `git stash show -p`, so the guard never greps
the source: it builds a real repository, makes a real stash with
`git stash push`, and asks the DEPLOYED module what it derived.

## Prerequisites

- `bash`, `git` (the version matters and is reported in every verdict line),
  `python3` (3.9+).
- The deployed module's support tree: `custody_sweep.py` resolves
  `os.path.dirname(__file__)/../lib` and imports `fc_common`/`fc_entry`, so the
  live target mirrors `scripts/fastcycle/lib` into the deployment root
  (`live_items.tsv`, sixth column).
- The fixture runs with `GIT_CONFIG_GLOBAL=/dev/null`,
  `GIT_CONFIG_SYSTEM=/dev/null`, `GIT_CONFIG_NOSYSTEM=1` and fixed
  author/committer identities.
- `scripts/lib/safe_rm.sh` for the station cleanup.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con146_stash_patch_canonical_live.sh \
     --artifact /tmp/constitution-custody-live/CON-146/scripts/fastcycle/orchestration/custody_sweep.py

# the working-tree module, for a manual look
bash scripts/custody/guards/con146_stash_patch_canonical_live.sh
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **`git` or `python3` is missing** — exit 2.
- **The fixture stash could not be made** — exit 2; without a stash nothing can
  be derived.
- **A git that already prints canonical prefixes** — `P0` reports the
  precondition as unreachable and the guard REFUSES (exit 2) rather than
  producing a verdict about a defect this host cannot reach (§11.4.199).
- **The deployed module cannot be imported or driven** — exit 2 with the error,
  never a PASS.
- **A file name with a space** — deliberate: git quotes per side, so a checker
  that only reads "the first two tokens" mis-reads a mixed-quoting header.

## Internal behaviour

1. Builds a fixture repository with two files (`one.txt`, `sp ace.txt`), commits
   a base, edits both and stashes them with a real `git stash push`.
2. `E0` — instrument needle: `git diff` with the canonical options over the same
   two trees has headers the checker ACCEPTS, so the checker can pass.
3. `P0` — precondition: the pre-fix route's own output (`git stash show -p …`) is
   NOT canonical on this git; if it is, the guard refuses.
4. `L1` — the derived file list must name both fixture files.
5. `L2` — every `diff --git` header the deriver produced must carry `a/` and `b/`
   prefixes (quotes allowed per side).
6. `L3` — two consecutive derivations must be BYTE-identical.
7. `L4` — the derived patch must apply to the fixture's base tree
   (`git apply --check` rc 0).
8. One `PASS`/`FAIL` line per assertion, then `VERDICT:`; every verdict-bearing
   line carries its case id (§11.4.50 comparability).
9. The station is removed on exit through `safe_rm_rf`; nothing is pushed.

## Related scripts

- `scripts/fastcycle/orchestration/custody_sweep.py` — the artifact.
- `scripts/fastcycle/tests/test_custody_sweep_stash_patch_r22_regression.sh` — the
  item's own suite.
- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/custody/probes/live_items.tsv` — the per-item DATA row for CON-146.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-08 — RED on the pre-fix module (`94fb517a^`, git 2.53.0): `L1` FAIL
(empty file list), `L2` FAIL (header `diff --git zone.txt one.txt`), `L3` FAIL
(two derivations differ), `L4` FAIL (`git apply --check` rc 128); GREEN on the
current artifact: 6/6 PASS. Recorded at `runtime` class in
`docs/qa/custody/CON-146/{red.txt,green.txt}`.
