# `tests/deepwiki/mutation_test_deepwiki_hook_wiring.sh`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:18:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [The mutants](#the-mutants)
- [Control (golden-FALSE, §11.4.201(1))](#control-golden-false-1142011)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

**Authority:** §1.1 (mutation-paired gates) · §11.4.115(F) (verdicts must be able to fail) · §11.4.201(1) (golden-FALSE)

## Overview

The paired mutation for the DeepWiki hook wiring. It takes `scripts/post_update_hook.sh`, applies three single-point
mutations to a **copy**, and requires `tests/deepwiki/test_deepwiki_hook_wiring.sh` to go **RED** on each of them.

A wiring test that no mutation can break is a bluff test (§1.1): it would still pass if the step were deleted
(§11.4.196(F) *configured is not in use*), if the offline promise were quietly dropped, or if a third-party outage
were allowed to fail a consumer's constitution pull.

## Prerequisites

- `bash` 4.4+, `python3`, `git`. No network.

## Usage examples

```bash
bash tests/deepwiki/mutation_test_deepwiki_hook_wiring.sh      # exit 0 = control green + 3/3 mutants killed
DEEPWIKI_WIRING_KEEP=1 bash tests/deepwiki/mutation_test_deepwiki_hook_wiring.sh   # keep mutant copies + logs
```

Exit codes: `0` every mutant was caught and the control is green · `1` a mutant **survived** (or the control was
red) · `2` environment error — including *a mutation that could not be applied*, which is an error and never a pass.

## The mutants

| Mutant | Mutation to `post_update_hook.sh` | Expected RED |
| --- | --- | --- |
| `W-M1` | the `run_step sync_deepwiki_badge` invocation line is deleted (the step is defined but nothing calls it) | `W1 indexed` (and W4/W7/W8, which expect the step's output) |
| `W-M2` | the `offline` mode stops passing `--offline`, so "offline" reaches the network | `W4 offline` (connection count > 0) |
| `W-M3` | the `CANNOT-DETERMINE` branch does `return 1`, so an outage fails the hook | `W3 cannot-determine` (hook exit non-zero) |

## Control (golden-FALSE, §11.4.201(1))

Before any mutant runs, the **unmodified** hook must leave the wiring suite GREEN with **all eight cases PASSing**.
A mutation test that is already red on the pristine tree proves nothing about its mutants, so a red control aborts
with exit `1`.

## Edge cases

- **A mutation that does not apply is an error, not a pass.** Each mutant asserts its target text is present before
  rewriting; missing text exits `2`. Silently skipping a mutation is exactly the bluff §11.4.6 forbids.
- **Never touches the repository.** Every mutant is a copy under `mktemp -d`, handed to the suite through
  `DEEPWIKI_WIRING_HOOK_SRC`; the suite's own fixtures are separate temp directories.
- **No network.** The suite it drives uses loopback fakes only.

## Internal behaviour

1. Runs the wiring suite against the pristine hook and requires exit `0` plus a `PASS` line for every case id.
2. For each mutant: copies the hook, applies the documented single-point text mutation (asserting the target exists),
   runs the suite against the copy, and requires a non-zero exit **with the named case failing**.
3. Reports `KILLED`/`SURVIVED` per mutant and a final `RESULT:` line.

## Related scripts

- `tests/deepwiki/test_deepwiki_hook_wiring.sh` — the suite under mutation.
- `scripts/post_update_hook.sh` — the file mutated (only by copies).
- `scripts/deepwiki/mutation_test_deepwiki.sh` — the engine's own mutation suite.

**Last verified:** 2026-12-04 — control green, `3/3` mutants killed, ~37 s wall clock, no network.
