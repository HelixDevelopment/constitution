# cm_production_readiness_gauge.sh — top-of-README readiness gauge (§11.4.259)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Consumer DATA (§11.4.35) and the defaults that make it work out of the box](#consumer-data-11435-and-the-defaults-that-make-it-work-out-of-the-box)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Makes one sentence of §11.4.259 mechanical:

> "PRODUCTION-READINESS GAUGE (composite; GREEN only when every clause and every
> §11.4.185 blocker clear; BINDING on release)"

The gate reads the badge row that sits immediately below the README's H1 and
asserts three things:

1. **the gauge exists** — a badge whose label matches the configured readiness
   label, exactly once (twice is two answers and no answer);
2. **the gauge is honest about itself** — its colour is inside the closed
   vocabulary (`green amber red gray`) and its WORD agrees with its colour
   (`ready`↔green, `attention`↔amber, `blocked`↔red), so a green badge labelled
   "blocked" is refused;
3. **the gauge is the composite of the row it summarises** — GRAY is inert, any
   RED makes the gauge RED, otherwise any AMBER makes it AMBER, otherwise GREEN.
   A GREEN gauge beside a RED or AMBER sibling is the §11.4.259 violation.

`README.md` here carries `Readiness → blocked/red` beside `Twins → red`, which
composes to `red`; the gate PASSes on this tree for that measured reason, not
because it rejects nothing.

## Prerequisites

- A README with an H1 title and a badge row as its first non-blank line.
- Badges in shields.io form (`![Label](https://img.shields.io/badge/Label-value-colour)`).
  A badge whose colour token is not in the closed vocabulary (a hexadecimal
  brand colour on a static "Ask <service>" badge) is a **NON-PARTICIPANT**: it is
  listed per badge, never moves the gauge, and never becomes a finding.

## Usage examples

```bash
# this repository, defaults
scripts/gates/cm_production_readiness_gauge.sh

# a consumer tree with a differently named gauge
CM_READINESS_BADGE_LABEL='Go-live' \
CM_READINESS_WORDS='green=ready amber=attention red=blocked' \
  scripts/gates/cm_production_readiness_gauge.sh --root /path/to/project

# a project whose README lives elsewhere and whose palette is custom
CM_README_PATH=docs/README.md \
CM_BADGE_CLOSED_COLORS='green amber red gray purple' \
  scripts/gates/cm_production_readiness_gauge.sh --root .
```

## Consumer DATA (§11.4.35) and the defaults that make it work out of the box

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_README_PATH` | `README.md` | repo-relative README |
| `CM_READINESS_BADGE_LABEL` | `Readiness` | badge label carrying the gauge (case-insensitive) |
| `CM_BADGE_CLOSED_COLORS` | `green amber red gray` | closed colour vocabulary |
| `CM_READINESS_WORDS` | `green=ready amber=attention red=blocked` | word↔colour mapping |

No project path is hardcoded: every value is a variable with a sensible default,
so a fresh consumer project runs the gate with no configuration at all.

## Edge cases

- **No README / no H1 / no badge row** → `BLIND` (exit 2). Unresolvable is never
  a pass (§11.4.201(4)).
- **No readiness badge in the row** → FAIL: the row carries no gauge.
- **Two readiness badges** → FAIL: a gauge that answers twice answers nothing.
- **Gauge colour outside the vocabulary** → FAIL: the gauge must speak the
  closed vocabulary even though individual brand-coloured badges may not.
- **`Readiness` in prose** → not a gauge. Label matching is on parsed badges,
  never on substrings, so a document that merely discusses readiness FAILs
  "missing gauge" instead of passing on a false positive.
- **Word/colour disagreement** → FAIL, independently of the composite check, so
  the finding names the specific contradiction.

## Internal behaviour

The row is the first non-blank line after the H1 that carries `![`. Each badge
is parsed into `label` and `text` (the shields.io `badge/` segment); the colour
is the last `-`-separated field of `text`, the word the field before it. The
gauge is composed from the participant badges only, then compared with the
readiness badge's own colour. Exit codes: `0` PASS, `1` FAIL, `2` BLIND,
`64` usage.

## Related scripts

- `scripts/gates/cm_production_readiness_gauge_mutation_test.sh` — the paired
  §1.1 mutation test (14 cases: 5 mutants, 4 control needles, restore, 2
  consumer-DATA cases).
- `scripts/badges/compute_badges.sh` — the badge computer that PRODUCES the row
  (§11.4.259(C) derivation).
- `scripts/gates/cm_badge_closed_color_vocabulary.sh`,
  `cm_badge_machine_derived_source.sh`, `cm_badge_self_validated.sh` — the
  sibling badge gates (vocabulary, derivation, self-validation).
- `scripts/gates/cm_release_gate_anchor_wired.sh` — §11.4.298 release binding,
  which consumes the readiness verdict.

## Last verified date

2026-12-06 — gate PASS on this tree (gauge `blocked`/`red` against composite
`red`); paired mutation test 14 passed, 0 failed.
