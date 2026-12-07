# cm_escape_ratchet_selftest.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Why a separate file, when the gate already has `--selftest`](#why-a-separate-file-when-the-gate-already-has---selftest)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The **outside** self-check for `cm_escape_ratchet.sh` (feature 002-anti-slop-enforcement, task T405c; **FR-043,
FR-044**; quickstart S22).

### Why a separate file, when the gate already has `--selftest`
`cm_escape_ratchet.sh --selftest` calls the gate's **internal** `run_gate()` function. It therefore never
crosses the gate's own CLI layer — argument parsing, default-path resolution, and the final
`run_gate …; rc=$?; exit "$rc"` dispatch. That is a **§11.4.249 gate=verifier collapse**: the oracle lives
inside the artefact it grades.

**Measured, not asserted** (2026-08-22, on a scratch copy, never the tracked file): mutating **only** the
dispatch line `exit "$rc"` → `exit 0` leaves the gate unable to refuse anything, while its own `--selftest`
still reports `pass=13 fail=0`. The same fixture through the **real CLI path**: `rc=0` while the body printed
`RATCHET FAIL escape count 2 EXCEEDS baseline 1`. A seam doing `if ! gate; then refuse; fi` would **ALLOW**
that release.

So this check drives the gate **only** through `sh <gate> …` — the real invocation path a seam uses. That is
§11.4.201(11) (probe the *artefact*, not a prerequisite) and §11.4.224(A) (a shell script's test executes it,
never a `sh -n` parse-check alone).

It is **colocated in the constitution submodule deliberately**. The project-layer paired §1.1 mutation (T405d,
in the consumer's meta-test) also crosses the CLI path, but it does **not** travel with this submodule; a
project inheriting `constitution/` by reference (§11.4.177) would otherwise receive the gate with only its
blind in-file selftest.

## Prerequisites
- `bash` / `sh`, `mktemp`.
- The gate under test, default `cm_escape_ratchet.sh` beside this file.
- A throwaway mutated copy is what you point `--gate` at to prove the *check itself* is RED-capable.

## Usage examples
```bash
# check the gate beside this harness
bash scripts/gates/cm_escape_ratchet_selftest.sh

# aim the same check at a disposable mutated copy (red-capability proof)
bash scripts/gates/cm_escape_ratchet_selftest.sh --gate /tmp/mutant/cm_escape_ratchet.sh

# per-case output
bash scripts/gates/cm_escape_ratchet_selftest.sh --verbose
```
Flags: `--gate <path>`, `--verbose`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every case held. |
| `1` | At least one case FAILed. |
| `2` | **BLIND** — usage error, an unreadable gate, `--gate` without a value, or **zero refusals observed across the whole run**. |

The BLIND clause is the reason this harness exists and the thing to understand: if this harness observed
**zero refusals across the entire run**, it cannot distinguish a working gate from a gate that never refuses.
An all-green result there would be evidence of **nothing** (§11.4.201(7)(b) — an uncertified absence is not
evidence). The harness prints
`SELFCHECK\tBLIND\tthis harness observed ZERO refusals ...` and `SELFCHECK\tSUMMARY\tpass=… fail=… BLIND`, then
exits 2. Do not report exit 2 as "the gate is broken" without reading which side of the harness failed.

## Edge cases
- **Passing `--gate` at the *real* gate file proves nothing extra** — it is the default. The valuable
  invocation is a mutated copy, which proves the harness can go RED.
- **`--selftest` inside the gate is not a substitute for this.** That is the collapse this file exists to
  correct; running only the in-file selftest is the exact blind spot described above.
- **No paired mutation test.** There is no `cm_escape_ratchet_selftest_mutation_test.sh`; this harness *is*
  the outside proof, and its RED-capability is demonstrated by pointing `--gate` at a mutated copy rather than
  by a separate meta-mutation.
- **Golden cases are named by class.** The suite distinguishes a golden-good case (an escape-count hold → PASS)
  from a golden-bad case (an escape-count **increase** → REFUSE rc=1), so a harness that only ever expects
  `rc=0` cannot pass.

## Internal behaviour
Parses `--gate` / `--verbose`, resolves the gate path and `die`s with exit 2 if it is unreadable, then runs
each case by invoking `sh <gate> …` as a **subprocess** — never by sourcing it. Per-case PASS/FAIL is counted
into `$PASS` / `$FAIL`, and a global refusal counter is tracked so the zero-refusal BLIND verdict can be
issued. Exit is `1` if any case failed, `2` if the harness observed no refusals at all, else `0`.

## Related scripts
- `scripts/gates/cm_escape_ratchet.sh` — the gate under test (documented as `cm_escape_ratchet`).
- `scripts/gates/escape_ratchet_baseline` — the baseline the ratchet compares against.
- `scripts/gates/cm_escape_ratchet_selftest.sh` — this harness; no separate mutation test exists.

## Last verified
2026-12-04 — rationale, measured mutation evidence, flags and the three-value exit contract read from
`scripts/gates/cm_escape_ratchet_selftest.sh` (234 lines) in this worktree.
