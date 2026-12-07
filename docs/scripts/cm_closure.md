# cm_closure.sh — CM-CLOSURE gate user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Environment variables](#environment-variables)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

`CM-CLOSURE` enforces §11.4.15's closed status vocabulary on a consuming
project's trackers, and §11.4.19's atomic-closure rule. It walks the OPEN
tracker and the CLOSED tracker, and for every item heading it reads the
`**Status:**` line within an audit window:

* on the OPEN tracker every Status must be one of the seven open values
  (`Queued`, `In progress`, `Ready for testing`, `In testing`, `Reopened`,
  `Operator-blocked`) — a terminal value there means closure was not atomic;
* on the CLOSED tracker every Status must be one of the four terminal values
  (`Fixed (→ Fixed.md)`, `Implemented (→ Fixed.md)`, `Completed (→ Fixed.md)`,
  `Obsolete (→ Fixed.md)`);
* an item with NO Status in the window is a FAIL: it is un-classifiable, which is
  not the same as compliant.

The gate works out of the box for any project: no path, project name or id is
compiled in. Everything is consumer DATA with a default.

## Prerequisites

* `bash` 4.2+, `awk`, `mktemp`.
* A tracker pair, by default `docs/Issues.md` and `docs/Fixed.md` at the project
  root.
* A git work tree is NOT required; the root is discovered from `git rev-parse`
  when available and otherwise defaults to the tree above the script.

## Usage examples

```bash
# default: <git top-level>/docs/{Issues,Fixed}.md
scripts/gates/cm_closure.sh

# an explicit root
scripts/gates/cm_closure.sh --root /path/to/project

# a project whose trackers and vocabulary differ from the defaults
CM_CLOSURE_ISSUES=tracking/open.md \
CM_CLOSURE_FIXED=tracking/closed.md \
CM_CLOSURE_CLOSED_SET='Done (→ closed.md)|Dropped (→ closed.md)' \
  scripts/gates/cm_closure.sh

# quiet mode for CI (PASS lines suppressed, FAIL lines always printed)
scripts/gates/cm_closure.sh --quiet
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP · `64` usage.

## Environment variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_CLOSURE_ROOT` | git top-level of `$PWD`, else the tree above the script | project root |
| `CM_CLOSURE_ISSUES` | `docs/Issues.md` | open tracker |
| `CM_CLOSURE_FIXED` | `docs/Fixed.md` | closed tracker |
| `CM_CLOSURE_OPEN_SET` | the §11.4.15 seven open values, `\|`-separated | open vocabulary |
| `CM_CLOSURE_CLOSED_SET` | the four terminal values, `\|`-separated | terminal vocabulary |
| `CM_CLOSURE_WINDOW` | `8` | non-blank lines scanned after a heading |
| `CM_CLOSURE_QUIET` | `0` | `1` suppresses PASS lines |

## Edge cases

* **Neither tracker present** ⇒ `SKIP 3`. An absent subject is never a PASS.
* **One tracker absent** ⇒ the present one is checked and the absent one is
  reported as an honest `INFO` gap (not a PASS for that tracker).
* **Zero item headings extracted** ⇒ `BLIND 2`. An empty extraction and a clean
  tracker read identically, so the zero is reported as blindness, not as success
  (§11.4.201(6)).
* **Control needle** — before touching the real trackers the gate runs its
  checker over a synthetic pair containing one compliant item, one out-of-set
  item and one terminal-value-on-the-open-tracker item. If the checker does not
  flag both violations, the gate exits `BLIND 2` rather than reporting a clean
  reading (§11.4.201(6)-(7)).
* **Status line far below the heading** — beyond the window it reads as MISSING
  (a FAIL, C5). Raise `CM_CLOSURE_WINDOW` only if the project's own item template
  legitimately pushes the Status further down.
* **Project-extended vocabularies** — §11.4.15 permits project extensions; set
  `CM_CLOSURE_OPEN_SET` / `CM_CLOSURE_CLOSED_SET` to the project's own lists
  rather than editing the gate.

## Internal behaviour

1. Parse arguments and environment; discover the root.
2. Build the needle trackers in a `mktemp -d` and run the checker (C0).
3. For each present tracker, run the checker and print one line per violation.
4. Sum the item headings; zero ⇒ `BLIND 2`.
5. Exit `1` if any violation, else `0`.

The checker is a single `awk` pass: it records each `^#{2,4} ` heading, scans at
most `W` non-blank lines after it, and classifies the first `**Status:**` value
found there.

## Related scripts

* `scripts/gates/cm_closure_mutation_test.sh` — the paired §1.1 mutation test
  (plants an out-of-set Status, a terminal-on-open Status and a stripped Status
  in scratch trees; proves a clean tree is not refused).
* `scripts/gates/cm_closure_vocab_type_aware.sh` — §11.4.33, the Type↔Status
  agreement the closure word must also satisfy.
* `scripts/gates/lib/issues_item_blocks.py` — the shared item-block extractor
  used by the neighbouring tracker gates.
* `scripts/gates/cm_item_obsolete_details.sh` — the `Obsolete` evidence sibling.

## Last verified date

2026-12-07 — run against this repository: `620 item headings, 0 violation(s)`;
paired mutation test `8/8` cases behaved as required.
