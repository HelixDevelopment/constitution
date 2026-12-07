# cm_instrument_trap_scan.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:13:20Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The rule this gate applies to ITSELF](#the-rule-this-gate-applies-to-itself)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Scans shell sources for the five **measured** instrument-trap classes using
`scripts/gates/lib/instrument_trap_scan.sh` (T220), and reports per-class counts.

Anchor: **§11.4.201** (a measurement whose result is load-bearing must be control-needled) and the standing
reference `docs/guides/shell_instrument_footguns.md` (§11.4.201(12)) — the trap classes are the shell-instrument
footguns measured under T215: exec wrappers that cannot run shell functions, `pgrep -f` self/carrier matches,
delimiter-keyed extractors that truncate their subject, `bash -x` blinded by `exec 2>/dev/null`, and a background
watchdog inheriting a command-substitution's write end.

### The rule this gate applies to ITSELF
Before reporting a corpus clean it runs a **control needle**: it scans a known-trapped fixture and requires a
finding. If the needle returns zero the gate reports `SCANNER-BLIND`, never "corpus clean". A scanner that cannot
see and a clean corpus produce the identical quiet zero (§11.4.201(6)(7)(b)), and a trap scanner that reported a
clean corpus because it was broken would be the exact defect it exists to catch.

## Prerequisites
- POSIX `sh`, `awk`, `grep`, `find`.
- `scripts/gates/lib/instrument_trap_scan.sh` — the scanner (T220).
- A known-trapped fixture set (`--fixtures`), used as the control needle.
- A corpus root (`--corpus-root`, default: the repository this script lives in).
- Read-only w.r.t. the repository.

## Usage examples
```bash
# CORPUS mode: verdict/summary over the configured corpus, with per-class counts
sh scripts/gates/cm_instrument_trap_scan.sh

# CORPUS mode over a different tree, with an explicit needle fixture set
sh scripts/gates/cm_instrument_trap_scan.sh --corpus-root /path/to/tree --fixtures /path/to/fixtures

# FILE mode: one FINDING line per hit and nothing else (rc 0 clean, 1 findings, 3 scanner blind)
sh scripts/gates/cm_instrument_trap_scan.sh scripts/gates/cm_foo.sh scripts/lib/bar.sh
```
Flags: `--corpus-root <dir>`, `--fixtures <dir>`, plus bare file arguments (which select FILE mode).

## Exit codes
| Mode | Code | Meaning |
| --- | --- | --- |
| FILE | `0` | Clean — no finding in the given files. |
| FILE | `1` | Findings present. |
| FILE | `3` | Scanner blind (the needle did not fire). |
| CORPUS | `0` | Verdict PASS or a census-with-findings (see below). |
| CORPUS | `1` | The scanner could not see, or the corpus could not be read. |

FILE mode is deliberately quiet on a clean file: a banner containing the word `FINDING` would make "no findings"
unreadable.

## Edge cases
- **Findings are advisory-by-count in CORPUS mode, not a hard corpus FAIL.** The gate records the per-class census
  and FAILs only on a scanner that cannot see or a corpus it could not read. Converting a pre-existing corpus census
  into a hard build refusal on day one would be a false-refusal engine against code that predates the rule
  (§11.4.201(1)); the monotone-ratchet mechanism for that debt is §11.4.227's, not this gate's to invent.
- **Scanner blind** → `SCANNER-BLIND` (FILE mode exit `3`), never "corpus clean".
- **Measured on this checkout (2026-12-04):** CORPUS mode found 11 `FINDING` lines across the tree while the summary
  remained `PASS=4 FAIL=0 BLIND=0 SKIP=0` with exit `0` — an exact illustration of the advisory-by-count policy. One
  real hit:
  ```text
  FINDING trap_greedy_display_transform ./scripts/gates/suite_verdict_set_check_mutation_test.sh:387 CORE_FILES="$(sed -n 's/^FILES="\(.*\)"$/\1/p' "$CORE" | head -1)"
  ```
- **FILE mode exit codes are not the corpus contract.** A caller that treats FILE-mode `1` as "the gate failed" will
  misread a legitimate finding; a caller that treats it as `0` will hide one.

## Internal behaviour
1. Parses `--corpus-root`, `--fixtures` and any file arguments.
2. FILE mode: runs the scanner over the named files and prints `FINDING <class> <file>:<line> <text>` per hit, then
   exits `0`/`1`/`3`.
3. CORPUS mode: runs the control needle over the known-trapped fixtures first; a needle that returns zero is
   `SCANNER-BLIND`.
4. Scans the corpus root, groups findings per class, and emits `CN-VERDICT` lines plus `CN-SUMMARY` with per-class
   counts.

## Paired mutation
`scripts/gates/cm_instrument_trap_scan_mutation_test.sh` is the §1.1 paired mutation and the file the release suite
invokes. It removes one trap rule from the scanner and requires the needle to return zero, turning the gate
`SCANNER-BLIND`; and it adds a trapped fixture requiring a finding — proving the needle is live and the scanner is
not decorative.

## Related scripts
- `scripts/gates/lib/instrument_trap_scan.sh` — the scanner (T220).
- `docs/guides/shell_instrument_footguns.md` — the standing reference listing the trap classes and their
  countermeasures (§11.4.201(12)).
- `scripts/gates/cm_control_needle_required.sh` — the general rule this gate applies to itself.
- `scripts/gates/cm_guard_class_p_not_overridable.sh` — the §11.4.287 destructive-path guard, a different tripwire.
- `Constitution.md` §11.4.201 — the anchor.

## Last verified
2026-12-04T19:13:20Z — `sh scripts/gates/cm_instrument_trap_scan.sh` → exit `0` in CORPUS mode with 11 advisory
findings and a clean scanner:

```text
CN-SUMMARY	CM-INSTRUMENT-TRAP-SCAN	PASS=4 FAIL=0 BLIND=0 SKIP=0
```
