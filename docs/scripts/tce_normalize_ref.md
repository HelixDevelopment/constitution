# tce_normalize_ref.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T12:45:05Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [⚠ Not the copy the test loads](#-not-the-copy-the-test-loads)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exported surface](#exported-surface)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`tce_normalize_ref.py` is an **independent, from-scratch reference implementation** of the
trivial-equivalence (TCE) normaliser used by the mutant-dedup half of DEC-23. Like its sibling
`dec23_key_ref.py` it is an *oracle*, not a product tool, and nothing in the build or the gates calls
**this copy**.

Its job is to let `scripts/fastcycle/tests/test_mutation_reuse_red.sh` prove that the `mr_tce_duplicate`
and `mr_tce_distinct` fixture pairs under `tests/fixtures/mutation_reuse/` really are what they claim —
**before** any claim is made about `gates/mutation_reuse.py`'s `check-duplicate` subcommand. That is
§11.4.245: the oracle must not share code with the implementation it judges.

The rule it encodes (DEC-23 / TCE, R3:36): two mutated gate scripts that differ **only** in comment
placement, blank lines or indentation encode the **same** mutation and must normalise to the same
digest (the real tool reports `DUPLICATE`). Two scripts whose executable content differs — a different
`grep` pattern, a different comparison — must **not** be collapsed (the real tool reports `DISTINCT`).
The second half is the negative control: it proves normalisation does not over-merge genuinely
different mutants.

## ⚠ Not the copy the test loads

There are **two divergent copies**:

| Path | Role |
| --- | --- |
| `scripts/fastcycle/lib/tce_normalize_ref.py` | **this file** — never loaded by anything |
| `scripts/fastcycle/tests/lib/tce_normalize_ref.py` | the copy `test_mutation_reuse_red.sh` actually runs |

This is tracked as `docs/Issues.md` **CON-091** ("two orphan reference copies under
`scripts/fastcycle/lib/` diverge from the copies the test uses (awaiting operator decision O2)"),
status `Operator-blocked`, type `Task`. The `lib/` copies landed in commit `a925a8da` (2026-09-30) and
have never been wired to any caller; the detection report
`docs/qa/con031_excluded_review/excluded_analysis.md` (rows 14 and 20) records the divergence and
recommends retiring both, pending the operator's decision O2.

**Do not build against this copy, and do not delete it before the operator decides** (§11.4.122,
§11.4.124). For the oracle the tests actually use, read `tests/lib/tce_normalize_ref.py`.

## Prerequisites

- `python3` (stdlib only: `hashlib`, `sys`).
- A script path as a positional argument.
- No environment variables are read.

## Usage examples

```bash
# digest of a normalised gate script (this is how an oracle is driven by a test)
python3 scripts/fastcycle/lib/tce_normalize_ref.py \
  scripts/fastcycle/tests/fixtures/mutation_reuse/mr_tce_duplicate/a.sh

# no argument → usage on stderr, exit 2
python3 scripts/fastcycle/lib/tce_normalize_ref.py

# unreadable path → exit 1
python3 scripts/fastcycle/lib/tce_normalize_ref.py /nonexistent.sh
```

As a library:

```python
from tce_normalize_ref import normalise_script, compute_digest
text = normalise_script(open("gate.sh").read())   # -> normalised source text
digest = compute_digest("gate.sh")                # -> hex digest of the normalised text
```

## Exported surface

| Name | Kind | Contract |
| --- | --- | --- |
| `normalise_script(text)` | function | Returns the TCE-normalised form of a script's source text. |
| `compute_digest(path)` | function | Reads `path`, normalises it, returns the hex digest. Raises `OSError` if unreadable. |
| `_normalise_line(line)` | function | Per-line normalisation step (internal, but the unit of the rule). |

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Digest printed on stdout. |
| `1` | `OSError` — the path could not be read. Message prefixed `tce_normalize_ref.py:` on stderr. |
| `2` | Wrong argument count. Usage: `tce_normalize_ref.py <script-path>`. |

## Edge cases

- **A `#` inside a quoted string.** Preserved verbatim. The comment strip stops at the first
  **unquoted** `#`; a naive strip-at-first-`#` would corrupt any gate script that echoes literal text
  containing `#`. The RED test carries a quote-aware control needle for exactly this.
- **Whitespace inside quotes.** Never collapsed. Runs of whitespace **outside** quotes collapse to a
  single space, so 4 vs 6 leading spaces before an `exit 1` normalise identically.
- **A genuinely different pattern.** Must produce a different digest — that is the `mr_tce_distinct`
  negative control.
- **An empty file.** Normalises to an empty string and still yields a well-defined digest.
- **Non-UTF-8 bytes.** Comments in the header state the normalised form is encoded with
  `errors="surrogateescape"` before hashing, so arbitrary bytes do not raise.
- **This copy vs. the used copy.** Divergent (CON-091); expectations generated by one will not match
  the other.

## Internal behaviour

1. Splits the source into lines.
2. Per line: strips from the first **unquoted** `#` to end of line.
3. Per line: strips leading/trailing whitespace and collapses outside-quote whitespace runs to one
   space, leaving quoted spans byte-exact.
4. Joins the normalised lines.
5. Encodes (surrogate-escape safe) and returns the hex digest.

## Related scripts

- `scripts/fastcycle/tests/lib/tce_normalize_ref.py` — **the copy actually used** by the RED test.
- `scripts/fastcycle/tests/test_mutation_reuse_red.sh` — the only consumer of this oracle family; it
  resolves `$HERE/lib/tce_normalize_ref.py` (the `tests/lib/` copy) and references this file's header
  rule when explaining the `DUPLICATE` verdict.
- `scripts/fastcycle/gates/mutation_reuse.py` — the real implementation whose `check-duplicate`
  subcommand this oracle validates.
- `scripts/fastcycle/lib/dec23_key_ref.py` — the sibling oracle for the cache-key half of DEC-23.
- `scripts/fastcycle/tests/fixtures/mutation_reuse/README.md` — fixture pairs and expected outcomes.
- `docs/qa/con031_excluded_review/excluded_analysis.md` — rows 14 and 20 record the orphan copies.
- `docs/Issues.md` CON-091 — the tracked orphan-copy divergence.

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/fastcycle/lib/tce_normalize_ref.py').read())"`
→ exit `0`. `python3 scripts/fastcycle/lib/tce_normalize_ref.py` with no argument → usage on stderr,
exit `2`. The unused-copy claim is corroborated by `grep -rn 'fastcycle/lib/tce_normalize_ref'`: the
only hits outside documentation are a hash row in
`progressive/evidence/PREFLIGHT_MANIFEST.json` and the CON-091 tracker entries — no script loads it.
