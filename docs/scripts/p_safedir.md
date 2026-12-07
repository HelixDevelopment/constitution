# p_safedir.sh — a reviewer probe for the `safe.directory` keep-list members, using git's own foreign-owner switch

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:54:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The shape it constructs](#the-shape-it-constructs)
- [The failure it pins](#the-failure-it-pins)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A **reviewer probe** (round 7) for the keep-list members of the env-scrubbing line in
`cm_submodule_pin_not_downgraded.sh`:

```sh
unsets=(); for v in "${lev[@]}"; do case "$v" in
  GIT_CONFIG_PARAMETERS|GIT_CONFIG_COUNT) ;; *) unsets+=(-u "$v") ;; esac; done
```

Those two variables are **deliberately kept** (not unset), and this probe shows why the keep-list matters.

## The shape it constructs

A submodule owned by another user is refused by git unless `safe.directory` allows it, and `safe.directory` is
read only from **protected config** (system, global, command line). `git -c safe.directory=... commit` hands
the hook `GIT_CONFIG_PARAMETERS` — the `GIT_CONFIG_COUNT`/`KEY_0`/`VALUE_0` form is the other command-line
channel.

Git's own switch `GIT_TEST_ASSUME_DIFFERENT_OWNER=1` makes **every** repository look foreign, so the shape
needs **no second user** — a real convenience, and the reason this probe is runnable anywhere.

| Mode | Setup | Required |
| --- | --- | --- |
| `PARAMS` | `safe.directory=*` via `GIT_CONFIG_PARAMETERS` | reaches the submodule calls (the keep-list works) |
| `COUNT` | the same via `GIT_CONFIG_COUNT=1` + `KEY_0` / `VALUE_0` | likewise |
| `NONE` | control without `safe.directory` | the superproject itself is refused → `2` |

Each mode runs a **FORWARD** and a **DOWNGRADE** fixture, so the probe checks the keep-list *and* that the
verdicts are right in both directions.

## The failure it pins

A gate that **drops** a keep-list member (unsets `GIT_CONFIG_PARAMETERS` or `GIT_CONFIG_COUNT`) answers
`BLIND (2)` instead of reaching the submodule — so a legitimate command-line `-c` becomes an unanswerable
case. Conversely, keeping them is what lets the gate see what the caller actually configured.

## Prerequisites

`bash`, `git`, `mktemp`. `GIT_CONFIG_GLOBAL` is redirected into the temp dir with `GIT_CONFIG_NOSYSTEM=1`;
`HOME` is not reassigned.

## Usage examples

```bash
bash scripts/gates/cm_submodule_pin_not_downgraded_probes/p_safedir.sh \
    scripts/gates/cm_submodule_pin_not_downgraded.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the probe ran; per-gate results are printed |
| `9` | the temp dir could not be created — setup failure, never a verdict |

## What a wrong result means

1. **`PARAMS` or `COUNT` answers `BLIND (2)`** — a keep-list member was dropped. Every legitimate
   command-line `-c` configuration becomes unanswerable, which reads to an operator as "the gate is broken".
2. **`NONE` is not refused (`2`)** — `safe.directory` is not actually required, so the probe is not
   exercising the foreign-owner path at all and the other two modes prove nothing.
3. **The `DOWNGRADE` fixture answers forward** — the verdict direction is wrong, independent of the
   keep-list question.

## Related scripts

- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — the gate under probe.
- `p_decide_oneway.sh`, `p_graph_missing.sh`, `p_rv7_fresh.sh` — the other three round-7 probes.
- `Constitution.md` §11.4.233(G), §11.4.201(4), §11.4.287.

## Last verified

2026-12-05T05:54:00Z — read directly from `scripts/gates/cm_submodule_pin_not_downgraded_probes/p_safedir.sh`
(lines 1–16). Not executed here.
