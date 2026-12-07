# churn_rank.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:10:00Z |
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

`churn_rank.py` computes **per-component age and churn from git** so the top decile can feed the
§11.4.132 / §11.4.189 risk-ordered validation queue: components touched most recently and most often are
where a regression is most likely to hide, so they get validated first.

It ranks; it does **not** validate. The `T-C10` backstop run on the closing artifact is a separate later
task, and this tool's own output-correctness contract stops at producing the ranking. Reading its output as
"these components passed" is a category error.

No `contracts/*.md` file names this tool. Its binding definition is
`tests/fixtures/churn_rank/README.md`, authored alongside the RED test `tests/test_churn_rank_red.sh`.

## Prerequisites

- `python3`.
- A git repository per `--repo-roots` entry, with real commit history — age and churn are measured from
  commit metadata, so a shallow clone or a squashed import distorts both metrics.
- A `--components-file` naming, per component, the repo-relative paths it owns.

## Usage examples

```bash
python3 scripts/fastcycle/closure/churn_rank.py \
  --as-of 2026-12-04 \
  --components-file components.json \
  --repo-roots repo-roots.json \
  --out churn.json
```

```bash
# same inputs twice, comparing the canonical body of both runs
python3 scripts/fastcycle/closure/churn_rank.py --as-of 2026-12-04 \
  --components-file components.json --repo-roots repo-roots.json \
  --out churn.json --determinism-check
```

`--as-of` is **required** and never defaulted from the current clock (C-003: a time-windowed tool takes
`--as-of <YYYY-MM-DD>` and requires it). Every measured path's history is bounded to commits whose
commit-date is on or before that date, in *every* named repo.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Ranking computed, result written. |
| `1` | `--determinism-check` mismatch — a unified diff goes to stderr and nothing is written. |
| `2` | Usage error: a missing required flag, or a component naming a repo absent from `--repo-roots` (C-001 row 2). |
| `3` | The counting mechanism itself is not trustworthy this run; **no result file is written** (C-001 row 3). |
| `4` | `BLIND` — a required input could not be read, so no honest verdict is possible (C-001 row 4). |

The distinction between `3` and `4` matters: `3` says "the measurement is unsound", `4` says "a git
subprocess faulted mid-run". A caller that treats either as "no findings" gets an empty ranking and reports
a clean risk order for a tree nobody measured.

## Internal behaviour

- A component may bundle paths **across different git repositories** (main monorepo plus submodules), so
  ranking is per component, not per repo. Two components sharing one path are ranked independently.
- `--determinism-check` re-runs the same measurement and compares the **canonical body only** — the
  `run_meta` block is excluded from `body_hash` (the same exclusion `lib/fc_common.py` defines, and for the
  same reason: `run_meta` legitimately differs per run). The check fails the run; it never forces exit `0`
  regardless of the result's own content.

## Edge cases

- **A brand-new path** has no history; age is zero rather than "infinitely risky". Treat a ranking that
  puts an untouched file first as a signal that history is missing, not that the file is safe.
- **A path that no longer exists** is still ranked from its history — deletion is churn.
- **A repo alias in `--components-file` with no `--repo-roots` entry** is a usage error (`2`), never a
  silently skipped component.
- **`--as-of` in the future** is legal and returns the full history; it is not a freshness check.

## Related scripts

- `reopen_rate.py`, `escape_classify.py` — the other closure-side metrics; `reopen_rate.py` also refuses
  to emit a ratio over mismatched populations.
- `lib/fc_common.py` — the canonical emit path, `body_hash` and `--determinism-check` implementation.
- `scripts/fastcycle/verify/gate_determinism_sweep.py` — the same three-value verdict vocabulary applied to
  gate determinism.
