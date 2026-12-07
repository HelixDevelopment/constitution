# test_baseline_replay_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

`test_baseline_replay_red.sh` is the T024 baseline guard (SpecKit-004 "fast-dev-cycles", User Story 1) for the
T-A10 **stratified-baseline sampling + replay** mechanism. It pins the exact contract from tasks.md T024 and
plan.md's T-A10 "Protecting tests" clause: *"determinism: two replays of one sample change produce the same
verdict set; the sample selection script is re-run and yields the same item list (control: the known 5 bugs of
the 60-day window are included)."*

The history matters and is documented in the header. This file previously proved `cycle/select_sample.py` and
`cycle/baseline_replay.sh` **absent** and printed three "NOT YET IMPLEMENTED" contract-stub blocks that never
actually ran the contract they described. T043 then landed both tools, which left the file exiting `0`
unconditionally while genuinely testing **nothing** — the exact "stale absence-precondition becomes a permanent
false PASS" defect class this suite independently fixed at the assertion level elsewhere (T023, T025, T036,
T020), one level up, in prose. It was converted to real assertions by the conductor, because T043's implementer
is explicitly forbidden from authoring the tests that gate its own work (producer ≠ verifier).

## Prerequisites

- `bash`, `git`, `python3`, `mktemp -d`.
- `cycle/baseline_replay.sh` and `cycle/select_sample.py` present and executable (presence is itself checked).
- No network. A small throwaway scratch repo is created per case.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_baseline_replay_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All three contracts held (`[ "$FAIL" -eq 0 ]`). |
| `1` | At least one `bad()` assertion fired. |

Only `0`/`1`. The `exit 0` / `exit 1` strings visible inside the file are **generated gate scripts** written
into a scratch directory (e.g. a `gate_true.sh` whose body is `exit 0`), not this harness's own status — do not
misread them as an exit-code contract.

## Internal behaviour

- **Three contracts, each independently reported**: (1) replay determinism, (2) the sample selection script
  re-run yielding the same item list, (3) the 60-day control window containing the known 5 bugs.
- **Deliberate split between a real repo and a scratch repo.** A single deterministic gate-cmd against this
  repository's real `HEAD`/tree is kept **intentionally light**: a real `git worktree add` on a
  multi-hundred-thousand-file tree is slow, so the exhaustive golden-good/golden-bad matrix runs against a tiny
  throwaway scratch repo "near-instant, same code path" — isolating the *assertion* from the repo's tree size
  (§11.4.107(10)/§11.4.201).
- **The golden-bad control needle is a deliberately injected determinism defect**: `replay --determinism-check`
  must detect it, exit `1` and set `deterministic=False` with genuinely differing verdict sets. A determinism
  checker that could not detect a real non-deterministic gate would pass everything.
- **`--min-free-kb 0`** is passed explicitly so the suite is not sensitive to host disk pressure (§12 hygiene
  applied to a fixture).
- **Contract 3 has a skip branch**: if `select_sample.py` is absent or non-executable the section reports
  `bad "contract 3/3 SKIPPED: …"` rather than passing quietly — a skip counts as a failure here, because the
  file's whole defect history was "absent tool read as success".

## Edge cases

- **`--cold-runs 1 --warm-runs 1`** keeps the determinism check cheap; a real user would run more. The fixture's
  job is to exercise the code path, not to characterise stability.
- **`select_sample.py --window-days 60` returning zero Bug-type items** is an explicit failure: the
  known-bugs-included guarantee is bound to that count.
- **A missing `--determinism-check` field** makes `GOOD_DET` empty, which fails the `= True` comparison rather
  than being treated as truthy.
- **Not covered:** whether the sampling is statistically good — the contract is determinism and inclusion, not
  sampling quality.

## Related scripts

- `test_baseline_replay_r2_findings.sh`, `test_baseline_replay_r4_findings.sh`,
  `test_baseline_replay_r6_findings.sh` — the review-finding regression guards for the same tool.
- `test_baseline_replay_worktree_cleanup.sh` — the worktree-leak guard for `do_one_replay()`.
- `cycle/baseline_replay.sh`, `cycle/select_sample.py` — the tools under test.
