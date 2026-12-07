# cm_unchecked_throwing_call_ratchet — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T20:10:48Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Why a ratchet, and not "wrap them all"](#why-a-ratchet-and-not-wrap-them-all)
  - [Why an AST census, and not a regex or an ast-grep rule](#why-an-ast-census-and-not-a-regex-or-an-ast-grep-rule)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `constitution/scripts/gates/cm_unchecked_throwing_call_ratchet.sh`.
Paired mutation test: [`cm_unchecked_throwing_call_ratchet_mutation_test`](cm_unchecked_throwing_call_ratchet_mutation_test.md).
Baseline: `docs/findings/unchecked_throwing_call_ratchet.tsv`.

## Overview

A census-plus-ratchet for "unchecked throwing call" hardening debt (§11.4.261):
un-guarded file/OS calls (`open`, `json.load`, `os.*`, `shutil.*`, `tempfile.*`,
`Path.read_text` …) that raise on bad input or a missing path and are not
lexically enclosed by a `try` body.

**This class was assumed to be an in-repo ast-grep rule. It is not.** There is no
`sgconfig.yml`, no `.ast-grep/`, no rule file, no `sg`/`ast-grep` binary and no
history of one; the only trace was a prose note in `pyrightconfig.json`. The
class is therefore a lens-supplied observation. An observation nobody measures is
free to grow — the exact shape §11.4.227(A) and §11.4.261(C) answer for gate and
finding debt — so this gate measures it and freezes growth.

Measured on landing (control-needled):

| tree | unguarded calls | ratcheted? |
| --- | --- | --- |
| `scripts/` | 1,395 (252 files; 598 guarded) | **yes** |
| `tests/` | 478 | no — fence L3, printed every run |
| `progressive/` | 86 | no — fence L3, printed every run |

### Why a ratchet, and not "wrap them all"

Blanket-wrapping ~1,959 sites would be worse than the disease. An un-guarded
exception **exits non-zero and is loud**; a `try/except` around a site whose
failure *should* abort converts a loud crash into a **silent wrong answer** — a
§11.4 anti-bluff violation. Most of these sites are deliberately loud: the
repo's atomic-write helpers do `except BaseException: unlink(tmp); raise`
(clean up *and* re-raise), and `evidence_ref.content_address`'s caller docstring
already states the allow-list rationale ("Raises FileNotFoundError for a missing
path -- callers decide how to classify that").

So the gate does not demand the backlog be cleared today. Debt may be **paid**
(count falls) or **held**; it may not be **increased** (FAIL) and it may not be
**hidden** (a census that cannot run is BLIND, never a clean zero).

### Why an AST census, and not a regex or an ast-grep rule

A regex cannot tell `str.replace()` from `os.replace()`. The first draft of this
census matched attribute names and reported **341 phantom `.replace()` sites**
that were pure string operations — a match on a *carrier*, not the thing
(§11.4.201(7)(a)). The census therefore walks Python's own AST, which is exact.
The paired mutation test keeps a 60-call `str.replace()` regression guard.

## Prerequisites

- `python3` 3.8+ (`ast`). No `ast-grep`, no `ruff`, no third-party package.
- `bash` 4.3+ for `declare -A`.

## Usage

```sh
bash scripts/gates/cm_unchecked_throwing_call_ratchet.sh                 # verdict
bash scripts/gates/cm_unchecked_throwing_call_ratchet.sh --census-only   # numbers, no verdict
bash scripts/gates/cm_unchecked_throwing_call_ratchet.sh --print-baseline \
  > docs/findings/unchecked_throwing_call_ratchet.tsv                    # re-seed
bash scripts/gates/cm_unchecked_throwing_call_ratchet.sh --root /some/tree --baseline /tmp/x.tsv
```

Options: `--root <dir>`, `--baseline <path>`, `--needle <relpath>`,
`--census-only`, `--print-baseline`, `--quiet`, `-h`. Relative paths in the
`--baseline` default are resolved against `--root`.

## Exit codes

| Status | Meaning |
| --- | --- |
| `0` | every class within its recorded ceiling |
| `1` | debt GREW past a ceiling, or the baseline is missing / self-inconsistent |
| `2` | BLIND or config error — `python3` unusable, zero population, planted control not detected, unparseable baseline |
| `64` | usage error |

`--census-only` exits `0` **without issuing a verdict**; a caller treating that
as PASS has misread it (§11.4.1).

## Edge cases

- **A clean tree is not BLIND.** Zero unguarded calls legitimately yields no
  `dir:`/`kind:` rows; the gate treats only `total.txt`/`guarded.txt`/`pop.txt`
  as required. (The first draft got this wrong and went BLIND on the cleanest
  possible tree — a §11.4.201(1) false-positive refusal, caught by this gate's
  own mutation test.)
- **Guarded is not counted.** Only a `try` **body** protects a call; calls in an
  `except` handler, `else` or `finally` run outside the protected region and are
  counted as unguarded.
- **Known imprecision, stated not hidden:** a call inside a function *defined*
  within a `try` body is counted clean although the definition catches nothing.
  This under-reports debt; it never invents it.
- **A missing baseline is a hard FAIL**, not a pass: "we forgot the ceiling" is
  the absence of the mechanism, not compliance.
- **`dir:` rows must sum to `TOTAL`**; a baseline where they disagree FAILs,
  because per-directory ceilings that do not constrain the total are decoration
  and the inconsistency could hide debt.

## Internal behaviour

1. Enumerate `scripts/**/*.py`, skipping the fence (`docs/qa`, `submodules`,
   `__pycache__`, caches, venvs).
2. Parse each file with `ast`; walk it recording every throwing call and whether
   any enclosing node is a `try` **body**.
3. Run a **planted control through that same classifier**: a known-unguarded and
   a known-guarded `open()` must resolve to exactly one of each, else BLIND. The
   control deliberately shares the classifier's load-bearing code path — a probe
   that re-implements the match certifies nothing (§11.4.201(7)(b)).
4. Tally `TOTAL`, `dir:<scripts subdir>`, `kind:<call>`; census `tests/` and
   `progressive/` separately for the L3 report.
5. Compare every class against the baseline; a live class absent from the
   baseline has an implicit ceiling of `0`.

## Related scripts

- [`cm_python_lint_ratchet`](cm_python_lint_ratchet.md) — the sibling ruff-debt
  ratchet whose shape this copies (§11.4.227: extend the house pattern).
- [`cm_script_docs_ratchet`](cm_script_docs_ratchet.md) — §11.4.18 docs ratchet.
- [`cm_gate_ledger_ratchet`](cm_gate_ledger_ratchet.md) — §11.4.227(A) gate
  ledger; this gate's name is implemented, so it needs no deferral row.

## Last verified

2026-12-05 — `--census-only` reported `population=252 unguarded=1395
guarded=598`, `tests/` 478, `progressive/` 86; verdict run PASSed against the
seeded baseline; the paired mutation test reported 11 cases, 0 survived.
