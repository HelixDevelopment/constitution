# test_fc_safepath_gitenv_scrub.sh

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

CON-402 fallout (audit F1, 2026-11-16): proves that `tests/check_safepath_census.py` models **exactly one form**
of the file-level git-env scrub per language, and stays fail-closed for every other shape.

The forensic round that forced this file: CON-402 (`3281d92e`) added `import os as _ge_os` plus the
`environ.pop` loop to `cycle/fc_supervisor.py`, and the canonical
`for _ge_v in ...; do unset "$_ge_v"; done` line to `cycle/baseline_replay.sh`. The census refused **both** —
an unmodelled import, and a non-literal `NAME` on `unset` — so `test_fc_safepath_v4r12..v4r15` failed.
Reverting the two scrub hunks made the census PASS again; that toggle is what established the census, not the
scrub, was the thing under test.

## Prerequisites

- `bash`, `python3`, `mktemp`.
- The three files under test, resolvable through `FC_CENSUS_UNDER_TEST`, `FC_SUP_UNDER_TEST`,
  `FC_BR_UNDER_TEST` (defaults point at the in-tree census, `cycle/fc_supervisor.py` and
  `cycle/baseline_replay.sh`).
- No root, no foreign uid, no network.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_safepath_gitenv_scrub.sh

# point every leg at a replica (what the paired-mutation runner does)
FC_CENSUS_UNDER_TEST=/tmp/rep/census.py \
FC_SUP_UNDER_TEST=/tmp/rep/fc_supervisor.py \
FC_BR_UNDER_TEST=/tmp/rep/baseline_replay.sh \
  bash scripts/fastcycle/tests/test_fc_safepath_gitenv_scrub.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every row held — the census accepted each `[GE-real]` file and refused every reshaped form. |
| `1` | A row failed, the file under test was not found, or `mktemp` failed. |

Like the other `test_fc_safepath_*` suites this emits **only `0`/`1`**; it is a harness, not a C-001 result
tool, so rows `2`/`3`/`4` are not part of its own contract. It has **no `SUMMARY pass=/fail=` line** and
**does not count SKIP rows** — a host fact it cannot obtain is reported but never fails the run, so a green
here means "no row failed", not "every row executed".

## Internal behaviour

The suite writes reshaped scratch files and runs the census over each; every row is a *refusal* assertion
except the explicitly labelled golden-false controls.

- `[GE-real]` — the real files pass with **exactly one** EXEMPT scrub row per file. More than one exemption
  also fails: the census is expected to recognise the canonical form, not to wave the class through.
- `[GE-py-*]` — Python reshapes refused: the import alone, a second body statement, a `for`-`else`, a
  non-literal word list, a lowercase word, a displaced pair, another use of `_ge_os`, another `pop`.
- `[GE-sh-*]` — shell reshapes refused: a `$WORD` operand, an extra `unset` operand, an indented line, and a
  **proved** variable or `BASH` among the words (desugared by the census, then refused by the ordinary `unset`
  rules). A canonical line inside a here-document body is *text*, so no EXEMPT row may be produced for it.
- `[GE-sh-attr-*]` / `[GE-sh-sole-*]` (CON-450 round 2) — an attribute on the helper variable via `declare` /
  `local` / `typeset -l -u -c -i`, including through a quoted, escaped, brace or glob NAME, or any other use of
  `_ge_v`, makes the census refuse: the loop could unset other names. Measured in real `bash`, not asserted.
- `[GE-sh-gf-*]` — golden-false controls (§11.4.201(1)): an attribute on another plain NAME, `IFS`, and
  `unset -v` of a non-proved name must be **accepted**, proving the new rules do not over-refuse.
- `[GE-sh-pre-*]` / `[GE-sh-post-*]` (round 3, §11.4.276(E) structural) — any code before the canonical line
  (a `command`/`builtin` wrapper, a `DEBUG`/`ERR` trap, `set`) is refused by a preamble allow-list; comments and
  blank lines stay accepted. After the line, every spelling of an `unset` operand, an `unset` of another
  function of the file, a wrapper running a file function, a redefinition, and a trap that defines a function
  are all refused.
- `[GE-r4-*]` (round 4) — the census reads the file the way `bash` does: bytes, LF only, strict UTF-8, with a
  CLOSED character allow-list. A lone CR, CRLF, VT, FF, FS..US, DEL, NUL, NEL, NBSP and the other Unicode
  spaces, line/paragraph separators, bidi and zero-width characters, non-UTF-8 bytes, and non-ASCII text on a
  code line are refused in leading, comment, blank or code position; line 1 may only be a `#!` line of the
  closed set.
- `[GE-r5-*]` (round 5) — Python is read the way the interpreter reads it: a coding cookie other than
  `utf-8`/`ascii` and a NUL byte are refused; an **unquoted** here-document body holding `$(` or a backtick is
  refused because `bash` runs it.
- `[RVM1-*]`, `[RVM2-*]`, `[RV3M*]` — the reviewers' surviving mutants from rounds 2 and 3, adopted verbatim.
- `[GE-mut-*]` — paired mutants of the census itself; each must make at least one row above fail, which is what
  keeps the refusal rules from being decoration.

## Edge cases

- The reader is byte-exact and LF-only by design: a file with CRLF endings fails **every** row, because the
  census refuses it before any rule runs. Editing the fixtures with an editor that rewrites line endings will
  look like a whole-suite regression.
- This suite proves the census's **verdicts**, not that the census's modelled form is the only safe scrub. A
  scrub shape nobody has thought of is not covered; it is refused only if it happens to desugar into one of the
  modelled refusals. That gap is the reason the reviewer-needle rows keep growing round over round.
- `SKIP` rows (none expected here — this suite needs no foreign uid) would be silently tolerated; the file has
  no summary counter to reveal them.

## Related scripts

- `scripts/fastcycle/tests/check_safepath_census.py` — the census under test.
- `scripts/fastcycle/tests/test_fc_safepath_v4r12.sh` … `test_fc_safepath_v4r15.sh` — the sibling suites whose
  failure produced this file.
- `scripts/fastcycle/cycle/baseline_replay.sh`, `scripts/fastcycle/cycle/fc_supervisor.py` — the two files
  whose scrubs are the subject.
- `scripts/validation/git_env_class_census.py` — the other census the same scrub line is checked by.
