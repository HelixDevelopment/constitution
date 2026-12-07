# cm_generated_artifacts_single_writer_mutation_test.sh

**Revision:** 1
**Last modified:** 2026-12-07T14:34:44Z

| Field | Value |
| --- | --- |
| Path | `scripts/gates/cm_generated_artifacts_single_writer_mutation_test.sh` |
| Pairs with | `scripts/gates/cm_generated_artifacts_single_writer.sh` |
| Created | 2026-12-08 |
| Status | active |
| Anchor | §1.1 (mutation-paired gates), §11.4.115(F) (a guard that has never failed is unvalidated) |

## Overview

The §1.1 paired mutation test for `CM-GENERATED-ARTIFACTS-SINGLE-WRITER`. It proves, on real
throwaway git repositories, that the gate CAN fail — and that it fails for the right reason.

Two halves:

**Part 1 — the fixture matrix (9 real repositories, one commit set each).** The REAL gate is run
against every fixture and its verdict must be the expected one.

| Fixture | Shape | Expected |
| --- | --- | --- |
| `CLEAN` | source and derivative change in the same commit | PASS (0) |
| `MARKED` | uncaused change carrying `Regenerate: <path> — <reason>` | PASS (0) |
| `TWIN-UNCAUSED` | the export twin moves, its `.md` does not | FAIL (1) |
| `DERIV-UNCAUSED` | a declared derivative moves, no declared source does | FAIL (1) |
| `BARE-MARKER` | `Regenerate:` present with no reason | FAIL (1) |
| `NO-SOURCES` | the declared source never changes | FAIL (1) |
| `NO-TWINS-ROW` | twins tracked, exporter set undeclared | BLIND (2) |
| `STALE` | a declared artefact that is not tracked | BLIND (2) |
| `EMPTY-SOURCES` | a declared artefact whose cause set is empty | BLIND (2) |
| `NOTHING` | no twin, no declared derivative | SKIP (3) |

Part 1 alone would pass on a classifier that happens to be right today, so it is not the load-bearing
half.

**Part 2 — the classifier mutants (7).** The classifier is copied to a scratch directory, ONE defect
is injected per mutant, and the gate is pointed at that copy through
`HELIX_GENERATED_ARTIFACT_CLASSIFIER` (honoured only under `HELIX_TEST_MODE=1` with a path under the
temp root, `scripts/lib/gate_env_override.sh`). A mutant MUST change at least one fixture verdict —
i.e. be **killed**. A surviving mutant means the gate cannot see that defect class, which is
§11.4.115(F) unvalidated instrumentation.

| Mutant | Injected defect | Killed by |
| --- | --- | --- |
| `M1-CAUSE-ALWAYS-TRUE` | every derivative change counts as caused | every FAIL fixture becomes PASS |
| `M2-NO-TWIN-CLASS` | export twins are never suspects | `TWIN-UNCAUSED` becomes PASS |
| `M3-BARE-MARKER-ACCEPTED` | a `Regenerate:` line with no reason counts | `BARE-MARKER` becomes PASS |
| `M4-NO-EMPTY-SOURCE-REFUSAL` | an empty cause set is not refused | `EMPTY-SOURCES` becomes FAIL |
| `M5-NO-TWINS-ROW-REFUSAL` | an undeclared exporter set is not refused | `NO-TWINS-ROW` becomes FAIL |
| `M6-NO-STALE-REFUSAL` | a declaration naming nothing is not refused | `STALE` becomes PASS |
| `M7-DIR-SOURCE-IGNORED` | a `/`-terminated source stops matching | caused fixtures become FAIL |

`M7` is deliberately the opposite polarity of `M1…M6`: it makes the gate refuse a **legitimate**
change, so the matrix proves both failure modes (a miss and a false refusal) are visible.

If a mutation anchor no longer matches the classifier exactly once, the test reports the mutant as
**NOT APPLIED** and fails — a mutation that silently does not apply proves nothing (§11.4.201(6)).

## Prerequisites

* `bash`, `git`, `python3`.
* Nothing else: every fixture is built in `mktemp -d` and removed by an `EXIT` trap. The inspected
  repository is never touched, and git identity/config are pinned so the fixture commits are
  reproducible.

## Usage examples

```bash
scripts/gates/cm_generated_artifacts_single_writer_mutation_test.sh ; echo "rc=$?"
# META: PART1 baseline: BARE-MARKER=1 CLEAN=0 DERIV-UNCAUSED=1 EMPTY-SOURCES=2 MARKED=0 ...
# META: MUTANT M1-CAUSE-ALWAYS-TRUE killed — verdicts changed
# ...
# META: fixtures=10 mutants=7 mutants_killed=7 mutants_survived=0
# META: PASS — every fixture classified as expected and every mutant killed
```

## Edge cases

* **`HELIX_TEST_MODE=1` is exported by the test.** Without it the gate ignores the path override and
  every mutant would be classified by the real classifier — the run would report survivors that are
  not survivors. The test sets it itself.
* **A fixture that the gate cannot even read** (a broken registry) is expected to be BLIND, not PASS:
  the matrix asserts the verdict code, so a gate that swallowed a bad registry as clean would fail
  `STALE` / `EMPTY-SOURCES` / `NO-TWINS-ROW`.
* **Temp-dir cleanup** is a trap on `EXIT`; a killed run leaves nothing in the repository, only a
  `mktemp` directory the OS reclaims.
* **`NOTHING` carries a comment-only registry on purpose.** With no registry at all the gate is
  correctly BLIND; the SKIP case is a project that HAS a registry and no derivative in the tree.

## Internal behaviour

1. Resolve gate and classifier; require `python3`; create the sandbox.
2. Build the 10 fixtures as real git repositories with real commits.
3. Run the real gate over each fixture and compare the 10 verdict tokens to the expectation.
4. Apply the 7 mutations by exact single-occurrence string replacement on a copy of the classifier,
   assert each mutant still parses, then run the whole fixture matrix under it and require the
   verdict vector to differ from the baseline.
5. Report killed/survived counts and a single PASS/FAIL line.

## Related scripts

* `scripts/gates/cm_generated_artifacts_single_writer.sh` — the gate under test.
* `scripts/gates/lib/generated_artifact_causality.py` — the classifier the mutants are injected into.
* `scripts/lib/gate_env_override.sh` — the guard that lets the test point the gate at a scratch
  classifier without opening the same door for a stray environment variable.
* `scripts/gates/gate_mutation_class_coverage.tsv` — declares this pair's mutation class.

## Honest boundary (§11.4.6)

The mutants are authored by the same person who wrote the classifier, so they prove the gate's
decision points are load-bearing **for the defects modelled here**; they do not prove the absence of a
defect class nobody thought of (§11.4.118). The fixture matrix exercises the classifier's decisions,
not the repository's real history — that is what running the gate against real ranges is for, and the
findings document records the result of doing so.

## Last verified

2026-12-08 — `fixtures=10 mutants=7 mutants_killed=7 mutants_survived=0`, `META: PASS`.
The fixture count in that line is COUNTED from the sandbox, never typed: the first draft printed
`fixtures=9` for ten directories, which is the same class of hand-written claim this change exists
to stop.
