# test_churn_rank_red.sh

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

The T090 RED test for `closure/churn_rank.py` — SpecKit-004 "fast-dev-cycles", Phase 6 / User Story 3,
`plan.md` T-D05, `SC-004`. It is unusual among the fastcycle guards because the *tool's absence* is part of
what it asserts, and it is written to **self-flip to GREEN** once the implementation lands rather than
rotting.

Four sequentially-numbered claims, which is what the file's sections A–D each prove:

- **(A)** the tool is genuinely absent — a *measured* control needle, not an assumption (§11.4.6): at authoring
  time `scripts/fastcycle/closure/` was confirmed to hold nothing but `.gitkeep`.
- **(B)** the mechanism the real tool will rely on — `git log --follow --oneline -- <path>` per-file commit
  counts, with **rename tracking load-bearing** — is genuinely sound *on this host*, proven by real git
  invocations (§11.4.273: the path is part of the instrument).
- **(C)** the "frozen history" a determinism claim rests on is itself reproducible: two independent rebuilds of
  the fixture repo are **commit-SHA-identical**, checked *before* any claim about the tool's determinism (C-003).
- **(D)** the real tool, invoked through three real code paths — frozen synthetic history (determinism), a
  golden-bad missing path, and the real project's own live git history — produces the outcome the contract
  predicts.

The contract is explicitly **not** from a `contracts/*.md` file: the header calls the assumed CLI contract
"UNCONFIRMED by any contracts/ file, DEFINED here, binding-if-adopted on T099's implementer", and points at
`fixtures/churn_rank/README.md`, following the precedent of `fixtures/io_trace/README.md` and
`fixtures/verdict_cache/README.md`.

## Prerequisites

- `/bin/sh`, real `git`, `python3`, `mktemp`.
- **The consumer checkout must be present.** The file sources `tests/lib/consumer_required.sh` and calls
  `fc_require_consumer device/rockchip/atmosphere/presenter` at load time — on a constitution-only checkout
  this bails out before any case runs rather than failing.
- `fixtures/churn_rank/build_frozen_repo.sh` (the frozen-repo builder) and
  `fixtures/churn_rank/golden_bad_missing_path.json` must exist; each missing fixture is reported as its own
  `FAIL`, never skipped silently.
- The two ATM-277 files identified from `docs/Fixed.md:5062`, `docs/Fixed.md:5188` and the `## ATM-277`
  heading in `docs/Issues.md:231` — they are the control needle, and they live in two different repositories
  (the presenter submodule and the parent monorepo), which is why ranking is per *component*, not per repo.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_churn_rank_red.sh
```

```bash
# the golden-bad path, invoked the way the suite does it (exit 1 expected)
python3 scripts/fastcycle/closure/churn_rank.py --as-of 2026-09-29 \
  --components-file tests/fixtures/churn_rank/golden_bad_missing_path.json \
  --repo-roots repo_roots.json --out /tmp/gb.json
```

No flags and no environment variables of its own. `--as-of 2020-06-01` is used for the frozen-history
determinism pair and `--as-of 2026-09-29` for the golden-bad and live-needle cases.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Everything the file expects held: `== Summary: ok N / NOT ok 0 ==`. |
| `1` | Any `FAIL` recorded (`FAIL -gt 0` at the tail). **On a tree without `churn_rank.py` this is the expected result** — the header says so: "today: RED, expected FAIL>0 for every 'tool invocation' check". |

Points that will mislead a naive caller:

- **RED polarity.** A `1` here does *not* mean the guard is broken. Before T099 lands, the tool-invocation
  checks (contract 1/3, 2/3, 3/3) are each recorded as `bad` with the note `SKIPPED (tool absent)` — a
  *skipped* check is deliberately counted as a failure, because a skipped contract check proves nothing.
  Sections B and C (real git, real fixture rebuild) are expected to pass even today.
- The suite never uses `2`, `3` or `4`. A `churn_rank.py` that exits `4` (`BLIND`) inside a contract check is
  read as an ordinary mismatch — `FAIL ... got rc=4` — not as an honoured verdict. A caller reading only the
  suite's status cannot tell "tool blind" from "tool wrong".
- Two different `bad`/`ok` vocabularies appear in stdout: the harness's `PASS:` / `FAIL:` prefixes, and the
  advisory `ok` / `NOT ok` / `RED:` echo lines from Section A. Only the counted `PASS:`/`FAIL:` lines affect
  the status.

## Internal behaviour

- **Section A** (`[ -f "$TOOL" ]`) prints either `RED: ... is absent` or `ok tool exists ... T099 has landed`;
  the two branches switch which later sections are meaningful, and both branches then run them.
- **Section B** exercises real `git log --follow` on a scratch repository built with a rename, to prove the
  rename-tracking premise rather than assume it.
- **Section C** rebuilds the frozen fixture repo twice from `build_frozen_repo.sh` and compares commit SHAs;
  a mismatch fails *before* the determinism claim is evaluated, so a nondeterministic builder cannot masquerade
  as a nondeterministic tool.
- **Contract check 1/3** runs the tool twice against two independently rebuilt but SHA-identical frozen repos
  and compares the JSON with `run_meta` **popped from both sides** before equality — the same exclusion
  `lib/fc_common.py` makes for `body_hash`.
- **Contract check 2/3 (golden-bad)** requires `rc=1`, the literal missing filename
  `THIS_PATH_DOES_NOT_EXIST_5f9c2a1b.txt` present in the output, and — the load-bearing part — that
  `"churn_commits": 0` does **not** appear for it. Reporting zero churn for an unscannable path is the failure
  mode; the acceptable answer is `UNMEASURED` / `missing_instrument`.
- **Contract check 3/3** is the literal control needle from the task line: ATM-277's files (32 commits) must
  rank in the top decile, and the tool's reported `churn_commits` must equal the live sum the test computes
  itself, so it stays honest as the project's history grows.

## Edge cases

- **The suite is coupled to a live repository's history.** Check 3/3 recomputes the expected commit count at
  run time; if ATM-277's files are moved or renamed, the needle can drift out from under it — the file says the
  paths were "independently identified (§11.4.6, never guessed)", not that they are pinned.
- **Producer ≠ verifier is stated, not merely implied:** the header records that this file authors only the RED
  test and its fixtures and "does NOT implement `closure/churn_rank.py` (T099, a separate later task)".
- **`set -u` is set after the `source` line**, so the consumer-required helper runs without nounset.
- **Not covered:** what the tool does when *every* path in a component is missing (only one missing path is
  fixtured), and behaviour when two components share a path — that is `docs/scripts/churn_rank.md`'s claim,
  tested nowhere here.
- The 14 `GIT_*` repository-locating variables are unset at the top (`git-env-hermetic`, list =
  `CL_GIT_SCRUB_VARS`), so an enclosing hook's `GIT_DIR` cannot redirect the scratch repos.

## Related scripts

- `scripts/fastcycle/closure/churn_rank.py` — the T099 implementation this RED test targets;
  `docs/scripts/churn_rank.md` documents its own `0/1/2/3/4` contract.
- `tests/fixtures/churn_rank/README.md` — the binding-if-adopted CLI contract this file defines.
- `tests/lib/consumer_required.sh` — `fc_require_consumer`, the consumer-checkout skip gate.
- `test_collect_baseline_red.sh` — the sibling harness shape (tagged cases, `PASS`/`NOT ok`) used elsewhere in
  this group.
