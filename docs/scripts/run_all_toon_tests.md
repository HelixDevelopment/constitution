# run_all_toon_tests.sh (`tests/toon/run_all.sh`)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:11:41Z |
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

One entry point for the code-quality suites that guard `scripts/toon/toon_payload.py`: **unit**,
**property/fuzz**, **integration**, **determinism**, **performance**, **security** and the paired **§1.1
mutation** driver. It prints one summary line per class and a final `run_all: PASS|FAIL <k>/<n> classes`.

The suites exist because the module's whole value is a *guarantee* — "the text I hand you decodes back to
your value, or you get JSON, or you get an exception naming the shape I cannot represent". A guarantee
that is only asserted in prose is a bluff; each of the seven classes attacks a different way it could be
false, and the mutation driver proves the assertions have teeth.

## Prerequisites

* bash, Python 3.10+.
* The official TOON library: `pip install toon-format`. **Without it every unit here — the runner and each
  of the seven suites — exits 77 with `SKIP reason=artifact_not_yet_built` as its last line**, rather than
  running a suite that would only exercise the `toon_unavailable` degradation path and report a pass on a
  weaker claim (§11.4.3: a blind run is never a pass). A missing external prerequisite is TOPOLOGY-ABSENT,
  so it is a SKIP and never a FAIL (§11.4.69): the full-suite runner reads any other non-zero status as
  FAIL, which is why the earlier `exit 2` made a clean host permanently red (CON-661 D15, fixed by CON-668).
  Measured un-skip: with the library importable the same seven units run 185 / 1601 / 366 / 33 / 28 / 5 /
  13 assertions and report zero skips, so the guard never hides a case it could judge.
* `tiktoken` for the token-level assertion inside the integration class; its absence is reported by that
  test as a `SKIP ... (tiktoken unavailable)`, never as a pass.

## Usage examples

```bash
tests/toon/run_all.sh                # every class, including the 400-case fuzz sweep and 12 mutants
tests/toon/run_all.sh --fast         # skips the fuzz sweep and the mutation driver
TOON_SKIP_MUTATION=1 tests/toon/run_all.sh          # everything except the mutation driver
TOON_PERF_BUDGET_MS=10000 tests/toon/run_all.sh     # loosen the absolute encode budget
python3 -B tests/toon/test_unit.py                  # any single class, directly
```

Exit codes: `0` every class passed, `1` at least one failed, `2` environment error (missing suite, zero
suites executed), `77` SKIP — the official library is unavailable, or a member suite skipped; the last
non-empty line is then `SKIP reason=<closed code>`, which is the only shape the full-suite runner honours
as a SKIP.

## Edge cases

* **`TOON_MODULE_DIR`** points a suite at another copy of the module; the mutation driver uses it to run
  suites against mutated scratch copies. Unset, the module in `scripts/toon/` is used.
* **Hermetic environment**: the runner clears the caller's `GIT_DIR`, `GIT_*` and `PYTHONPATH`/`PYTHONHOME`
  before running anything, so a nested checkout or an injected path cannot change what is under test.
* **Zero assertions** is a failure inside each suite (`toon_testlib.Harness.finish`), so an empty suite can
  never report PASS (§11.4.1).
* **A mutation target that is not found exactly once** is reported `BLIND` and fails the run: a mutant that
  changed nothing proves nothing (§11.4.201).
* **`--fast`** is for iteration only; the evaluation record cites the full run.

## Internal behaviour

1. Environment gate (`import toon_format`); when it fails the runner prints the cause and then
   `SKIP reason=artifact_not_yet_built` and exits 77. Otherwise each suite is executed as `python3 -B <suite>`,
   and each suite repeats the same gate itself (`toon_testlib.require_encoder`) so a suite invoked directly
   behaves identically to one invoked through the runner.
2. Each suite prints its own `FAIL`/`SKIP` lines and a `<class>: PASS n FAIL m` summary; the runner echoes
   the `FAIL`/`SKIP` lines and the last line, so a passing run stays one line per class.
3. Non-zero exit from a suite counts as a failure and the failing suites are named in the final line —
   except exit 77, which is counted as a SKIP: nothing failed but something could not be judged, so the runner
   emits `SKIP reason=<first member code>` and exits 77 rather than reporting a PASS (a skip is never a pass).
4. The mutation driver's own controls: an **unmutated** copy must pass every suite (golden-good), each
   mutation is applied exactly once, and a surviving mutant is a failure. A mutant that provably changes no
   observable behaviour is accepted only after an **equivalence probe** measures that over the fuzz corpus
   and the real payloads (currently M12, "verification disabled": `EQUIVALENCE: PROVEN over 204 values`).

Read-only on the repository; the mutation driver works in a `mktemp` directory and removes it.

## Related scripts

* `scripts/toon/toon_payload.py` — module under test. Guide: [toon_payload.md](toon_payload.md).
* `scripts/toon/measure_toon_savings.py` — the measurement harness.
  Guide: [measure_toon_savings.md](measure_toon_savings.md).
* `tests/toon/toon_testlib.py` — the shared assertion harness (PASS/FAIL contract, `TOON_MODULE_DIR`).
* `docs/qa/toon_evaluation_2026-12-04/README.md` — the run these suites produced.

## Last verified

2026-12-04 — `run_all: PASS 7/7 classes`: unit 185, property 1,601, security 366, determinism 33,
integration 28, performance 5 assertions, mutation 12/12 (11 killed, 1 measured equivalent).
