# test_consumer_required_mutations.sh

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

The paired §1.1 mutation sweep for `fc_require_items` in `tests/lib/consumer_required.sh` — review round 2
CR-1/CR-2/CR-3 of the full-suite fix vehicle, extended through rounds 4, 5 and 6.

It is the **mutations variant** of `test_consumer_required_helper.sh`: one mechanism (mutate the helper, run the
helper suite against the mutant, require a kill), two files. The helper suite proves the guard behaves; this one
proves the guard's assertions are load-bearing. Both are needed — a suite that cannot fail proves nothing.

The mutant catalogue is the interesting artifact. It is organised by the *decision leg* it attacks, not by
symptom, after the round-4 finding that the suite at 97/0 still let **MG10, MG11, MG13, MG14, MG15 survive**
(RED first, per round 5). Each entry carries its provenance: `MG1` = "a register with no known id column SKIPs
(the CR-1 shape: an unanswerable query read as 'absent')", `MG5` = "the prefix character check dropped (ids are
interpolated into SQL: `A'X-1` would reach the query)", `MG9` = "only the first id column found is examined",
`MG20` = "`-readonly` dropped from the pragma call: an absent path gets a 0-byte file", `MG21` = "LIKE to GLOB,
case-sensitive prefix".

## Prerequisites

- `bash`, real `sqlite3` (fixture DBs cannot be built without it), `mktemp`, `python3`.
- The helper under sweep at `tests/lib/consumer_required.sh`, and `test_consumer_required_helper.sh` beside it —
  the sweep runs *that* file, not a reimplementation.
- Roughly one helper-suite run per mutant, so wall-clock scales with the catalogue size; `--sweep JOBS`
  parallelises.

## Usage examples

```bash
# verify every mutant is killed (or is a registered equivalent)
bash scripts/fastcycle/tests/test_consumer_required_mutations.sh
```

```bash
# regenerate the sweep site registry and verify coverage, N-way parallel
bash scripts/fastcycle/tests/test_consumer_required_mutations.sh --sweep 8
```

The single documented flag is `--sweep [JOBS]`, where `JOBS` is a **positive integer**; `0`, `-1` and `abc` are
refused. `--sweep` takes **no mutant ids** — naming one is a usage error. Without `--sweep` the file runs the
catalogue mutant-by-mutant in the foreground.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Pass: every mutant either KILLED or a **registered equivalent**, `survived=0` and `not_applicable=0`. |
| `1` | At least one mutant `SURVIVED`, at least one mutant could not be applied (`not_applicable`), or the sweep's own coverage/staleness verdict failed. |
| `2` | Usage error: a non-positive-integer `JOBS`, a `--sweep` call naming mutant ids, or a `mktemp` failure. |
| `77` | `SKIP` with `reason=topology_unsupported`: `sqlite3` is not installed, so the fixture DBs cannot be built. |

What matters beyond the numbers:

- **The final status is a two-clause conjunction with no `exit`.** The tail is
  `[ "$survived" -eq 0 ] && [ "$bad" -eq 0 ]`, so `0` requires both, and the summary line
  `SUMMARY mutants=<n> killed=<k> survivors=<s> not_applicable=<b>` is the only place the three counters are
  visible. A duplicate `mktemp` failure is `2` via `echo "mktemp failed" >&2`.
- **"Survived" and "not applicable" are different failures.** A mutant whose anchor no longer matches is
  `not_applicable` (the mutation could not be built); a mutant the suite fails to catch is `survived`. Both
  fail the run, and the header explains that a survivor which only the *real* suites would catch "must be
  probed on the real helper" — Part 4 is skipped for a copy, and Part 3b replaying the symlinked-canon layout
  does not cover everything.
- **`--sweep`'s inner verifier has its own two codes.** `sweep.py check DIR REGISTRY` exits `1` on an uncovered
  site or a stale registry key (cheap, runs no test); `sweep.py verdict DIR REGISTRY` exits `1` unless survivors
  are *exactly* the registered equivalents. Both surface as the file's `1`, so a coverage gap and a genuine
  survivor are indistinguishable from the exit status alone.
- `2` for `mktemp` is the same misfiling as in the two sibling suites, and `77` for a missing `sqlite3` matches
  the family convention rather than C-001's `4`.

## Internal behaviour

- Copies the helper into a `mktemp` tree and applies **one** mutant per run: an exact string replacement whose
  anchor must occur exactly once. A helper that needs a *k-th* identical code line is handled by appending `~N`
  to the hash (`h = "%s~%d" % (h, dup[h])`) — the file notes this exists because there are three separate
  `exit 77` lines.
- Runs `test_consumer_required_helper.sh` against the copy via `FC_HELPER_UNDER_TEST`; Part 4 (real suites) is
  skipped for a copy, and Part 3b replays the symlinked-canon layout against it instead (CON-183).
- **A mutant is KILLED only when the helper test exits `1` AND prints at least one `NOT ok` line.** An exit `1`
  with no `NOT ok` line does not count — the output shape is part of the verdict, not just the status. This is
  the single most important internal rule, because it is what stops "the suite crashed" from being read as
  "the suite caught it".
- A **baseline** run of the unmutated copy must pass first; a mutant matrix on top of an already-red suite would
  report everything killed for the wrong reason.
- The embedded registry maps exit-code shapes to acceptable alternatives, e.g. `("exit", "exit77", r"exit 77",
  ["exit 0", "exit 1", "return 77"])` and `ret0` whose alternative is
  `{ echo "SKIP: m reason=topology_unsupported"; exit 77; }` — so an equivalent rewrite of the skip path is
  registered rather than chased as a survivor.

## Edge cases

- **Run time is the main cost.** One helper-suite run per mutant, and the catalogue is large; `--sweep JOBS` is
  the intended acceleration, at the price of host load.
- **Every mutant is anchor-coupled to helper source text.** A refactor produces a wall of `not_applicable`, which
  fails the run — correct, but it looks like a regression.
- **`m2_half` is referenced as the only thing that killed `MG17` at round 5** — evidence that a mutant's kill can
  depend on an unrelated case, which is why the round-6 catalogue adds one mutant per remaining input axis
  (L11..L17).
- **Not covered:** the real `cycle_report` suites' own assertions (Part 4 territory), and any mutant of the
  *helper suite* itself — only the helper is mutated.
- The operator authorised round 6 for CON-169/CON-174/CON-031 under §11.4.276(G) on 2026-11-10; the header
  records that authorisation inline, which is why the catalogue grew past the default round budget.

## Related scripts

- `test_consumer_required_helper.sh` — the suite this file mutates against; its `Part 3` leg table is the
  structural basis the round-5 catalogue mirrors.
- `test_consumer_required_helper_l29_skip_r1_regression.sh` — the narrower CON-222/CON-223 guard; it asserts the
  `77` verdict path this sweep also registers as an equivalent.
- `scripts/fastcycle/tests/lib/consumer_required.sh` — the helper under mutation.
- `docs/scripts/fc_common.md` — the C-001 codes this file deliberately departs from (`2`, `77`).
