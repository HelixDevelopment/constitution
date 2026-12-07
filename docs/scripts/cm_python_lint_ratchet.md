# cm_python_lint_ratchet — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [What is in scope, and why](#what-is-in-scope-and-why)
- [Two rules that are pinned rather than fixed](#two-rules-that-are-pinned-rather-than-fixed)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/gates/cm_python_lint_ratchet.sh`.
Paired mutation test: [`cm_python_lint_ratchet_mutation_test`](cm_python_lint_ratchet_mutation_test.md).
Baseline: `docs/findings/python_lint_ratchet.tsv`.

## Overview

A census-plus-ratchet for Python lint debt (§11.4.261). It runs `ruff` over the
in-scope tree, tallies findings globally, per top-level directory and per rule
code, and compares that against a checked-in baseline. Debt may be **paid**
(count falls) or **held** (unchanged); it may not be **increased** (FAIL) and it
may not be **hidden** (a census that cannot run is BLIND, never a clean zero).

Why a ratchet rather than "make ruff pass": the tree carried ~7,000 pre-existing
findings when the gate landed. A gate demanding zero would have been red from
minute one and ignored; a gate demanding "no worse than yesterday" is green from
minute one and shrinks every time someone pays debt down.

## Prerequisites

- `ruff` on `PATH` (the gate reports its `ruff --version` in the census line and
  in the baseline provenance, so the numbers are attributable to a linter build).
- `python3` (parses ruff's JSON), `bash` 4.3+ for `declare -A`.

## Usage

```sh
bash scripts/gates/cm_python_lint_ratchet.sh                 # verdict
bash scripts/gates/cm_python_lint_ratchet.sh --census-only   # numbers, no verdict
bash scripts/gates/cm_python_lint_ratchet.sh --print-baseline > docs/findings/python_lint_ratchet.tsv
bash scripts/gates/cm_python_lint_ratchet.sh --root /some/tree --baseline /tmp/x.tsv
```

## Exit codes

| Status | Meaning |
| --- | --- |
| `0` | every class within its recorded ceiling |
| `1` | debt GREW past a ceiling, or the baseline is missing / self-inconsistent |
| `2` | BLIND or config error — ruff unusable, zero population, failed control, unparseable baseline |
| `64` | usage error |

`--census-only` exits `0` **without a verdict**; a caller that treats it as a PASS
has misread it (§11.4.1).

## What is in scope, and why

`docs/qa/**` is fenced out (class L1, §11.4.224(E)). That tree's own README calls
it "captured QA and review evidence: verification runs, review rounds, mutant
tables and per-run logs". Reformatting a reproduced mutant or a review-round probe
would destroy the byte-provenance of what a review actually ran (§11.4.5 /
§11.4.268), and no operator executes those files. Measured at 2,178 findings when
the gate landed. The exclusion is **printed on every run**, never merely applied.

## Two rules that are pinned rather than fixed

- **SIM905** — 111 of the repo's 130 hits are the git-env hermetic scrub line.
  `scripts/validation/git_env_class_census.py` accepts HERMETIC only for the
  top-level one-liner over a `.split()` list. **Measured:** rewriting it as a list
  literal, or moving the body onto its own line, makes the census report the file
  `UNSCRUBBED`. A tree-wide SIM905 autofix is therefore not safe here.
- **RUF100** — never autofixed. This repo's active ruff set is narrower than the
  wider house linter (which enforces `E402`/`E7xx`/`S1xx`/`B9xx`), so a
  `# noqa: E402` reads "unused" to ruff while being load-bearing for the other
  tool. **Measured during CON-674:** autofixing RUF100 stripped `# noqa: E402`
  from `progressive/mcp_server.py`'s deliberately-late `import validate_behavior`;
  the batch was reverted.

## Edge cases

- A tree with findings is **data, not a failure** — the gate uses ruff's
  `--exit-zero` so ruff's own status never decides the verdict.
- The **planted positive control** writes a known `UP031` violation to a temp file
  and requires ruff to report it. This is the only way to tell "the tree is clean"
  from "the linter cannot see": both print zero. It works even on a clean tree.
- Per-directory ceilings must sum to `TOTAL`; a baseline where they disagree is a
  FAIL, because a per-directory ceiling that does not constrain the total is
  decoration and the inconsistency could hide debt.
- `--print-baseline` raising a number is a deliberate, reviewable act; lowering it
  is the intended direction.

## Internal behaviour

`ruff check . --exclude docs/qa --output-format json --exit-zero` → reduce the JSON
to `dirs.tsv` / `rules.tsv` / the distinct-files set with a python pass →
`find`-based population count (ruff lists only files that had findings, so its
keys would under-report and would shrink to zero on a clean tree) → planted control
→ compare every class against the baseline → print one OK/FAIL row per class.

## Related scripts

- [`cm_script_docs_ratchet`](cm_script_docs_ratchet.md) — the sibling §11.4.18
  ratchet whose shape this gate copies.
- `scripts/validation/git_env_class_census.py` — the gate whose HERMETIC rule
  pins SIM905 above.

## Last verified date

2026-12-05 — gate run end-to-end against this tree: `population=310,
findings=2980`, verdict PASS at ceiling 2980; paired mutation test 8 cases, 0
survived (including M1: new lint debt → FAIL).
