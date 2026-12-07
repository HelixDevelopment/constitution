# test_collect_baseline_red.sh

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

The first regression guard for `cycle/collect_baseline.py` (T045), written because the T048 restart round-1
review **R6 (F14)** found the module had *no test at all* while F9, F12, F21 and F22 were open inside it. It
drives the **real** `collect_baseline.py` end to end — with the real `select_sample.py` and the real
`baseline_replay.sh` underneath — against a hermetic fixture, never this project's own tracker DB or its
multi-GB tree.

Each case is tagged with the finding it pins, and the tag is what a `CB_ONLY` run selects:

| Tag | What it pins |
| --- | --- |
| `C-F12` | an ambient `FC_OUT` (the `fc_common` determinism-check env var) must not hijack the per-item freeze/replay child processes |
| `C-F9` | per-type medians pool **PASS runs only** — a crashed or FAILed run is not a gate-speed measurement |
| `C-F21` | `--replay-item-ids` naming an id outside the sample is refused; the "owed follow-up" note appears only for a genuinely reduced run |
| `C-F22` | the reopen rate's numerator is matched to its denominator (reopened **after** an in-window closure), so it can never exceed `1` |
| `C-HE` | a harness failure (a gate that cannot start) makes the run exit `4` — and the baseline is still written, with the reason per item |
| `C-FRESH` | a `--fresh-execution-json` path that does not exist is refused |
| `C-V43` | "DEC-36 protocol met" is written only when **every** duration-eligible item really has ≥ 10 measured PASS cold and warm runs; a crashed-everything run, a zero-item sample, or a zero-measured run exits `4` and never claims the protocol |
| `C-V411` | the token baseline never claims a corpus search this tool did not perform |
| `C-V413` | an item id that could escape `--out-dir` as a path (`/`, `..`, NUL, whitespace) is refused before anything is written |
| `C-FRESHJ` | a `--fresh-execution-json` that exists but is not a JSON object is refused **at start-up** (exit `2`), before any work |
| `C-ONDATE` | the reopen queries compare the **calendar day** of `on_date` (`substr 1..10`), so a row timestamped on the window's last day is in the window |

## Prerequisites

- `bash` (`/usr/bin/env bash`, `BASH_SOURCE` used for `HERE`).
- `python3`, `git`, `sqlite3`, `mktemp`.
- The tool under test, resolved as `${FC_CB_UNDER_TEST:-$FC/cycle/collect_baseline.py}`; likewise
  `FC_BR_UNDER_TEST` for `baseline_replay.sh`. If `$CB` does not exist the suite exits `1` immediately with
  `NOT ok collect_baseline.py not found at $CB`.
- A scratch git repo whose commit subjects name the sample items, and a scratch sqlite DB with the two tables
  `select_sample.py` reads — both built by the suite itself.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_collect_baseline_red.sh
```

```bash
# run only two cases (space-separated tags against the CB_ONLY list)
CB_ONLY="C-F21 C-V413" bash scripts/fastcycle/tests/test_collect_baseline_red.sh
```

```bash
# paired-mutation runner: point the suite at mutated copies of the tool and its replayer
FC_CB_UNDER_TEST=/tmp/mut/collect_baseline.py \
FC_BR_UNDER_TEST=/tmp/mut/baseline_replay.sh \
  bash scripts/fastcycle/tests/test_collect_baseline_red.sh
```

Three environment variables, all documented in the header: `FC_CB_UNDER_TEST`, `FC_BR_UNDER_TEST`, `CB_ONLY`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every **selected** case held — `SUMMARY pass=N fail=0` or the suite's `[ "$FAIL" -eq 0 ]` tail satisfied. |
| `1` | At least one selected case did not hold, **or** the tool under test was not found (immediate exit). |

Points that matter:

- **No explicit `exit 0`.** The last statement is `[ "$FAIL" -eq 0 ]`, so success is that test's status. Add a
  line after it and the contract changes silently.
- **`CB_ONLY` narrows the pass claim.** With one tag selected, `pass=1 fail=0` and exit `0` say nothing about
  the other ten cases; nothing in the output records which tags were skipped unless you read `CB_ONLY` back.
- **The asserted codes are the SUT's, not this suite's.** The suite *asserts* `collect_baseline.py` exits `4`
  (harness error, crashed-everything, zero-item sample, zero-measured run, unsafe item id) and `2` (refused
  `--replay-item-ids`, missing or non-object `--fresh-execution-json`). It also asserts one case where the
  correct SUT behaviour is **exit `0`** — `--skip-gate-replay` is an honest dry run — while requiring that its
  note does *not* claim the DEC-36 protocol. The suite itself only ever emits `0` or `1`.
- Failure lines are prefixed `NOT ok` (not `FAIL`), so a log scraper that greps for `FAIL` finds the SUT's
  messages and misses the harness's.

## Internal behaviour

- Unsources the 14 `GIT_*` repository-locating variables first (`git-env-hermetic`), then resolves `HERE`,
  `FC` and the two under-test paths.
- `cb_sel <tag>` returns `0`/`1` from a `case " $CB_ONLY " in *" $1 "*)` match and is a no-op selector when
  `CB_ONLY` is empty — so case selection is one helper, not eleven duplicated guards.
- Builds one scratch repo and one scratch sqlite DB, then a fake gate whose body is
  `[ -f crash.flag ] && exit 2; sleep 0.4; exit 0` — the `crash.flag` is how a case flips a *measured* run into
  a *crashed* one without a second fixture.
- `C-FRESH` and `C-FRESHJ` are deliberately split because the same flag has two different correct answers: a
  **missing** file is `exit 2` with a message saying the file is missing, while a **truncated / non-object**
  file used to be parsed only after the hours-long replay loop and crashed with a traceback so `baseline.json`
  was never written. `C-FRESHJ` asserts the refusal now happens at start-up, names the file, writes nothing and
  emits no traceback.
- `C-V43` is proven from both sides: all-crashed (`10/10 × 6 items`, `0` measured) must exit `4` and must not
  claim the protocol; `--skip-gate-replay` must exit `0` and *still* not claim it.
- `C-V413` injects item ids containing `/`, `..`, NUL and whitespace and requires each refusal to name the id
  and write nothing under `--out-dir`.
- `C-ONDATE` is a direct falsification of the pre-fix shape: a bare `BETWEEN` compared a timestamp string
  against a date string and dropped a row timestamped on the window's last day.

## Edge cases

- **The fixture is intentionally tiny and single-repo**, so nothing here exercises multi-repo ranking, cache
  behaviour under a shared ledger, or concurrency between freeze and replay children.
- **`C-F12` depends on `FC_OUT` being inherited**; an environment that strips it before the suite runs makes the
  case vacuous while still printing `ok`.
- The `sleep 0.4` in the fake gate plus `10` runs per item puts a floor on wall-clock; `CB_ONLY` is the intended
  way to make an iteration fast, not a shorter sleep.
- **A mutant that fails to start** produces `rc` values the cases read as ordinary mismatches; nothing
  distinguishes "mutant is broken" from "mutant is wrong" in the summary line.
- No network, no device, and no write outside the scratch root.

## Related scripts

- `scripts/fastcycle/cycle/collect_baseline.py` — the module under guard.
- `scripts/fastcycle/cycle/select_sample.py` and `baseline_replay.sh` — the real collaborators the suite drives
  instead of stubbing them (§11.4.289).
- `lib/fc_common.py` — the source of the `FC_OUT` variable `C-F12` is about.
- `test_check_deps.sh` — the sibling harness in this group; note it has **no** case selector, only
  `FC_TEST_FAILFAST`, which is the opposite knob.
