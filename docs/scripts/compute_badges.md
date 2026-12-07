# `compute_badges.sh` — user guide

| Field | Value |
| --- | --- |
| Revision | 9 |
| Created | 2026-12-03 |
| Last modified | 2026-12-04T14:04:04Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Metric definitions](#metric-definitions)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)


## Overview

`scripts/badges/compute_badges.sh` is the canonical README quality-badge computer for this repository. It exists
because a hand-typed badge is a claim nobody recomputes, so it rots into a lie: this repo advertised
"anchors-311" and "gates-201/201_paired" while the tree measured different numbers for both. §11.4.259 therefore
requires the badge row to be **machine-derived**, and this script is the single mechanism that derives it.

Every value **and every colour** it prints comes from a live source of truth in the working tree (§11.4.6) —
nothing is estimated, and nothing is typed. The provenance of each badge (alt text → source) is separately
declared in `docs/BADGES.md`, which `CM-BADGE-MACHINE-DERIVED-SOURCE` cross-checks against the row. **This
document is the recompute spec**: each metric below names its exact source and the exact command shape, so a
reader can reproduce any number from the guide alone without reading the script.

Do not fork or re-implement this tool (§11.4.227): extend it, or extend the gate family that consumes it.

## Prerequisites

- `bash`, `awk`, `sed`, `grep`, `sha256sum`, `git`, `mktemp`, `wc`.
- `python3` — only to read `progressive/catalog.json` (`python3 -I`, no site imports).
- The shared switch reader `scripts/formats_export_lib.sh` **must** exist as a sibling of `scripts/badges/`. It is
  located relative to the SCRIPT (`$HERE/../formats_export_lib.sh`), not relative to `--root`; its absence is
  BLIND (exit 2), never a guessed badge.
- A repository tree containing the sources in the metric table below. `--root` selects it; the default is the
  script's own repository root.

## Usage examples

```bash
# the badge row, one line, on stdout
bash scripts/badges/compute_badges.sh --print

# the KEY=VALUE facts the row is rendered from (useful when a number looks wrong)
bash scripts/badges/compute_badges.sh --facts

# gate / CI: exit 0 iff README.md's badge row already equals the computed row; write nothing
bash scripts/badges/compute_badges.sh --check

# a fixture tree, as the tests do it
bash scripts/badges/compute_badges.sh --root /tmp/fixture --print

# the self-check (§11.4.107(10)): golden-good / golden-bad / negative-control
bash scripts/badges/compute_badges.sh --selftest

# one-run override of the formats-export switch (decides whether Twins is judged or GRAY)
DOCS_EXPORT=1 bash scripts/badges/compute_badges.sh --print
```

Exit codes:

| code | meaning |
| --- | --- |
| 0 | `--print` / `--facts` rendered; `--check` found the README row current; `--selftest` passed |
| 1 | `--check` found drift (row ≠ computed row); or `--selftest` failed a case |
| 2 | BLIND — a required source of truth is missing or unreadable, an invalid static-badge list, or unknown argument. **No badge row is printed.** |

## Metric definitions

The row is nine derived badges in a fixed order, then any static badges. Rendering rules used by every badge:
a path segment is escaped as `-`→`--`, `_`→`__`, space→`_`, `/`→`%2F`; the closed colour vocabulary is
`green | amber | red | gray` (§11.4.259(A)); `amber` additionally carries `?color=ffbf00` because the renderer has
no named amber, and the literal `amber` token stays in the URL path so the vocabulary gate can read it.

Shared digests: `CANON_SHA` = `sha256sum Constitution.md`; `INDEX_SHA` = the `source_sha256:` value inside
`constitution_index.yaml`; `CATALOG_SHA` = the `.source_sha256` value in `progressive/catalog.json`.

| # | Badge | Value | Source of truth (recompute with) | Colour rule |
| --- | --- | --- | --- | --- |
| 1 | `Version` | version id without the `helixconstitution-` prefix | first `^## ` heading of `CHANGELOG.md` (`grep -m1 '^## ' CHANGELOG.md`) | **green** when that heading matches `helixconstitution-v<digits[.digits]>`; **amber** when it does not match (unreleased: the value is then the heading's first word) or when the heading contains `PROVISIONAL` in any case (§11.4.290) |
| 2 | `Anchors` | `INDEX_ANCHORS` | `grep -c "^- id: " constitution_index.yaml` | **green** iff `CANON_SHA = INDEX_SHA`; otherwise **red** (the index no longer describes this canon) |
| 3 | `Groups` | `INDEX_GROUPS` | `grep -c "^- name: " constitution_index.yaml` | **green** iff `INDEX_GROUPS > 0`; `0` is **red** |
| 4 | `Gates` | `GATES_PAIRED/GATES paired` | `GATES` = number of `scripts/gates/cm_*.sh` **excluding** `*_mutation_test.sh` and `*_selftest.sh`; a gate is PAIRED when a sibling `<name>_mutation_test.sh` **or** `<name>_selftest.sh` exists, else UNPAIRED | **green** iff `GATES_UNPAIRED = 0`; **amber** iff `GATES_UNPAIRED × 10 ≤ GATES` (inside the 10% band); otherwise **red** |
| 5 | `Mutation` | `MUTATION_TESTS` | count of `scripts/gates/*_mutation_test.sh` | **green** iff `MUTATION_TESTS ≥ GATES_PAIRED`; otherwise **red** (a paired gate with no mutation test is unproven, §1.1) |
| 6 | `Progressive` | `CATALOG_ANCHORS rules` | `.anchor_count` in `progressive/catalog.json` | **green** iff `CANON_SHA = CATALOG_SHA`; otherwise **red** |
| 7 | `Submodules` | `SUBMODULES_LINKED/SUBMODULES_DECLARED linked` | declared = `grep -c '^[[:space:]]*path = ' .gitmodules`; linked = `git -C <root> ls-files -s \| grep -c '^160000 '` | **green** iff declared = linked; otherwise **red** |
| 8 | `Twins` | `TWIN_DOCS-TWIN_DOCS_STALE/TWIN_DOCS current`, or `markdown only` | for each of `Constitution CLAUDE AGENTS QWEN GEMINI README CHANGELOG` that has a `.md`: `TWIN_DOCS += 1`; the doc is STALE when the last commit time of the `.md` is later than that of any existing `.html`/`.pdf`/`.docx` sibling, **or** (switch on) when it has no twin at all | **gray** (`markdown only`, nothing probed, gauge unmoved) when the formats-export switch is off; **green** when none stale; **amber** when stale **and** the canon header (first 20 lines of `Constitution.md`) declares the twins stale/pending; otherwise **red** |
| 9 | `Readiness` | `ready \| attention \| blocked` | the eight badge colours above | **red/`blocked`** if any of them is red; else **amber/`attention`** if any is amber; else **green/`ready`**. A gray badge never moves the gauge |

**Formats-export switch.** The Twins badge is judged only when the switch resolves to enabled — `DOCS_EXPORT=1`,
a repository `docs/context/doc_export.policy` containing `enabled=1`, or `config/formats_export.conf` saying
`formats_export=true` (shipped `false`; operator order 2026-10-26: agents work only with Markdown). With the switch
off, a twin count would be a false number either way (`7/7 current` over zero files, or `0/7 current` for a sibling
nobody asked for), so the badge is GRAY and no twin is probed. The resolution order lives in one place,
`scripts/formats_export_lib.sh`; this script sources it rather than parsing the conf itself.

**Static badges.** `config/static_badges.list` (DATA, one Markdown badge per line, `#` comments and blank lines
ignored) declares non-derived badges such as a link badge. They are appended **verbatim** after the derived row,
take no part in the Readiness gauge, and may not reuse a derived alt text. Grammar is strict — `![alt](https://…)`
or `[![alt](https://img)](https://link)`, `https` only, no spaces/quotes/angle brackets/backticks/parens/brackets
inside the URL or alt — so a list line can never inject markup or a second link. A missing file means no static
badges (exit 0); an unreadable file, a non-regular file, an invalid line or a duplicate alt is exit 2 with no row.

## Edge cases

- **A missing source is never a green badge.** Every source in the table is required. If `Constitution.md`,
  `CHANGELOG.md`, `constitution_index.yaml`, `progressive/catalog.json`, `.gitmodules` or `scripts/gates` is absent,
  or the index/catalog digests are unreadable, the script **refuses to print a row at all** and exits 2 with
  `BLIND: missing source of truth: <name>` on stderr. This is the honesty rule (§11.4.6, §11.4.201): a metric whose
  source cannot be read is omitted by omitting the whole row — it is never guessed, never rendered green, and never
  silently dropped from an otherwise-confident row.
- **`--check` never writes.** It compares and reports; drift is exit 1 with the computed row and the README row both
  printed on stderr. There is no rewrite mode, so a `--check` failure cannot cause an edit loop.
- **`--check` compares the row, not the document.** It reads the first non-blank line after the first `# ` heading
  (`awk 'f&&NF{print;exit} /^# /{f=1}'`). A row that sits lower in the document, a prose line between the title and
  the row, or a README with no H1 all read as drift (exit 1) — the row must be where §11.4.259 says it belongs.
- **A stale hand-typed row is drift, not a pass.** A row claiming any value the tree does not measure is exit 1.
- **`_selftest.sh` pairs a gate.** A gate proved by an outside self-check is as paired as one proved by a
  `*_mutation_test.sh`; the gate count still excludes both sibling kinds, so the count is of implementable gates
  only and never inflates with its own test files.
- **A gate-count band, not a cliff.** Up to 10% unpaired gates is amber; beyond that is red. Zero unpaired is green.
- **`amber` and `gray` are real outcomes.** `amber` carries `?color=ffbf00`; `gray` (Twins under a switch-off tree)
  is a class that does not apply and deliberately does not move the Readiness gauge.
- **Unknown argument** is exit 2.

## Internal behaviour

1. Clear every repository-locating `GIT_*` variable first (git-env-hermetic), so a caller's environment cannot
   redirect the git reads into a different repository.
2. `static_badges <root>` — parse and validate `config/static_badges.list` into one verbatim line (skipped in
   `--facts` mode).
3. `compute_facts <root>` — verify every required source, then emit 20 `KEY=VALUE` facts: the three digests, the
   index/catalog counts, the gate arithmetic (including `GATES_UNPAIRED_NAMES`), the submodule counts, the switch
   resolution and the twins accounting.
4. `row_from_facts <facts> [static]` — a pure function of the facts. It derives each colour from the rules in the
   table, folds them into the Readiness gauge, and renders nine badges plus any static text. Because rendering is
   pure, the same facts always produce the same row (`test_static_badges.sh` asserts three `--print` runs are
   identical; this guide's own suite asserts the exact values the arithmetic produces).
5. `--print` = 3 + 4; `--facts` = 3; `--check` = 3 + 4 compared against the README row.
6. `--selftest` builds throw-away fixtures and asserts: a consistent tree renders only green; a drifted index
   digest turns Anchors **and** Readiness red; a `PROVISIONAL` heading (any case) makes Version amber and keeps the
   gauge off green; a missing index is BLIND(2); with the switch off Twins is gray and moves nothing; a script with
   no sibling switch reader is BLIND(2); the amber badge form is correct.

## Related

- `tests/testing/test_compute_badges.sh` — 52 checks over throw-away git fixtures, covering the metric arithmetic,
  the amber/red thresholds, the submodule mismatch, the full BLIND matrix and `--check`'s row-location rule, plus a
  paired §1.1 mutation that counts the mutation/selftest siblings as gates and requires the suite to fail.
- `scripts/badges/compute_badges.sh --selftest` — the in-script golden-good / golden-bad / negative-control proof
  (§11.4.107(10)); `CM-BADGE-SELF-VALIDATED` requires it to genuinely exit 0.
- `scripts/badges/test_static_badges.sh` — static-badge grammar, injection resistance, determinism, `--check`
  0/1, and mutations M1–M6. `scripts/badges/test_twins_badge_formats_switch.sh` — the Twins badge and the switch.
- `scripts/gates/lib_badge_row.sh` — the shared badge-row locator/parser the §11.4.259 gate family uses.
  `scripts/gates/cm_badge_self_validated.sh` (with its paired mutation test), `cm_badge_closed_color_vocabulary.sh`,
  `cm_badge_machine_derived_source.sh`, `cm_readme_badge_row_at_top.sh` — the gates that consume this row.
- `scripts/formats_export_lib.sh` — the single reader of the formats-export switch.
- `config/static_badges.list`, `docs/BADGES.md` — the static-badge DATA and the per-badge provenance table.
- §11.4.259 (badge mandate), §11.4.107(10) (self-validated analyzer), §11.4.201 (a guard asserts the real
  condition), §11.4.6 (no guessing), §11.4.290 (provisional releases), §11.4.227 (extend, do not reimplement).

## Last verified

2026-12-03 — `bash tests/testing/test_compute_badges.sh` → `total: PASS=52 FAIL=0`, `RESULT: PASS`, on `main`
(`22fd0ef0`). Paired §1.1 mutation re-checked in the same session: blanking the line that excludes
`*_mutation_test.sh` / `*_selftest.sh` from the gate count makes the suite report `total: PASS=40 FAIL=10` and
exit 1 (GATES reads 6 instead of 4, and 38 instead of 20 on the 20-gate fixture); restoring the script returns
`total: PASS=52 FAIL=0`. The `--selftest` path and the two `scripts/badges/test_*.sh` suites were read but not
re-run in this session.
