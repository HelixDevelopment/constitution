# test_consumer_required_helper_l29_skip_r1_regression.sh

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

The CON-222 / CON-223 regression guard for the `L29` leg of `test_consumer_required_helper.sh` — review `fu_b`
findings F1 and F2, reviewer mutants **RV-E** and **RV-F**.

The defect it was written for, in the header's own words: a host without a usable UTF-8 locale makes `L29` a
SKIP-with-reason; **before CON-222 that SKIP never reached the suite verdict** — the run printed
`SUMMARY N pass / 0 fail` and exited `0`, so a whole leg silently had not run. Two reviewer mutants survived
that state: **RV-E** (the SKIP counted as a PASS through `ok`) and **RV-F** (the SKIP line dropped entirely). A
third finding, **F2**, was that an ambient `FC_L29_CANDIDATES` value was honoured silently.

Two further contracts it pins: whenever `FC_L29_CANDIDATES` is set at all, a note line must name its value
(CON-223), and a SKIP it causes must end the run with `77` (CON-222).

This file also carries `fastcycle-timeout-s: 1200` in its header, because a run is "about a minute each; host
safety" and there are five runs (one control plus four mutants) — one at a time, deliberately.

## Prerequisites

- `bash`, `sqlite3`, **a git checkout** of the constitution tree (both are hard requirements, see exit `77`),
  `python3`, `safe_rm.sh`.
- Nothing else is faked: the `scripts/` tree plus `Constitution.md` are copied out with
  `git ls-files -z -- scripts Constitution.md | xargs -0 cp -P --parents`, so symlinks stay links.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_consumer_required_helper_l29_skip_r1_regression.sh
```

No flags. The single environment override it uses is internal to the run: `FC_L29_CANDIDATES=zz_ZZ.UTF-8` is
exported by the harness to simulate a host without that locale, and the checked tree is never modified.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check passed: the control was honest **and** all four mutants were killed. |
| `1` | Any check failed — control not honest, a mutant survived, a copy failed, or `mktemp` failed. |
| `77` | `SKIP` with `reason=topology_unsupported`: `sqlite3` absent, **or** this tree is not a git checkout (the tracked `scripts/` tree cannot be copied). |

Points a caller must know:

- **`77` is emitted before any work, with a message naming the cause.** It is not C-001's `4` (`BLIND`) and not
  `3`: nothing was measured, so no verdict exists, and the file chooses the autoconf-style skip code rather than
  pretending a verdict. That is the same `77` the suite under test emits, so the two files agree with each other
  and disagree with the house C-001 table.
- **The last line is the summary and it is not an `exit`.** The tail is
  `[ "$fail" = 0 ]`, so success is that test's status; the `=== consumer_required helper L29 skip r1 (CON-222,
  CON-223): pass=N fail=M ===` line above it is the only human-readable account.
- `mktemp` failure is reported as `NOT ok mktemp failed` and exits `1` — unlike the helper suite, which exits `2`
  for the same condition. Two suites in one family disagree on that code.
- A mutant whose edit "did not apply" is `NOT ok mutant <name>: edit did not apply (blind)` and counts as a
  failure, never as a kill — an unapplied mutation would otherwise look like a killed one.

## Internal behaviour

- Builds `$W/base/constitution` from the tracked tree, deliberately named `constitution` and deliberately
  carrying `Constitution.md`: `monday_dryrun` derives the canon root from that layout and **fails without it** —
  the header records that as measured, not assumed.
- `judge <dir>` runs the **real** helper test inside the copy with `FC_L29_CANDIDATES=zz_ZZ.UTF-8` and
  `FC_HELPER_UNDER_TEST` pointing at the copy's *unmutated* helper — which skips Part 4 (the slow real
  `cycle_report` suites, "it does not touch L29"). Under `nice -n 10 timeout 600`.
- The **control needle** is a five-part conjunction, and every part is load-bearing:
  `rc == 77`, zero `^NOT ok` lines, a matching `^SKIP: L29 .*reason=topology_unsupported$`, a
  `^SUMMARY: <n> pass / 0 fail / 1 skip (skipped: L29)$` line, and the
  `^note: FC_L29_CANDIDATES override in effect: [zz_ZZ.UTF-8]` line. Missing the SUMMARY clause is exactly the
  pre-CON-222 defect; missing the note is F2.
- `mut <name> <old> <new>` copies the tree again, replaces a pattern that **must occur exactly once**
  (`assert s.count(old) == 1`), and requires `judge` to return non-zero. Survival prints
  `mutant <name> SURVIVED (<reason>)`; a kill prints `mutant <name> killed (<reason>)`.
- The four mutants, all verbatim or near-verbatim from the review: `RV-E_skip_counted_as_pass`
  (`SKIP*) echo "$1"; skipped L29 ;;` → `SKIP*) ok "$1" ;;`), `RV-F_skip_line_dropped` (`→ SKIP*) : ;;`),
  `M3_exit_ignores_skip` (`if [ "$S" -gt 0 ]; then   # CON-222` → `if false; then`), and `M4_no_override_note`
  (`if [ "${FC_L29_CANDIDATES+set}" = set ]; then echo` → `if false; then echo`).
- Every mutant tree is removed with `safe_rm_rf` bounded by `SAFE_RM_ALLOWED_ROOTS="$W"`, and the whole scratch
  root by an `EXIT` trap. `$HOME` is never reassigned.

## Edge cases

- **Roughly five runs × ~1 minute** — hence the 1200 s annotation. `timeout 600` is applied per run, not to the
  whole file, so a hung leg costs six minutes before the check fails.
- **The assertion is on the copy, not on the real helper.** A mutant that only the real `cycle_report` suites
  would catch is out of scope here — that is `test_consumer_required_mutations.sh`'s `Part 3b` job, and its
  header warns about precisely this gap.
- **Anchor drift will read as a product regression.** Each mutant pattern includes a literal comment
  (`# CON-222`) or an exact shell fragment from the helper suite; refactoring that line turns four kills into
  four "edit did not apply" failures.
- **Not covered:** any locale other than the simulated `zz_ZZ.UTF-8`, and whether a *present* UTF-8 locale changes
  `L29`'s result — the honest-locale path is the helper suite's own job.

## Related scripts

- `test_consumer_required_helper.sh` — the suite under guard; its `L29` leg and its `77` exit are the subject.
- `test_consumer_required_mutations.sh` — the broader paired-mutation sweep over `lib/consumer_required.sh`.
- `scripts/fastcycle/tests/lib/consumer_required.sh` — the helper whose dispatch function both mutants target.
- `scripts/lib/safe_rm.sh` — the only deletion mechanism used.
