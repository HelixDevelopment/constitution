# covenant_propagation_default_root_test.sh — the engine's default root is the repo, not the caller's cwd

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Guards a specific fixed defect (v72.1 review follow-up F5): the propagation
engine's **default root** must resolve to the repository root — or to the consumer
root when the hub is a vendored `constitution` submodule — and never to the
caller-cwd-relative `..`.

It ASSERTS both halves:

- **Unit** — the helper `covenant_propagation_default_root` exists and resolves a
  plain repo to itself, a vendored `constitution` inside a git consumer to the
  consumer, and a `constitution` dir whose parent is not a git repo to itself.
- **Integration** — running the real wrapper with **no `--root`** from an
  unrelated cwd produces the same exit status as running it with an explicit
  `--root "$REPO"`, and never prints `consumer root not found`.

The invariant: **the gate audits the same tree no matter where you invoke it from.**

## Prerequisites

- `scripts/gates/lib/covenant_propagation_engine.sh` readable.
- At least one real wrapper (`cm_covenant_114_287_propagation.sh`) present.
- `bash`, `mktemp`.

## Usage examples

```bash
bash scripts/gates/covenant_propagation_default_root_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all unit + integration assertions passed (`# pass=N fail=0` on the last line) |
| `1` | at least one assertion failed (`# pass=N fail=M`) |
| `2` | environment error — `mktemp` failed, or `cd` into the scratch dir failed |

SKIP is not used: this test does not depend on hardware or topology, so an
unrunnable environment is an error, not a skip.

## What a FAIL means, and the top three causes

1. **The helper regressed to `..`.** Any wrapper invoked from outside the repo then
   scans the wrong tree — usually the *parent* of the caller's cwd, which may not
   exist. Fix the helper in the engine, never the wrapper (the wrapper is
   generated; edit the engine or the data pack).
2. **Vendored-submodule detection broke.** A `constitution/` inside a git consumer
   must resolve to the consumer, not to itself, or a consuming project audits only
   the submodule and believes its own carriers are clean.
3. **Integration mismatch.** The no-`--root` run and the explicit-`--root` run
   disagree on exit status, or the former prints `consumer root not found`.

## How §1.1 proves it is not decoration

The integration half *is* a mutation in spirit: it runs the wrapper twice under
different roots and requires identical outcome. To prove it bites, point the
explicit `--root` at a different tree and confirm the assertion fails — a test
whose two arms can never disagree is testing nothing.

Note the script scrubs the caller's git-locating variables
(`GIT_DIR`, `GIT_WORK_TREE`, …) before it starts. That is deliberate: without it,
the scratch fixtures inherit the caller's repository and "plain repo resolves to
itself" passes for the wrong reason.

## Control-needle aspect (§11.4.201(7)(b))

The negative assertion counts occurrences of `consumer root not found` and
requires **0** — a genuine zero only if the same run proved the wrapper ran at
all. The positive arm (exit-status equality with an explicit root) supplies that
proof. If you see this test pass while the wrapper is unmodified but the *engine*
is missing, check that `0` came from a real run, not from a shell that never
executed the wrapper.

## Internal behaviour

Sets up four scratch trees under a `mktemp` dir (`hub`, `cons`, `cons2`,
`elsewhere`), sources the engine once, calls the helper against each, then `cd`s
to `elsewhere` and runs the wrapper twice capturing both statuses. Prints
`ok - …` / `not ok - …` lines and a final `# pass=N fail=M`.

## Related scripts

- `lib/covenant_propagation_engine.sh` — the helper under test.
- `covenant_propagation_suite_default_root_test.sh` — the same contract for the
  suite runner.

## Last verified date

2026-12-04 (read against `scripts/gates/covenant_propagation_default_root_test.sh`, 30 lines).
