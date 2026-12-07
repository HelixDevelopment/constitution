# catalog-engine/lib/parse_gate.py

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
Parses a pre-build verification gate file into **one catalog record per `CM-*` gate**. It is the module that decides
"which gates exist", and it recognises **three** registration forms, each **structurally**:

| Form | Shape | What it means |
| --- | --- | --- |
| **F1** echo-banner | `echo -n "  CM-<ID>: <what-it-checks>... "` | the literal banner; it both **defines** the gate and carries its human-readable description |
| **F2** wrapper-call | `<wrapper> "CM-<ID>" "<desc>" …` | the gate name is the **first argument** of a shell helper whose body prints the verdict banner from that argument (`echo -n "  ${label}: …"` / `log_pass "${label}: …"`). A literal `CM-<ID>:` never appears in such a banner, so **F1 cannot see it** |
| **F3** log-verdict | `log_pass\|log_fail "CM-<ID>: <text>"` | a gate with **no** F1 banner — a verdict-line-only gate |

F2 wrappers are **detected from the function bodies, never named in this engine** (§11.4.28 — no project literal).
Precedence is **F1 > F2 > F3** per gate id (first occurrence within a form wins), so adding F2/F3 recognition never
changes an existing F1 record. Each record captures its **source line number** so a reader can jump to the gate.

The F2/F3 forms exist because of a measured blind spot: before ATM-1473 only F1 was recognised, so every gate
registered through a helper was **invisible** to the catalog — the catalog and the pairing audit disagreed about
which gates exist.

## Prerequisites
- `python3` (stdlib only: `re`, `os`, `sys`).
- An absolute path to the gate file (the pre-build verification script) and a type-root tag.

## Usage examples
```python
from lib.parse_gate import parse_gate_file, unrecognised_call_forms_file

records = parse_gate_file("/abs/path/pre_build_verification.sh", "gate")
blind   = unrecognised_call_forms_file("/abs/path/pre_build_verification.sh")
```

As a module (this is a **library** with CLI modes, not primarily a CLI):

```bash
python3 lib/parse_gate.py --selftest                                  # golden + refusal assertions
python3 lib/parse_gate.py --wrapper-ids  FILE   > f2_ids.txt          # the F2 gate ids
python3 lib/parse_gate.py --verdict-ids  FILE   > f3_ids.txt          # the F3-only gate ids
python3 lib/parse_gate.py --unrecognised FILE [--exempt a,b]          # blind-spot guard
python3 lib/parse_gate.py --report       FILE                          # wrappers + per-form counts
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | ok — the mode ran and produced its output (and, for `--unrecognised`, found nothing unaccounted for) |
| `1` | a **finding** — `--unrecognised` found a call form it cannot classify, or `--selftest` failed an assertion |
| `2` | usage or IO error — bad arguments, unreadable input |

`--wrapper-ids` and `--verdict-ids` are consumed by the **gate↔mutation pairing audit**
(`docs/scripts/audit_gate_mutation_pairing.md`), so the catalog and the audit cannot disagree about which gates exist:
they share this one implementation rather than each deriving its own list.

## Edge cases
- **A count is a lead, the lines are the finding** (§11.4.201(7)). Counting raw `CM-*` tokens in the gate file
  overstates the gate count, because most tokens are cross-reference mentions in comments. Measured at design time:
  632 raw `CM-*` tokens in the gate file but only 510 gate **definitions** via the echo-`n` idiom. Do not report the
  raw token count as the gate count.
- **An unclosed function body leaks its binding into the next one.** The parser has an explicit sibling-stop for an
  unclosed body, and the suite has a mutant ("drop the unclosed-body sibling stop") that must be killed. If you edit
  the body scanner, that mutant is what will catch the regression.
- **A call whose id sits on the **next line** must still be recognised.** Continuation-line joining is load-bearing;
  a mutant that drops it ("a call whose id is on the next line is lost") is part of the paired set.
- **`--unrecognised` is the blind-spot guard, and it is the important mode.** A fourth call form appearing in the
  gate file would otherwise be silently dropped from the catalog — exactly the class of defect ATM-1473 was. Wire it
  into CI with an explicit `--exempt` list so a genuinely-new shape is a deliberate decision (§11.4.276(C)
  class-exhaustive closure), never an omission.
- **`--exempt` silences the guard for the named identifiers**; the selftest asserts both that exempting silences it
  **and** that the guard still fires without the exemption (the false-positive/false-negative pair).
- **This is a parser, not a judge.** It records that a gate is registered and where; whether the gate is genuine,
  correct or adequately paired is the pairing audit's and the reviewer's question.

## Internal behaviour
1. Read the file once, keeping line numbers.
2. Detect wrapper functions by scanning function bodies for the "print the banner from an argument" shape; record each
   wrapper's name and its argument position.
3. Single pass over the file, matching F1 banners, F2 wrapper calls and F3 verdict lines; for each new gate id apply
   F1 > F2 > F3 precedence and keep the first occurrence within a form.
4. Emit one dict per gate in the §2 record schema, carrying the source line.
5. `--unrecognised` re-scans for call shapes that look like gate registrations but matched none of F1/F2/F3, minus the
   `--exempt` list, and exits `1` if any remain.
6. `--selftest` runs golden assertions and refusal assertions against bundled fixtures, plus the id-listing
   assertions, and prints `VERDICT: GREEN` / a failing verdict.

## Related scripts
- `scripts/catalog-engine/lib/parse_mutation.py` — the other half of the §1.1 gate↔mutation relationship.
- `scripts/catalog-engine/lib/scan.py` — the caller.
- `scripts/catalog-engine/tests/test_parse_gate_wrappers.sh` — the behaviour + paired-mutation suite for exactly this
  module (10 checks, every mutant must be killed).
- `docs/scripts/audit_gate_mutation_pairing.md` — the audit that shares the F2/F3 listing modes.
- `Constitution.md` §11.4.28, §11.4.201(7), §11.4.273, §11.4.276(C).

## Last verified
2026-12-05T09:00:00Z — `python3 scripts/catalog-engine/lib/parse_gate.py --selftest` → exit `0`, `VERDICT: GREEN`,
with `[PASS] wrapper_call_ids lists exactly the F2 ids`, `[PASS] verdict_line_ids lists the F3-only id` and
`[PASS] exempting the ident silences the guard`.
`bash scripts/catalog-engine/tests/test_parse_gate_wrappers.sh` → exit `0`, `RESULT: 10 passed, 0 failed`, including
`mutant killed: drop continuation-line joining` and `mutant killed: drop the unclosed-body sibling stop`.
