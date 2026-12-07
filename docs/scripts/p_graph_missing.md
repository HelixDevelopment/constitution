# p_graph_missing.sh — a reviewer probe that builds an incomplete object store behind a commit-graph, with real git only

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:52:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The shape it constructs](#the-shape-it-constructs)
- [The measured git behaviour this probe pins](#the-measured-git-behaviour-this-probe-pins)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A **reviewer probe** (round 7) for `cm_submodule_pin_not_downgraded.sh`, using **real git only — no
wrapper**. Invoked as `p_graph_missing.sh <gate>...`.

## The shape it constructs

Submodule history `A <- M <- T` (`main`). A **commit-graph** is written while only `A` exists; then `M` and `T`
are committed, so `M` and `T` are **not in the graph**. The loose object of `M` is then removed — an
**incomplete object store**: `A` and `T` are present (so both presence checks pass) and the repository is
**not shallow**.

| Mode | Setup | Truth | Gate must answer |
| --- | --- | --- | --- |
| `DOWNGRADE` | base pin `T`, staged `A` | a downgrade (`A` is an ancestor of `T`), but the history between them is incomplete | `BLIND` — "cannot be decided", shallow or incomplete history |
| `CTL` | the same shape with `M` **present** | the downgrade is real | `FAIL (1, ANCESTOR)` |
| `NOGRAPH` | the same incomplete store **without** a commit-graph | `merge-base` returns `128` | `BLIND` |

## The measured git behaviour this probe pins

With a commit-graph, git 2.53 `merge-base --is-ancestor A T` prints `error: Could not read <M>` and returns
**`1`** (not an ancestor) instead of `128`. The gate discards `stderr`, so it sees `fwd=1 back=1
shallow=false` and prints `WARN`, exiting `0`.

That is the defect: an **incomplete** store is reported as a **diverged** one. `1` means "not an ancestor"
and `128` means "cannot read"; collapsing them lets a broken object store read as a decision.

## Prerequisites

`bash`, `git`, `mktemp`. `GIT_CONFIG_GLOBAL` is redirected into the temp dir with `GIT_CONFIG_NOSYSTEM=1`;
`HOME` is not reassigned.

## Usage examples

```bash
bash scripts/gates/cm_submodule_pin_not_downgraded_probes/p_graph_missing.sh \
    scripts/gates/cm_submodule_pin_not_downgraded.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the probe ran; each gate's result is in its `MODE=` line |
| `9` | the temp dir could not be created — setup failure, never a verdict |

Output per gate: `MODE=<rc>/<n FAIL>/<n WARN>/<n cannot be decided>[mb back rc]` — the bracketed back-rc is
the measurement that distinguishes `1` from `128`.

## What a wrong result means

1. **`DOWNGRADE` answers `WARN`/`rc 0`** — an unreadable history is treated as "diverged", so nothing is
   decided and the exit status says fine.
2. **`CTL` fails** — the control's real downgrade is not detected, so the probe proves nothing about the
   incomplete case either.
3. **`NOGRAPH` answers `WARN`** — the `128` path is also being collapsed into a warning.

## Related scripts

- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — the gate under probe.
- `p_decide_oneway.sh`, `p_rv7_fresh.sh`, `p_safedir.sh` — the other three round-7 probes.
- `Constitution.md` §11.4.233(G), §11.4.201(4), §11.4.287.

## Last verified

2026-12-05T05:52:00Z — read directly from `scripts/gates/cm_submodule_pin_not_downgraded_probes/p_graph_missing.sh`
(lines 1–14). Not executed here.
