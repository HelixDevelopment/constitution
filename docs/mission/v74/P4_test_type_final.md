# P4 — Test-type coverage: the final 15-row table (real gate verdict + recorded exit codes)

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T09:29:09Z |
| Status | active |

## Table of contents

- [1. The tool verdict (real, captured this run)](#1-the-tool-verdict-real-captured-this-run)
- [2. The 15-row table](#2-the-15-row-table)
  - [Count of types with a REAL executed PASS](#count-of-types-with-a-real-executed-pass)
- [3. Types with ZERO tests, and their §11.4.3 SKIP reason](#3-types-with-zero-tests-and-their-1143-skip-reason)
- [4. What is still open (no fix attempted here)](#4-what-is-still-open-no-fix-attempted-here)
- [5. Honest boundary](#5-honest-boundary)

Scope: the 15 §11.4.27 test types against `config/full_suite_manifest.tsv`, plus the **real captured exit code**
already recorded for each type. This document does not re-run the suites: the exit codes below are read from
evidence captured by the P2 and P4 workers (`/tmp/v74_p2_exec.tsv`, `/tmp/v74_p2_logs/`, `/tmp/v74_p4/`) and from
the two mission documents that recorded their own runs. A type is never marked covered because a file exists.

Anti-bluff posture (§11.4.6): every row names **the exact source of its exit code**, so any number here can be
re-checked against that file. Where a type has no executed verdict, the row says so instead of guessing.

---

## 1. The tool verdict (real, captured this run)

Command: `bash tests/test_type_coverage.sh` (305 s timeout applied; it returned in well under it).

The tool is a pure text census over the manifest plus the recorded matrix — it does **not** execute any suite, so
it is cheap and cannot have been the source of the previous workers' exhaustion.

```text
TYPE             MEASURED RECORDED  VERDICT
unit                    7  COVERED  ok
integration             5  COVERED  ok
e2e                     4  COVERED  ok
full-automation        14  COVERED  ok
security               20  COVERED  ok
ddos                    1  COVERED  ok
scaling                 1  COVERED  ok
chaos                  12  COVERED  ok
stress                  5  COVERED  ok
performance             6  COVERED  ok
benchmarking            1  COVERED  ok
ui                      2  COVERED  ok
ux                      1  COVERED  ok
Challenges              0  SKIPPED  ok
HelixQA                 1  PARTIAL  ok
  submodule             -  absent  ok
  submodule             -  present  NOTE
TOTALS: rows=1255 runall=14  COVERED=13 PARTIAL=1 SKIPPED=1 types=15
OK: measured reality matches the recorded §11.4.27 test-type matrix
EXIT=0
```

**Verdict: `OK` / exit 0 — the measured manifest reality agrees with the recorded §11.4.27 matrix (13 COVERED,
1 PARTIAL, 1 SKIPPED, 15 types, 1255 manifest rows).** This is a *registration* verdict: it proves every type is
declared and none silently lost its rows. It proves nothing about whether the suites pass — that is column
"last recorded exit code" below, and the two disagree in three places, which is the point of keeping both.

`bash scripts/test/test_type_coverage.sh` does not exist (checked; `find` returns only
`tests/test_type_coverage.sh`, its user guide `docs/testing/test_type_coverage.md`, and the paired mutation test
`tests/gates/test_type_coverage_probe_mutation_test.sh`).

---

## 2. The 15-row table

`manifest rows` = the tool's MEASURED count. `last recorded exit code` = the newest real captured exit code for
that type; where two exist (before/after a fix or a budget raise) the newest is shown with the superseded one in
the verdict cell so nothing is hidden. `source` = the file the number was read from.

| # | Type | manifest rows | last recorded exit code | verdict | source of that number |
|---|------|--------------:|------------------------:|---------|-----------------------|
| 1 | unit | 7 | **0** | **PASS** — runs, passes (`tests/toon/test_unit.py`, `tests/sync/test_unit.py`, both 0) | `/tmp/v74_p2_exec.tsv` rows 1–2 |
| 2 | integration | 5 | **0** | **PASS** — runs, passes, 3 s | `/tmp/v74_p2_exec.tsv` |
| 3 | e2e | 4 | **0** (was 1) | **PASS** — `PASS 31 FAIL 0`; the old `exit=1` was the false-FAIL signal, fixed in P4 | parent-verified re-run of `tests/install/test_e2e.sh`; fix recorded in `docs/mission/v74/P4_e2e_false_failure.md` (update → exit 0, PASS); P2's old `exit=1` in `/tmp/v74_p2_exec.tsv` |
| 4 | full-automation | 14 | **124** (1800 s cap) with a sub-test **rc=1** | **NOT A PASS** — `test_generator_atomic rc=1 PASS=42 FAIL=15` (15 real FAILs); the overall 124 is the timeout cap on top of a genuinely red suite | `/tmp/v74_p4/layout_run.rc` (`rc=124 elapsed=1800s`) + `/tmp/v74_p4/layout_run.log` |
| 5 | security | 20 | **0** | **PASS** — runs, passes, 51 s | `/tmp/v74_p2_exec.tsv` |
| 6 | ddos | 1 | **0** | **PASS** — runs, passes | `/tmp/v74_p2_exec.tsv` |
| 7 | scaling | 1 | **0** | **PASS** — runs, passes, 17 s | `/tmp/v74_p2_exec.tsv` |
| 8 | chaos | 12 | **0** | **PASS** — runs, passes | `/tmp/v74_p2_exec.tsv` |
| 9 | stress | 5 | **0** (was 124) | **PASS** — `stress_perf: PASS 12 FAIL 0`; the 124 was a budget artefact at 201 s, not a failure | `/tmp/v74_p2_logs/stress_long.rc` (`exit=0`) + `stress_long.log`; superseded 124 in `/tmp/v74_p2_exec.tsv` |
| 10 | performance | 6 | **0** | **PASS** — runs, passes | `/tmp/v74_p2_exec.tsv` |
| 11 | benchmarking | 1 | **1** at the declared 3-repeat tier (453 s of a 780 s budget — **not** a timeout); **0** on the 1-repeat smoke | **FAIL on §11.4.50 determinism** — `FAIL benchmarking.determinism the 3 repeat(s) DIVERGED`; the smoke run was `PASS=6 FAIL=0` but n=1 does not satisfy §11.4.50 | `/tmp/v74_p4/bench_heavy.rc` (`rc=1 elapsed=453s`) + `bench_heavy.log`; smoke in `/tmp/v74_p4/bench_entry_smoke2.log` |
| 12 | ui | 2 | **0** | **PASS** — runs, passes | `/tmp/v74_p2_exec.tsv` |
| 13 | ux | 1 | **0** | **PASS** — `ux: PASS=1 FAIL=0 SKIP=2 determinism=IDENTICAL`, driver exited 0 on both runs (`--only ux --skip-live`) | `/tmp/v74_p4/ux_entry.log` |
| 14 | Challenges | **0** | **never executed** | **SKIPPED — zero tests.** No Challenges submodule in this checkout, so nothing to execute | gate row above; recorded disposition in `docs/notes/test-type-coverage.md` row 14 (verified via `.gitmodules`, `git submodule status`, and the `submodules/` listing) |
| 15 | HelixQA | 1 | **0** | **PARTIAL (honest)** — `PASS=6 FAIL=0 SKIP=1`, determinism IDENTICAL; PARTIAL because the Go QA framework itself cannot build here (seven of eight own-org `replace` targets undeclared → one leg SKIP `topology_unsupported`) | `tests/helixqa/test_helixqa.sh`; recorded in `docs/mission/v74/P4_helixqa_gap.md` |

### Count of types with a REAL executed PASS

**12 of 15.**

unit, integration, e2e, security, ddos, scaling, chaos, stress, performance, ui, ux, HelixQA.

Excluded, and why (each is a real measurement, not a missing one):

- **full-automation (14 rows)** — executed and RED: `test_generator_atomic` 15 FAILs, no verdict from the overall
  run because the 1800 s cap cut it off. Excluded because the recorded evidence is a failure.
- **benchmarking (1 row)** — executed and FAILED its own declared criterion at the mandated 3 repeats
  (`benchmarking.determinism`, 453 s inside a 780 s budget). A 1-repeat smoke PASS exists but n=1 is not evidence
  under §11.4.50, so it is not counted as a real PASS.
- **Challenges (0 rows)** — no test exists to execute; see §3.

Note the deliberate divergence from the tool: the tool's `COVERED=13` counts **registered** types (e2e,
full-automation and benchmarking are all "COVERED" there). **Registered** and **passing** are different claims and
this table keeps them apart — 13 registered, 12 passing.

---

## 3. Types with ZERO tests, and their §11.4.3 SKIP reason

**Exactly one type has zero tests: `Challenges` (0 manifest rows).**

- **§11.4.3 SKIP reason: the dependency is genuinely absent from this checkout** — class
  `topology_unsupported`. Recorded evidence: `grep -iE 'challeng|helixqa' .gitmodules` → no match;
  `git submodule status | grep -iE 'challeng|helixqa'` → no match; `ls submodules/` (26 entries) contains no
  `Challenges`. This is an honest SKIP (§11.4.3), never a PASS, and it has a tracked remediation: incorporate
  the `vasic-digital/Challenges` submodule per §11.4.27 then register its banks in the manifest.
- **Do not be misled by the token hit:** the manifest's single `challeng` match is
  `scripts/gates/cm_unchallenged_capability_blocks_release_mutation_test.sh` — the substring matched
  "un**challeng**ed". Real Challenges count is 0, and the gate's own token set excludes it for that reason.

Every other type has at least one manifest row (HelixQA has exactly 1). No second type is at zero.

---

## 4. What is still open (no fix attempted here)

1. **full-automation is RED** — `test_generator_atomic` 15 FAILs (`SIGKILL at after_stage lost files`, `output
   differs from committed HEAD output`, `lock suite: result differs from committed`, …). Needs its own item and
   §11.4.102 investigation; also needs a budget above 1800 s or per-sub-test capping so the run can reach a verdict.
2. **benchmarking is non-deterministic** — 3 repeats diverged at 453 s. §11.4.50 requires identical results;
   the divergence itself is the finding, and the fixed budget was already raised to 780 s so budget is not the cause.
3. **Challenges has zero tests** — submodule not incorporated.

Nothing above was repaired in this task: the task was to produce the table, and the exit codes are reported
exactly as captured.

## 5. Honest boundary

- The exit codes are **reused evidence**, not re-executed here — except the e2e re-run the parent verified
  (`PASS 31 FAIL 0`) and the coverage tool itself, which I ran this session (`EXIT=0`, output quoted verbatim
  above). Every other row cites the file its number came from so it can be re-checked.
- The manifest is a census of declared entry points; the coverage tool asserts **registration**, and this table
  is a **one-sample-per-type** execution census on top of it. Neither is a full 1255-row execution census.
- `ux` and `HelixQA` recorded SKIPs (`SKIP=2`, `SKIP=1`) are honest selection/topology SKIPs, never PASSes; their
  PASS counts above refer only to the legs that really ran.
