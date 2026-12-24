# test_precheck_slicer_c2a_mutants.sh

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

A **mutant-kill suite for another test suite's case**. It proves that case `C2a` of
`test_precheck_slicer_red.sh` asserts a **REAL** shellcheck finding (CON-099 findings F099-2 / F099-3;
§11.4.276(D): *the reviewer's mutants adopted verbatim and shown to fail the suite*).

This is the §11.4.194(6)(d) discipline at the test layer: a case that passes for the wrong reason is
indistinguishable from one that passes for the right reason unless a mutation is shown to break it. Each
mutant runs the *real* test on a **scratch copy** of `scripts/fastcycle`.

| Mutant | What it changes | Expected |
| --- | --- | --- |
| `B0` | baseline, unmutated | **PASS** (the control needle — without it, "all mutants fail" would be satisfied by a broken harness) |
| `M1` (blind) | no user bus, so the pack's shellcheck leg lints **0 files** | `C2a` **FAILs** (rc `1`) — BLIND is not a pass |
| `M2` (nodefect) | the planted `SC2086` defect is removed from the fixture | `C2a` **FAILs** |
| `M3` (nosc) | `shellcheck` is not on `PATH`, so the pack reports an **honest skip** | **PASSes** with a `SKIP` line (F099-3) |
| `M4` (carrier) | the pack's output holds `SC2086` only in its **config echo**, findings emptied | `C2a` **FAILs** — the carrier must not satisfy the assertion |

`M3` and `M4` are the two that make this file worth having. `M3` distinguishes "honest skip" from "silent
pass"; `M4` is the carrier-versus-thing discrimination (§11.4.201(7)(a)) — a finding token appearing in a
config echo is a **carrier**, not a finding, and a naive substring assertion would accept it.

## Prerequisites

- `sh`, `python3`, and a shellcheck-bearing environment (or deliberately not — that is `M3`).

## Usage examples

```bash
sh scripts/fastcycle/tests/test_precheck_slicer_c2a_mutants.sh
```

```bash
# show a mutant SURVIVING an older version of the test (RED before the fix)
C2A_TEST_UNDER=/path/to/old/test_precheck_slicer_red.sh \
  sh scripts/fastcycle/tests/test_precheck_slicer_c2a_mutants.sh
```

## Exit codes

Documented in the file's own `Usage:` line: **`Exit: 0 all as expected, 1 not, 2 setup.`**

| Code | Meaning |
| --- | --- |
| `0` | Every mutant behaved as the table predicts — `[ "$FAIL" -eq 0 ]`. |
| `1` | Any mutant behaved differently. |
| `2` | **Setup failure**, in four places: no test file (`exit 2`), `mktemp -d` failed, `$TMP` not a directory, or the scratch `scripts/fastcycle` copy could not be made. |

`2` as a distinct setup status is better hygiene than most files here, and it matches C-001's usage/config
row by accident rather than by design — the suite is not a C-001 tool.

**Honest classification of `M4`.** The header states that `M4` is built with a **stub pack**, so it is a
**gate-logic case** (§11.4.289(C)(2)), *not* live evidence. A stub-driven green proves the gate decides
correctly on a given input; it does not prove the real pack behaves that way.

## Internal behaviour

- Copies `scripts/fastcycle` into `$TMP/<mutant>/scripts/fastcycle` per mutant, so each run is isolated and
  the real tree is never modified.
- `C2A_TEST_UNDER=<file>` swaps the test file under mutation, which is how the file demonstrates that a
  mutant **survives an older version** of the test — the RED state before the assertion was strengthened.
  Without that, "M2 fails now" would not show that it failed before.
- The `M3` assertion checks for a `SKIP` line as well as the pass, so a run that passed *without* reporting
  the skip does not satisfy it.

## Edge cases

- **A user bus present.** `M1`'s premise (no user bus ⇒ 0 files linted) requires the tampering; on a host
  where the mutation cannot be applied the case may not reproduce.
- **`shellcheck` on `PATH` for `M3`.** The mutant must actually remove it, not merely unset a variable.
- **Stub vs real.** `M4` is explicitly a gate-logic case; do not cite it as live evidence.
- **Nested copying.** Each mutant copies the whole `scripts/fastcycle` tree, so this file is I/O-heavy
  relative to its assertion count.

## Related scripts

- `docs/scripts/test_precheck_slicer_red.md` — the suite whose `C2a` case this file mutates.
- `docs/scripts/slicer.md`, `docs/scripts/precheck_pack.md` — the tools under that suite.
- `docs/scripts/prove_mutations.md`, `docs/scripts/mutation_harness.md` — the mutation-harness family.

## Honest SKIP without a memory cap (triage B10)

When `systemd-run --user --scope` cannot give a hard memory cap (no user bus in a stripped unit environment), `precheck_pack.sh` is BLIND by design. The probe `fixtures/memory_cap_probe.sh` makes this test end in an honest SKIP (exit `77`, `reason=topology_unsupported`) for the legs that need the capped linter, instead of a FAIL; see [test_environment_skips_b10_red](test_environment_skips_b10_red.md).
