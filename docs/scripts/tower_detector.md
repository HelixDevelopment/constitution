# tower_detector.sh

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

`tower_detector.sh` scans **git history** for a *patch tower*: a run of commits that each add another
layer of the same workaround over one unfixed primitive.

It implements the §11.4.250 heuristic-tower signal as a retrospective detector. The pattern it looks
for is the one that is invisible in a diff and obvious in history: `retry_with_backoff`, then
`retry_with_backoff + warmup`, then `+ dns_flush`, then `+ startup_grace` — four commits, one root
cause, never fixed. Each individual patch looks reasonable; only the sequence reveals that a primitive
is broken.

**This is an advisory tool, not a gate.** A flagged finding does not block anything (§11.4.269). The
non-zero exit on a finding follows the house convention for precheck-style tools
(`review/precheck_pack.sh` exits `1` for "any check FAILs") and carries no gating authority beyond that.

It is a **thin `sh` dispatcher** (house pattern: `precheck_pack.sh` → `lib/precheck_pack_run.py`): it
passes arguments through and checks that `python3` exists. The real detection logic — symbol-boundary
detection, the branch-adding AND-NOT classification rule, item-token grouping — lives in
`review/lib/tower_detector_run.py`.

## Prerequisites

- `sh` and a usable `python3`. Absent/unusable `python3` → exit `4`, checked by this shell layer itself.
- `git`, and a repository to read history from.
- `review/lib/tower_detector_run.py` beside it.
- At least one of `--item`, `--range` or `--path`. That requirement is enforced by the library's own
  `argparse`, deliberately **not** duplicated here — duplicating a validation rule in two places is the
  drift-prone layering this very anchor warns against.

No environment variables are read. The script is git-env-hermetic and unsets the caller's `GIT_*`
repository-locating variables first.

## Usage examples

```bash
# detect towers for one workable item
sh scripts/fastcycle/review/tower_detector.sh --item CON-091 --out tower-report.json

# detect towers over a revision range
sh scripts/fastcycle/review/tower_detector.sh \
  --range origin/main..HEAD --out tower-report.json

# scope to a path, and tune the thresholds
sh scripts/fastcycle/review/tower_detector.sh \
  --path scripts/fastcycle/gates --min-branch-commits 3 \
  --refractor-ratio 0.6 --out tower-report.json

# pin the repository explicitly
sh scripts/fastcycle/review/tower_detector.sh \
  --repo /abs/path/to/repo --range HEAD~200..HEAD --out tower-report.json
```

## Exit codes

`0`, `1`, `2` and `3` are delegated verbatim from `lib/tower_detector_run.py`; `4` is this dispatcher's
own.

| Code | Meaning |
| --- | --- |
| `0` | Ran cleanly, **zero findings**. |
| `1` | Ran cleanly, **at least one finding** — advisory only. |
| `2` | Usage/argument error. |
| `3` | Git/repository resolution error. |
| `4` | No usable `python3` interpreter found. |

Exit `4` is the one precondition this shell layer checks itself, kept distinct from every code the
library owns so a missing interpreter is never confused with a finding or a repository problem.

## Edge cases

- **None of `--item` / `--range` / `--path`.** Rejected by the library's `argparse` → exit `2`.
- **`--repo` pointing outside a repository.** Exit `3` (git resolution), not `2`.
- **A shallow clone.** History is truncated, so towers older than the clone depth cannot be seen. The
  detector reports honestly from the history it has; it does not claim completeness.
- **`--refractor-ratio` outside `0.0`–`1.0`.** Argument error (`2`).
- **`--min-branch-commits` too high.** Yields zero findings — an absence, not proof of absence.
- **A finding.** Exit `1` is informational. Do not wire this into a blocking gate without a recorded
  decision: §11.4.269 keeps an ungoverned heuristic from adjudicating acceptance.

## Internal behaviour

1. Uns   ets the git-locating `GIT_*` variables.
2. Requires `python3`; `exit 4` if none is usable.
3. Execs `review/lib/tower_detector_run.py` with the caller's arguments unchanged (pass-through only —
   no argument validation is duplicated in the shell layer).
4. The library walks history, groups commits by item token, applies the branch-adding AND-NOT
   classification, and writes `--out`.
5. Exit status comes from the library (or `4` from this layer).

## Related scripts

**Calls** `scripts/fastcycle/review/lib/tower_detector_run.py`.

Sibling dispatchers using the same pattern: `scripts/fastcycle/review/precheck_pack.sh` and
`scripts/fastcycle/gates/io_trace.sh`.

Research provenance: `docs/research/fast_dev_cycles_acceleration_2026-10/FINDINGS.md` section S6
(research-derived shortlist item 4). Anchor: §11.4.250 (heuristic tower ⇒ debug the primitive),
§11.4.269 (advisory-only).

See also `docs/scripts/precheck_pack.sh.md` and `docs/scripts/review_record.py.md`.

## Last verified

2026-12-04 — `bash -n scripts/fastcycle/review/tower_detector.sh` → exit `0`. `sh
scripts/fastcycle/review/tower_detector.sh` with no arguments exits `2` (the library's `argparse`
rejects the absence of `--item`/`--range`/`--path` and of `--out`).
