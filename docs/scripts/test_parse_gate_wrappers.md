# catalog-engine/tests/test_parse_gate_wrappers.sh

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
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Behaviour **and paired-mutation** test of the gate-registration recognition in
`scripts/catalog-engine/lib/parse_gate.py` (ATM-1473).

**Why it exists.** A pre-build gate can be registered three ways: a literal `echo -n "  CM-X: …"` banner (F1), a call of
a shell helper that takes the gate name as its **first argument** and prints the banner from it (F2, e.g.
`_r5_run_gate "CM-X" …`), or a `log_pass|log_fail "CM-X: …"` verdict line with no banner (F3). **Before ATM-1473 only
F1 was recognised, so every F2/F3 gate was invisible to the catalog.**

This test proves, through the parser's **real import path and real command line**, that:
- F2 and F3 **are** recognised (golden);
- malformed or look-alike input is refused or ignored (refusals);
- an **UNRECOGNISED** helper shape is reported rather than silently dropped (blind-spot guard);
- and — by running the same checks against deliberately broken copies of the parser — that **every check can fail**
  (paired mutants, §1.1).

## Prerequisites
- `bash`, `python3`.
- Writes only under a `mktemp` directory removed on exit.
- `GATE_FILE=<pre_build_verification.sh>` is optional and, when set, additionally asserts the catalog covers **every call
  site** of a real gate file.

## Usage examples
```bash
bash scripts/catalog-engine/tests/test_parse_gate_wrappers.sh
# RESULT: 10 passed, 0 failed   → exit 0

# additionally prove coverage against a REAL gate file
GATE_FILE=pre_build_verification.sh bash scripts/catalog-engine/tests/test_parse_gate_wrappers.sh
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | every check passed **and** every mutant was killed |
| `1` | a check failed, **or a mutant survived** |
| `2` | environment error |

A surviving mutant is exit `1`, never a pass: an unkillable assertion is decoration, and this suite treats it exactly
as a failed check.

## Edge cases
- **Without `GATE_FILE` the suite proves the parser's rules, not the corpus.** The optional `GATE_FILE` mode is the only
  part that asserts a **real** gate file's call sites are all covered; a green run without it does not mean the real
  file has no unrecognised shapes. Wire `GATE_FILE` in CI if you want the corpus assertion.
- **Two mutants name defects that are easy to reintroduce while "tidying" the scanner**, and both must stay killed:
  dropping **continuation-line joining** (a call whose id is on the *next* line is lost) and dropping the
  **unclosed-body sibling stop** (an unclosed function leaks its binding into the next one).
- **The blind-spot guard is the load-bearing assertion.** A fourth call form appearing in a real gate file would be
  silently dropped from the catalog — precisely the ATM-1473 defect class. The suite asserts an unrecognised shape is
  *reported*, not that it is parsed.
- **Mutant killing is done against broken copies, not the live module.** The suite copies the parser, breaks the copy,
  and asserts the checks fail there; the working tree is untouched.
- **A refusal is a first-class expectation.** Look-alike input that is *not* a gate registration must be ignored — a
  parser that recognised everything would inflate the gate inventory, which is the opposite bluff.

## Internal behaviour
1. Build golden fixtures for F1, F2 and F3 and run the parser through its **real CLI modes**
   (`--wrapper-ids`, `--verdict-ids`, `--unrecognised`, `--report`, `--selftest`) rather than by importing internals.
2. Assert the expected ids appear in each mode's output and that look-alikes do not.
3. Assert `--unrecognised` reports an unrecognised helper shape.
4. For each mutant: copy `parse_gate.py`, apply one break, re-run the same checks, and require at least one to fail.
5. When `GATE_FILE` is set, additionally check every call site in the real file is covered.
6. Print `RESULT: N passed, M failed` and one `PASS  mutant <name> killed (…)` line per killed mutant.

## Related scripts
- `scripts/catalog-engine/lib/parse_gate.py` — the module under test (see `docs/scripts/parse_gate.md`).
- `scripts/catalog-engine/tests/test_parse_mutation.sh` — the same pattern for the mutation parser.
- `scripts/catalog-engine/validators/validate_catalog.py` — the deriver-level self-validation.
- `Constitution.md` §1.1, §11.4.276(C) — the paired-mutation and class-exhaustive-closure anchors.

## Last verified
2026-12-05T09:00:00Z — `bash scripts/catalog-engine/tests/test_parse_gate_wrappers.sh` → exit `0`,
`RESULT: 10 passed, 0 failed`, including `PASS  mutant killed: drop continuation-line joining …` and
`PASS  mutant killed: drop the unclosed-body sibling stop …`. The `GATE_FILE` mode was **not** exercised in this pass.
