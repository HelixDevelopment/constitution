# test_registry_login_mutation_test.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What a survivor means](#what-a-survivor-means)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/sonarqube/tests/test_registry_login_mutation_test.sh` (a test, not a tool).

## Overview

The paired mutation test that proves the registry-login suites are load-bearing rather than decorative. It
copies the sources into a scratch tree, applies ONE small mutation at a time to a COPY, and requires the
matching suite to FAIL. A mutation that survives means the suite never actually checked that decision — the
definition of a bluff gate.

It covers three subjects: `registry_login.sh` (mutants `M1..M26`, `R1..R8`, `F3a..F4`, checked by
`test_registry_login.sh`), and `sonarqube_lib.sh` / `sonarqube_container.sh` / `sonarqube_run_scan.sh`
(mutants `W1..W8`, checked by `test_registry_login_wiring.sh`). After every mutant it also verifies the
ORIGINAL source files are byte-identical (`cmp`), so a mutation can never leak into the tree.

## Prerequisites

- `bash`, `python3` (mutations are applied by a small string-replacement script), `cmp`, `mktemp`.
- The two suites and the sources it mutates, in the same `scripts/sonarqube/` tree.

## Usage examples

```sh
bash scripts/sonarqube/tests/test_registry_login_mutation_test.sh
```

No arguments, no flags. Output is one `ok …` / `FAIL …` line per mutant plus the two baseline lines:

```text
ok   baseline registry_login passes
ok   baseline wiring passes
ok   mutant killed: M1-password-in-argv
…
```

Exit `0` when every mutant is killed, `1` when any mutant survives (or any anchor is missing and the mutation
could not be applied), `2` when `mktemp -d` fails.

## What a survivor means

- **A surviving mutant is a real finding**, not a test-suite annoyance: it names a decision (masking, engine
  preference, env-file mode check, exit-code mapping, login-before-pull ordering) that nothing verifies. The
  fix is a new assertion in the matching suite, not a weaker mutation.
- **An "anchor missing" FAIL** means the mutation's old string no longer exists in the source — the source moved
  and the mutation list is stale. That is reported as a failure on purpose, because a mutation that silently
  applies to nothing would prove nothing.

## Edge cases — what a reader gets wrong

- **Mutants are applied to copies, never in place.** The `cp` into `${TMPDIR}` plus the `cmp` check afterwards
  is the guard; if you edit this file to mutate the real tree you break that guarantee.
- **The suite is slow by construction**: each of the 40+ mutants re-runs a whole suite in a fresh workspace.
  It is a pre-build / release-time check, not something to run in a tight loop.
- **`W5` removes two redundant defences at once** (the xtrace wrapper and the `${!v+x}` test) because either
  alone is enough to keep the suite green — mutating one would survive for a legitimate reason.
- **The mutant names carry their intent** (`M1-password-in-argv`, `M2-no-mode-check`, `M7-fake-success`, …), so
  a survivor tells you exactly which guarantee is unverified.
- **It inherits the fake-engine design** of the suites it drives: no network, no registry, no credentials.

## Side effects

Creates one `mktemp -d` workspace, copies the sources and a `compose/` dir into it, and removes everything on
exit. The live sources are only read.

## Internal behaviour

Copy the four sources into `orig/` → run both suites against the pristine copies (baseline) → for each mutant:
restore the copy, apply the string replacement (`python3` refuses with "anchor missing" when the old text is
absent), run the suite, and require a non-zero result → `cmp` the live sources against `orig/` at the end.

## Related scripts

| File | Relation |
| --- | --- |
| [test_registry_login](test_registry_login.md) | The suite the `M*`/`R*`/`F*` mutants must break |
| [test_registry_login_wiring](test_registry_login_wiring.md) | The suite the `W*` mutants must break |
| [registry_login](registry_login.md) | Subject of the `M*`/`R*`/`F*` mutants |
| [sonarqube_lib](sonarqube_lib.md), [sonarqube_container](sonarqube_container.md) | Subjects of the `W*` mutants |

## Last verified

2026-12-04 (source read, including the mutant list and the two baseline assertions; NOT executed in this pass —
the full mutant sweep is a long run and was not needed to document it).
