# D15 decision note — TOON suites vs the absent `toon_format` prerequisite

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:35:00Z |
| Status | active |

## Table of contents

- [What the finding said](#what-the-finding-said)
- [What was measured (2026-12-05, this host)](#what-was-measured-2026-12-05-this-host)
- [Part 1 — FIXED (deterministic defect, one correct answer)](#part-1-fixed-deterministic-defect-one-correct-answer)
- [Part 2 — OPEN: does the skip path also need to keep asserting the degradation cases?](#part-2-open-does-the-skip-path-also-need-to-keep-asserting-the-degradation-cases)

**Source finding:** CON-661 `docs/reports/CON-661_full_suite_failure_classification.md` §D15.
**Status:** Part 1 FIXED (deterministic defect, one correct answer). Part 2 OPEN — operator decision
requested; recommendation recorded below, deliberately not applied.
**Roadmap item:** CON-668.

## What the finding said

`tests/toon/test_*.py` (six files) "require the third-party `toon_format` package; it is not installed
here, so `toon_payload` degrades to `reason="toon_unavailable"` and every encoder case FAILs
(`test_property.py` PASS 1 FAIL 400, `test_unit.py` PASS 39 FAIL 54). Whether this should SKIP-with-reason
(`hardware_not_present`, the precedent used for the absent `lumen` binary) or stay a real failure depends on
whether `toon_format` is a declared prerequisite: a blanket file-level skip would ALSO hide the 39
legitimately-passing degradation cases, so the honest fix is per-case tagging in the six files.
Not done here — a blanket `|| skip` is exactly what CON-661 forbids."

## What was measured (2026-12-05, this host)

| measurement | result |
| --- | --- |
| `import toon_format` under the real `$HOME` | present — `/home/milosvasic/.local/lib/python3.14/site-packages/toon_format` (v1.2.0) |
| all six suites, real `$HOME` | **all green**: unit 185, property 1601, security 366, determinism 33, integration 28, perf 5 — no skips |
| all six suites, runner-style isolated `$HOME` (+ `PYTHONUSERBASE`) | `test_unit` 39/54, `test_property` 1/400, and **four suites crash** with an uncaught `ToonUnsupportedError` (`toon_unavailable`) instead of reporting any verdict |
| `tests/toon/run_all.sh --fast`, isolated `$HOME` | `ENV-ERROR ... exit 2` — the runner reads rc 2 as **FAIL**, not SKIP |

So the cause is **not** a missing dependency and **not** a conformance defect: the library is installed,
and the full-suite runner's per-unit `HOME` isolation removes `~/.local/.../site-packages` from the search
path. This is the **D9 class** (a prerequisite the isolation removes), one layer deeper: `run_all.sh` already
refused to run blind (correct in spirit) but chose an exit code the runner cannot read as a SKIP.

## Part 1 — FIXED (deterministic defect, one correct answer)

A suite whose declared external prerequisite is absent must emit `SKIP reason=<closed code>` + exit 77 —
never crash, never FAIL (§11.4.3, §11.4.69; the D9 `artifact_not_yet_built` precedent). Implemented:

- `tests/toon/toon_testlib.py`: `encoder_available()` + `require_encoder(name)` (prints the cause, then
  `SKIP reason=artifact_not_yet_built` last, exit 77). Code chosen from the closed set: the library is an
  optional external tool that is not built/installed in this environment.
- all six suites call `require_encoder(<name>)` right after `load_module()`.
- `test_mutation.py` refuses to run without the encoder **and** treats a member's rc 77 as an env failure,
  never as a "mutant killed" — otherwise a missing prerequisite would score 13 false KILLED verdicts.
- `run_all.sh` env gate: `ENV-ERROR` + `SKIP reason=artifact_not_yet_built` + exit 77; a member's 77 is
  counted as a skip and re-emitted as the aggregate SKIP line (never a PASS).

Proof, both directions (§11.4.107(10) / §11.4.201(1)):

- encoder present: 7/7 units green (2218 assertions), `run_all: PASS 5/5`, no skip path taken;
- encoder absent: 7/7 units rc 77 with `SKIP reason=artifact_not_yet_built` last; `run_all` rc 77 likewise;
- paired mutation: deleting `require_encoder("unit")` reproduces the reported `PASS 39 FAIL 54` and rc 1 —
  restoring it returns the honest SKIP, so the guard is load-bearing, not decoration.

## Part 2 — OPEN: does the skip path also need to keep asserting the degradation cases?

Two defensible shapes remain. **This is the operator's call, not a silent pick.**

**Option A — whole-unit SKIP when the prerequisite is absent (what Part 1 does).**
Simple, matches the repo's existing policy for an absent external tool (`lumen`, D9), and loses nothing on a
host that has the library (the same 39 assertions run there, inside the green 185). Its cost: on a host
WITHOUT the library, nothing tests `toon_payload` at all — and that is precisely the environment where the
module's `toon_unavailable` degradation contract is the only behaviour it has.

**Option B — per-case tagging: run the degradation/refusal cases, skip only the encoder-dependent ones, and
still exit 77 with `SKIP reason=...`.**
Strictly better coverage (the degradation contract is asserted exactly where it matters), and it is what the
CON-661 report recommends. Its cost is real: 25 case loops across six files must be gated so no encoder call
is reached when the library is absent (four of the six suites currently crash before any verdict); and the
13 mutants in `test_mutation.py` reference those case labels, so the mutation driver needs re-validation
(old-space: a skipped case must also never be counted as a kill, which Part 1 now enforces).

**Recommendation: Option A now, Option B as its own tracked item.** A is what Part 1 lands and it removes
the false FAILs and crashes immediately with a small, reviewable diff; B is a real improvement but it is a
restructuring of six suites plus a re-validation of the whole paired-mutation set, and bundling it into a
determinism remediation would make both changes unreviewable. If the operator prefers B instead, Part 1's
`require_encoder` guard is still required — B changes only what happens *after* the guard.

**Un-skip proof for either option:** the skip depends solely on the library's importability, and the same
seven units run green the moment it is present (measured above), so the skip is a precondition, not a
disablement.

**Operator question:** which shape should the TOON suites carry — A (whole-unit SKIP, landed) or B
(per-case tagging, tracked separately)?
