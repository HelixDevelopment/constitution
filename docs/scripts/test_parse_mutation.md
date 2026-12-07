# catalog-engine/tests/test_parse_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Cases it asserts](#cases-it-asserts)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Behaviour **and paired-mutation** test of `scripts/catalog-engine/lib/parse_mutation.py` (CON-083).

`parse_mutation.py` turns a §1.1 meta-test file into one catalog record per mutation block
(`— CM-<ID> mutation: <what> —`). **Until this test, no test exercised it at all** — and the full-suite manifest row
claimed otherwise: it said `"imported by parse_gate.py; tested by scripts/catalog-engine/tests"`, but `parse_gate.py`
only mentions the module in a **comment**, the real importer is `scan.py`, and the only test in that directory covers
`parse_gate.py`.

This test runs the parser through its **real import path** on golden fixtures and then runs the same checks against
deliberately broken copies of the parser, each of which must make a check fail (§1.1). The **oracle is SPECIFIED** by
the parser's own header, not by its current output — which is what makes the assertions independent of the code under
test (§11.4.245).

## Prerequisites
- `bash`, `python3`.
- Writes only under a `mktemp` directory removed on exit. No network, no credentials.

## Usage examples
```bash
bash scripts/catalog-engine/tests/test_parse_mutation.sh
# RESULT: passed=10 failed=0   → exit 0
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | every check passed **and** every mutant was killed |
| `1` | a check failed, **or a mutant survived** |
| `2` | environment error |

## Cases it asserts
Golden fixtures:
- one record per **distinct** gate;
- **first block wins** when a gate appears in more than one mutation block;
- the **`expect_prebuild_fail` window of 12 lines** — inside the window associates, beyond it does not;
- **ATM id extraction** onto the record;
- **gate-header description inheritance** when the block restates none;
- an **unreadable path** is refused rather than silently treated as zero mutations.

Paired mutants — measured dead 2026-12-05:

| Mutant | Killed by |
| --- | --- |
| `no_count_form` | `FAILED:edge-in-window-count-form` |
| `gap_flip` | `FAILED:one-proves-fail,far-window-12` |
| `crash_missing` | `LOAD-FAILED` |
| `line0` | `FAILED:one-source-line,edge-in-window-count-form` |

## Edge cases
- **A surviving mutant is a failure, not a warning.** The suite's exit `1` covers both "a check failed" and "a mutant
  survived", because an assertion no mutation can break is decoration (§1.1).
- **The `crash_missing` mutant is killed on `LOAD-FAILED`, not on an assertion.** A parser that stops importing is
  caught at load; the suite reports that distinctly so a green cannot hide behind an import error.
- **The manifest row that claimed coverage was wrong, and that is the point.** A row asserting "tested by X" is a
  claim, not evidence (§11.4.262) — this suite exists because nobody checked the claim. The same audit discipline
  applies to any manifest row you are tempted to trust.
- **The 12-line window is a heuristic.** A block whose `expect_prebuild_fail` sits 13 lines away parses without that
  association and looks healthy. If you edit a mutation block, keep the marker inside the window, and note that the
  `gap_flip` mutant exists specifically to keep that boundary honest.
- **The oracle is the parser's header, not its behaviour.** Writing assertions from observed output would make the
  suite agree with the code whatever the code did (§11.4.245 oracle problem).

## Internal behaviour
1. Locate the parser and the `mktemp` scratch root.
2. Write golden fixture mutation files covering each derivation rule.
3. Run the parser through its real import path and assert each derived field, printing `PASS`/`PASS  mutant … killed`
   lines.
4. For each mutant: copy the parser, apply one named break, re-run the same checks, require a failure.
5. Print `RESULT: passed=<n> failed=<m>` and exit `0`/`1`; `2` on environment error.

## Related scripts
- `scripts/catalog-engine/lib/parse_mutation.py` — the module under test (see `docs/scripts/parse_mutation.md`).
- `scripts/catalog-engine/lib/parse_gate.py` — the parser whose **comment** the wrong manifest row was based on.
- `scripts/catalog-engine/lib/scan.py` — the real importer.
- `scripts/catalog-engine/tests/test_parse_gate_wrappers.sh` — the same pattern for the gate parser.
- `Constitution.md` §1.1, §11.4.245, §11.4.262.

## Last verified
2026-12-05T09:00:00Z — `bash scripts/catalog-engine/tests/test_parse_mutation.sh` → exit `0`,
`RESULT: passed=10 failed=0`, with all four shown mutants killed:
`no_count_form killed (FAILED:edge-in-window-count-form)`, `gap_flip killed (FAILED:one-proves-fail,far-window-12)`,
`crash_missing killed (LOAD-FAILED)`, `line0 killed (FAILED:one-source-line,edge-in-window-count-form)`.
