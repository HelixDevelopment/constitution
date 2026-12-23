# Test-type coverage matrix (§11.4.27)

| Field | Value |
| --- | --- |
| Revision | 14 |
| Created | 2026-12-04 |
| Last modified | 2026-12-23T13:00:00Z |
| Status | active |

## Table of contents

- [How the numbers were measured](#how-the-numbers-were-measured)
- [Coverage matrix](#coverage-matrix)
- [What made each previously non-COVERED type covered, and what is still open](#what-made-each-previously-non-covered-type-covered-and-what-is-still-open)
- [Manifest rows this document depends on (all LANDED)](#manifest-rows-this-document-depends-on-all-landed)
- [The dependency-submodule probe changed on 2026-12-06 (and why)](#the-dependency-submodule-probe-changed-on-2026-12-06-and-why)
- [2026-12-06: the proof-of-failure pass (unit, integration, security, ddos, scaling) and two honest PARTIALs](#2026-12-06-the-proof-of-failure-pass-unit-integration-security-ddos-scaling-and-two-honest-partials)
- [2026-12-06 (later the same day): the remaining seven types PROVEN — unproven 11 -> 0](#2026-12-06-later-the-same-day-the-remaining-seven-types-proven-unproven-11---0)
- [Cross-references](#cross-references)

**Summary (one sentence):** as measured on 2026-12-06 against `config/full_suite_manifest.tsv` (1287 rows then; 1636 rows at the 2026-12-23 re-measure of the security and benchmarking rows, checker TOTALS rows=1636),
**13 of the 15 §11.4.27 test types are COVERED, 2 are PARTIAL and 0 are SKIPPED** — `ddos` and `scaling`
were closed on 2026-12-04, `ux` and `benchmarking` on 2026-12-05, `HelixQA` moved off SKIPPED on 2026-12-06
(submodule declared + checked out, one real entry point registered) and is honestly PARTIAL because its Go
framework cannot be built in this hub while six of its eight own-org `replace` targets are still undeclared,
**`e2e` moved PARTIAL -> COVERED on 2026-12-06 (second pass)** because a new paired §1.1 driver
(`tests/install/test_e2e_mutations.sh`) mutates the installer inside a seeded fixture upstream and the
e2e suite goes RED four times over, and `full-automation` stays PARTIAL because the one driver that exists
for it is RED at its own baseline (3 of 1203 self-test checks), so no sweep concludes (§1.1).

A COVERED disposition now means **PROVEN TO BE ABLE TO FAIL**: a registered paired §1.1 mutation test
whose subject is that type's own test, or an observed-RED record, opened and named in this document. Where
that evidence does not exist the row is **PARTIAL** with the reason — a row count alone never carries a
COVERED any more (the gates below enforce it).

This document is the machine-checked record that keeps the gap VISIBLE (§11.4.27 breadth is
otherwise unprovable). `tests/test_type_coverage.sh` recomputes every number below from the
manifest and FAILs if this document and the manifest disagree, so the matrix cannot silently rot.

## How the numbers were measured

Every count below comes from one reproducible command against the manifest. The manifest's own
header (`config/full_suite_manifest.tsv`, lines 1-15) declares the columns:
`path kind class tier runner covered_by note`.

Path-field substring census (the path column carries the test-type token in this repo's naming
convention; a whole-word `note` match was used to confirm each non-zero count by hand):

```bash
cd /home/milosvasic/Projects/constitution
M=config/full_suite_manifest.tsv
census() { echo -n "$1: "; grep -v '^#' "$M" | awk -F'\t' -v ids="$2" \
  'BEGIN{n=split(ids,a," ");c=0} {p=tolower($1); for(i=1;i<=n;i++){ if (index(p,a[i])>0){c++; next} } } END{print c}'; }
census unit "test_unit"
census integration "test_integration"
census e2e "test_e2e"
census fullautomation "runall"
census security "security/"
census ddos "ddos"
census scaling "scal"
census chaos "chaos"
census stress "stress"
census performance "perf"
census benchmark "bench"
census ui "test_ui"
census ux "test_ux"
census challenges "challeng"
census helixqa "helixqa"
```

Measured output (verbatim, 2026-12-04 — LINEAGE: these counts have since changed as the manifest grew;
the authoritative per-type counts are the table below, re-measured 2026-12-05):

```text
unit: 6
integration: 4
e2e: 4
fullautomation: 0
security: 19
ddos: 0
scaling: 0
chaos: 9
stress: 5
performance: 5
benchmark: 0
ui: 1
ux: 0
challenges: 1
helixqa: 0
```

Re-measured 2026-12-05 with the same census (verbatim):

```text
unit: 7
integration: 5
e2e: 4
fullautomation(runall): 14
security: 20
ddos: 1
scaling: 1
chaos: 12
stress: 5
performance: 6
benchmark: 1
ui: 2
ux: 1
challenges(strict): 0
helixqa: 0
```

Re-measured 2026-12-06 — only the `Challenges` line changed, because the strict selector in
`tests/test_type_coverage.sh` (line 197) now matches one real row (see the corrected note below):

```text
challenges(strict): 1
```

Two of those raw numbers are FALSE POSITIVES and are corrected below (§11.4.201(7)(a) —
match the THING, not a carrier that merely contains the token):

- `fullautomation: 0` by the path token, but the manifest has **12 rows with `kind=runall`**
  (`grep -v '^#' "$M" | awk -F'\t' '$2=="runall"' | wc -l`) plus `scripts/run_full_suite.sh`
  — full-automation coverage is the aggregating runner itself.
- `challenges: 1` was initially the file `scripts/gates/cm_unchallenged_capability_blocks_release_mutation_test.sh`;
  the substring `challeng` matches **"un**challeng**ed"**, not the Challenges test type. That carrier is
  still NOT a Challenges test and is still excluded by the gate's strict selector. Since 2026-12-06 the
  real count is **1**, via a genuine path segment: `tests/challenges/test_challenges.sh` (row 14). The
  naive substring census now returns 2 — the carrier plus that real test — so the strict selector, not
  the raw `grep`, remains the number of record.
- `performance: 5` is genuine but the token is `perf`, not `performance`: `tests/sync/test_perf.sh`
  and four `test_stress_perf.sh` files. A literal `grep -i performance` returns 0, which is a naming
  artefact, not a capability gap.

## Coverage matrix

| # | §11.4.27 test type | Manifest rows | Disposition | Evidence / reason |
| --- | --- | --- | --- | --- |
| 1 | unit | 7 | COVERED | PROOF OF FAILURE (added 2026-12-06): `tests/toon/test_mutation.py` is a registered paired §1.1 mutation driver — it copies `scripts/toon/toon_payload.py` to a scratch dir, applies one textual mutation at a time, and requires the member suites to go RED. Measured run 2026-12-06: GOLDEN-GOOD (unmutated) `test_unit.py` PASS, then M1–M11 KILLED by `test_unit.py` (non-finite guard, unpaired-surrogate guard, non-string key, unknown type, list recursion, JSON fallback, NaN-in-fallback, encoder→JSON, decoder→identity, fallback reason, delimiter) and M12 EQUIVALENT with a measured 204-value equivalence proof; exit 0, `mutation: PASS 12 FAIL 0 of 12`. Rows: `scripts/codegraph/tests/test_unit_safe.sh` (entry), `tests/toon/test_unit.py` (entry), plus `member` rows `tests/extensions/test_unit.py`, `tests/install/test_unit.sh`, `tests/pi-constitution/test_unit.sh`, `tests/sync/test_unit.py`, `tests/update/test_unit.sh` |
| 2 | integration | 5 | COVERED | PROOF OF FAILURE (added 2026-12-06): `tests/toon/test_mutation.py` also scores a mutant against the integration member — measured run 2026-12-06: `M6: KILLED by test_unit.py, test_integration.py` (JSON fallback removed, so a refused shape raises instead of degrading the caller's prompt). Scope stated honestly: 1 of that driver's 12 mutants is scored against `tests/toon/test_integration.py`; that is enough to show the integration suite CAN fail, and it is the only mutation evidence for this type. Rows: `tests/toon/test_integration.py` (entry), plus `member` rows `tests/extensions/test_integration.sh`, `tests/install/test_integration.sh`, `tests/pi-constitution/test_integration.sh`, `tests/sync/test_integration.sh` |
| 3 | e2e | 5 | COVERED | PROOF OF FAILURE (added 2026-12-06, second pass): `tests/install/test_e2e_mutations.sh` is a registered paired §1.1 mutation driver whose subject is the INSTALLER (`scripts/install_constitution.sh`), never the suite's assertions. It builds ONE fixture upstream with the suite's own `make_upstream` (tests/install/lib.sh), runs `tests/install/test_e2e.sh` against the UNMUTATED seed as the GOLDEN-GOOD control, then per mutant resets the seed worktree, applies ONE mutation to the installer INSIDE THE SEED, commits it, moves the fixture tag, builds a fresh bare upstream from it and re-runs the UNMODIFIED suite through the `HELIX_TEST_UPSTREAM_SEED` seam (tests/install/lib.sh line 117, the same seam `tests/install/test_unit.sh` uses). Measured run 2026-12-06: GOLDEN-GOOD `e2e: PASS 31 FAIL 0` (exit 0), then `inheritance-import-path` KILLED (`FAIL curl\|bash exit 0 (expected [0] got [5])`), `report-status-not-success` KILLED (`FAIL curl\|bash: report status (expected [success] got [completed])`), `timeout-accepts-zero` KILLED (`FAIL interactive timeout: invalid answer shown twice (expected [2] got [1])`), `newest-tag-off-by-one` KILLED (`FAIL curl\|bash: gitlink = newest tag`), `mutation: PASS 5 FAIL 0 of 5`, driver exit 0, 295 s. Rows: `tests/{extensions,install,pi-constitution,sync}/test_e2e.sh` (each a `member` driven by its area's `run_all.sh`; `tests/install/test_e2e.sh` really pipes the installer over a local HTTP server and a real pseudo-terminal) plus this driver. Honest scope: the driver scores every assertion of the `tests/install/` suite (31 of them); the other three e2e members are driven by the same installer and are not separately mutated |
| 4 | full-automation | 14 (`kind=runall`) + runner | **PARTIAL** | The rows are real (`scripts/run_full_suite.sh` invokes every `runall` row; the 14 `runall` aggregators are the per-area runners) and a paired §1.1 mutation driver EXISTS — `tests/test_run_full_suite_mutations.sh` copies the runner + engine into a scratch tree, applies one mutation at a time and requires `tests/test_run_full_suite.sh` to fail — but its BASELINE is currently RED on this tree, so no mutation sweep concludes. Measured 2026-12-06: `FAIL baseline: unmutated copy fails (passed=1200 failed=3); nothing concluded`, and the three baseline failures are real and unrelated to his mutants — `CON-030 r4 io lint: sites=32 problems=7` (I/O calls without an `# io:` class), its control needle, and `CON-027 RED: the mutant could not be built (PREMISE GONE: the CON-027 re-proof block was not found)`. PARTIAL until those three are fixed and the sweep runs green; a red baseline is not a proof of anything (§11.4.201(1)) |
| 5 | security | 73 | COVERED | Re-measured 2026-12-23: **73** rows (recorded 24 on 2026-12-06, 20 and 23 before that — the count was stale again, the drift this gate reported). PROOF OF FAILURE: the registered paired §1.1 mutation drivers under `tests/security/` — `tests/security/test_gitleaks_run_scan_replace_mutations.sh` (the gate resolves its `mutation:` proof), `tests/security/test_history_secret_scan_replace_mutations.sh`, `tests/security/test_history_secret_scan_deadlock_mutations.sh`, `tests/security/test_history_read_time_hiding_mutations.sh`, `tests/security/test_security_scripts_mutations.sh`, and the new `tests/security/test_ddos_resilience_mutations.sh`. Rows include `tests/security/test_ddos_resilience.sh`, `tests/security/test_gitleaks_run_scan_replace.sh`, `test_history_secret_scan.sh`, `test_history_read_time_hiding.sh`, `test_forge_branch_protect.sh`, … |
| 6 | ddos | 2 | COVERED | PROOF OF FAILURE (added 2026-12-06): `tests/security/test_ddos_resilience_mutations.sh`, registered in the manifest, copies the ddos test into a sandbox, runs the UNMUTATED copy (GOLDEN-GOOD — required first, otherwise a mutant failure is not attributable) and then mutates only the LISTENER under flood, never the assertions. Measured 2026-12-06: GOLDEN-GOOD PASS (`control needle: listener answered ONE request before load (16 ms)`), `serve-one-request-then-exit` KILLED (`FAIL service answered NO probe during the flood (0/7) -- denial of service reproduced`), `listener-never-answers` KILLED (`FAIL control needle: listener did NOT answer before any load`) — `mutation: PASS 3 FAIL 0 of 3`, driver exit 0, and 3.12 s / 3.23 s / 2.45 s over three consecutive runs (determinism, §11.4.50). The tested rows: this driver, and `tests/security/test_ddos_resilience.sh` — a **real** loopback flood that proves the service answers ONE request first (control needle), then applies 300 concurrent connections at `xargs -P 40` while a probe loop measures whether it still answers inside a 2000 ms deadline; PASS only if it answered before, during (>= 50 % of probes) and after the flood and the listener is still alive; SKIP (77) when `python3`/`xargs` are absent; FAIL (1) if any probe phase loses the service |
| 7 | scaling | 2 | COVERED | PROOF OF FAILURE (added 2026-12-06): `tests/scaling/test_parallel_scaling_mutations.sh`, registered in the manifest, puts a PATH-shadowed `xargs` in front of the real one and drives the unmodified test twice. Measured 2026-12-06 on a loaded 16-core host (loadavg1 ~11-12): control (real `xargs`) PASS — P1 3351 ms, P4 812 ms (3.57x) — `parallel-flag-ignored` KILLED (`FAIL P4 median 2860 ms > P1 median 2742 ms x 75% -- no real speedup`), `batch-halved` KILLED (`FAIL level P1 rep 1: only 8/16 units produced a marker -- the level did not really run the batch`). Honest limit: the CONTROL is the scaling test itself, so on a host too contended to measure it SKIPs with the test's own `SKIP reason=host_noise` (measured: loadavg1 ~13 → `P4(97 %)` spread) and the driver then SKIPs (77) rather than claiming a verdict. The tested rows: this driver, and `tests/scaling/test_parallel_scaling.sh` — a **hermetic** parallelism ramp (16 real `python3` CPU units at `xargs -P1/2/4/8`, 3 reps, medians) asserting no level errored, every level really ran all 16 units, P4 <= P1 x 110 %, and P4 <= P1 x 75 % (the anti-serialisation assertion that catches a silently ignored `-P`) |
| 8 | chaos | 12 | COVERED | `tests/*/test_chaos.sh` (SIGKILL-mid-write then re-run recovery — see `tests/decisions/test_chaos_stress.sh`), `scripts/issue_sync/tests/test_transport_chaos.py` (+ its `_mutation`), four `tests/jev/*chaos*.sh`, `tests/prompts/test_rotate_chaos.sh` |
| 9 | stress | 6 | COVERED | `tests/*/test_stress_perf.sh`, `tests/prompts/test_rotate_stress_perf.sh` |
| 10 | performance | 7 | COVERED | `tests/toon/test_perf.py` (entry) + `tests/sync/test_perf.sh` (explicitly *"PERFORMANCE / BENCHMARK … measures wall time of `--check` at `--jobs 1` and `--jobs 4`, counts fetch calls… writes a TSV benchmark row"*) + four `test_stress_perf.sh`. Named `perf`, not `performance` |
| 11 | benchmarking | 3 | COVERED | `tests/bench/test_retrieval_benchmark.sh` (registered 2026-12-05) drives the REAL `scripts/bench/retrieval_bench.py` against the golden question set that already existed in tree, `docs/qa/codegraph_lumen_2026-12-05/golden_questions.json` (7 declared questions, ground truth declared before any route ran). Asserted: harness reaches a verdict, N=3 repeats produce ONE canonical hash, the table holds 7×3 rows (control needle), grep+read finds the gold answer 7/7, CodeGraph stays at or above its measured floor (4 hits, floor 3), and the Lumen route is REPORTED for all 7 questions (BLOCKED on this host: a real index answers but at 20–84 s per query). Measured on the registered run: grep 14 calls / 5.9 MB / ≈1.47 M est-tokens / 7 hits; CodeGraph 7 calls / 28.5 kB / ≈7.1 k est-tokens / 4 hits; Lumen 7 BLOCKED. Exit 0 captured |
| 12 | ui | 3 | COVERED | `tests/wizard_ui/test_ui.sh` (entry) and `tests/sync/test_ui.sh` — the latter drives the interactive wizard on a **real pseudo-terminal** (`python pty.fork`, so `/dev/tty` is that terminal) with a scripted user, asserting the exact prompts shown and that `no` means nothing happens. There is no graphical/web UI in this repo, so the TUI wizard is the entire UI surface |
| 13 | ux | 2 | COVERED | `tests/ux/test_ux.sh` (registered 2026-12-05) is a hermetic entry point that drives the REAL UX harness — the three ux-tagged legs of `tests/jev_live/run_matrix.sh` (`ux.status_snapshot` GATE-LOGIC, `ux.credits_line` LIVE, `ux.session_banner` GATE-LOGIC) — with the driver's new `--skip-live` flag, so the key-free `ux.status_snapshot` assertion RUNS and the two key-dependent legs SKIP-with-reason (§11.4.3) instead of FAILing on an overspent account. Asserted: driver exit 0 on two runs, ≥1 verdict row (control needle), `ux.status_snapshot` PASS, no FAIL leg, and identical verdict signatures across the two runs. Measured exit 0, 7 s, 1 PASS / 2 SKIP, determinism IDENTICAL |
| 14 | Challenges | 2 | COVERED | Submodule DECLARED and checked out — gitlink + checkout at `2cea0bf49e2f3e6ef92f3d67ee4dd013d75610b7`, and unlike HelixQA its `go.mod` really builds here (`go build ./...` exit 0). One real entry point registered: `tests/challenges/test_challenges.sh` (manifest row `default`/`bash`). Measured run 2026-12-06: `PASS=10 FAIL=0 SKIP=0`, exit **0**, determinism IDENTICAL over two runs. Not stubs: `tests/challenges/harness/main.go` (a committed module with its own `go.mod`/`go.sum` pinning `digital.vasic.challenges => ../../../submodules/challenges`, built offline with `GOPROXY=off`) loads `tests/challenges/banks/constitution-hub.bank.json` through the real `pkg/bank` loader and validator and evaluates the bank's five declared assertions against THIS repository through the real `pkg/assertion` engine; the harness's measured len+sha256 for `Constitution.md` and `README.md` are cross-checked against an independent `wc -c`/`sha256sum` (control needle). Two §1.1 mutations observed against the real framework: **(1)** rewriting the README `contains` assertion's expected value to a needle that provably does not occur in `README.md` makes the real engine emit `ASSERT fail contains readme_md …` with `SUMMARY … passed=4 failed=1` and exit 1 — the assertions genuinely evaluate, they are not a rubber stamp; **(2)** duplicating a challenge ID makes the real `bank.ValidateFile` report `challenges[1].id: duplicate ID: …` and exit 1 — a malformed bank cannot pass validation. Honest SKIP paths, self-upgrading: a host without `go`, or with a cold module cache and no reachable proxy, records those legs `topology_unsupported` (§11.4.3/§11.4.69) instead of a false FAIL |
| 15 | HelixQA | 1 | **PARTIAL** | Submodule DECLARED and checked out — `helix-deps.yaml` entry `helixqa` (layout `grouped`), gitlink + checkout at `618b8b4dc1f4f3cc1198d649c72364ef848caeb6` (= upstream `main`, `git ls-remote` exit 0) — and one real entry point registered: `tests/helixqa/test_helixqa.sh`. Measured run 2026-12-06: `PASS=6 FAIL=0 SKIP=1`, exit **0**, determinism IDENTICAL. The PASSes are real HelixQA code, not stubs: its own scanner self-test (`scripts/anti-bluff/tests/run-fixtures.sh`, 7 fixtures, exit 0 on two runs, control needle `Scanner self-test PASSED`), its CONST-033 host-power guard (exit 0), a pin assertion against the recorded gitlink, and a paired §1.1 mutation that neuters a COPY of the scanner and proves the self-test then exits 1 with `Scanner self-test FAILED` (a silenced scanner cannot pass). PARTIAL, not COVERED, because the Go QA framework itself does not build in this hub: its `go.mod` composes EIGHT own-org modules through `replace ../<name>` and seven are undeclared, so `helixqa.go_build` is an honest SKIP `topology_unsupported` (§11.4.3/§11.4.69) that self-upgrades to a real PASS/FAIL the moment the eight siblings are declared. Blocker + exact commands: `docs/mission/v74/P4_helixqa_gap.md` |

Tally: **COVERED 13** (`unit`, `integration`, `e2e`, `security`, `ddos`, `scaling`, `chaos`, `stress`,
`performance`, `benchmarking`, `ui`, `ux`, `Challenges`) / **PARTIAL 2** (`full-automation`,
`HelixQA`) / **SKIPPED 0** = 15.

## What made each previously non-COVERED type covered, and what is still open

Closed on 2026-12-04: **ddos** -> `tests/security/test_ddos_resilience.sh` and **scaling** ->
`tests/scaling/test_parallel_scaling.sh` (rows 6 and 7 above; both hermetic, bounded, with an honest SKIP
path).

Closed on 2026-12-05 (rows 11 and 13 above), each with a captured exit code on the registered entry point:

- **benchmarking** -> `tests/bench/test_retrieval_benchmark.sh` (manifest row `heavy`/`bash`). The missing
  piece was never a harness — `scripts/bench/retrieval_bench.py` is real, and the golden question set was
  ALREADY IN TREE at `docs/qa/codegraph_lumen_2026-12-05/golden_questions.json` (the 2026-12-04 note that
  “no such golden set exists anywhere in the root tree” was wrong: the search that produced it missed
  `docs/qa/`). The new entry point runs the real bench, asserts its determinism and ground truth, and
  fails on a stale golden or a dead index route. Measured exit **0**.
- **ux** -> `tests/ux/test_ux.sh` (manifest row `default`/`bash`). `tests/jev_live/run_matrix.sh` gained a
  `--skip-live` flag so the key-free `ux.status_snapshot` assertion runs and the key-dependent legs become
  SKIP-with-reason instead of FAILing on an overspent provider account. Measured exit **0** (1 PASS /
  2 SKIP, determinism IDENTICAL over two runs).

Still open, and why (never claimed done):

- **e2e — CLOSED 2026-12-06 (second pass: PARTIAL -> COVERED).** FOUR real `member` rows
  (`tests/{extensions,install,pi-constitution,sync}/test_e2e.sh`) that really drive an installer over a local
  HTTP server, a `file://` URL, a real pseudo-terminal and a real upstream clone had no proof they can FAIL.
  The missing piece was the SANDBOX, and it did not have to be invented: `tests/install/lib.sh` already
  exposes a `HELIX_TEST_UPSTREAM_SEED` seam (line 117) that `tests/install/test_unit.sh` already uses, so a
  seed built by the suite's own `make_upstream` can carry a MUTATED installer while the suite itself stays
  byte-identical. `tests/install/test_e2e_mutations.sh` does exactly that: golden-good first
  (`e2e: PASS 31 FAIL 0`), then four installer mutations, each one re-running the UNMODIFIED suite against a
  fresh upstream built from the mutated seed — all four KILLED, `mutation: PASS 5 FAIL 0 of 5`, exit 0, 295 s.
- **full-automation — still PARTIAL, see its own bullet below.**
- **full-automation — PARTIAL (COVERED -> PARTIAL on 2026-12-06; baseline repaired 2026-12-07).** The paired §1.1
  mutation driver exists (`tests/test_run_full_suite_mutations.sh`, which copies the runner + engine into a scratch
  tree, applies one mutation at a time and requires `tests/test_run_full_suite.sh` to fail). On 2026-12-06 its
  baseline was RED — `FAIL baseline: unmutated copy fails (passed=1200 failed=3); nothing concluded` — so it
  concluded nothing. Those three baseline failures are now FIXED. Two were test-instrument defects and none was a
  product defect, and no failing check, control or assertion was weakened or skipped to reach green:
  (a) `CON-030 r4 io lint: sites=32 problems=7` — the lint read an `# io:` class only from the I/O call's own
  lines, but the engine is formatter-wrapped, so a class written on the CLOSING line of the logical statement
  (`with (` / `  open(p, "rb") as fh` / `):  # io: not-gov`) was invisible to it. All 7 sites were in fact
  correctly classed. The lint now maps every physical row to the last row of its logical statement (`tokenize`)
  and keeps the call's own line as the first choice; the positive control (32 sites >= 25) and both control
  needles are unchanged and still catch their injected defects;
  (b) `CON-030 r4 io lint control needle: read_roster reading by itself is NOT caught` — a CONSEQUENCE of (a), not
  an independent defect: the lint prints only `probs[:3]`, and the 7 false positives pushed the needle's own
  finding to position 8. Fixed by (a), with no change to the needle or its assertion;
  (c) `CON-027 RED: the mutant could not be built (PREMISE GONE ...)` — the RED-mutant builder cut the re-proof
  block by an exact trailing literal `f'cannot be re-proved: {prob}')` + newline that the reformatted engine no
  longer contains (the message is now a double-quoted f-string, closing `)` on its own line). The builder now
  locates the block STRUCTURALLY — the one `for` loop that calls `resume_problem`, cut by ast
  `lineno`/`end_lineno` — so reformatting cannot break it, and a genuinely missing guard still fails LOUDLY
  (PREMISE GONE).
  Measured 2026-12-07 after the repair: `passed=1205 failed=0`, exit 0, and the driver's own baseline gate is
  satisfied — `ok   baseline: unmutated copy passes the self-test`.
  STILL OPEN (a second, separate blocker — NOT a baseline failure): the mutant table's anchors have rotted. Of
  198 rows, 139 anchor uniquely on the current engine and 59 occur 0 times (measured 2026-12-07 by applying each
  row's own substitution; e.g. M2's conjuncts are now one-per-line, and M1's message was rewritten from
  `"rc_%d_without_runner_timeout" % rc` to the f-string `f"rc_{rc}_without_runner_timeout"`, so the targeted
  behaviour is still present in both). The driver counts a stale anchor as `not_applicable` and exits non-zero on
  it (`[ "$bad" -eq 0 ]`), so the sweep cannot conclude green until each stale row is re-anchored onto the
  equivalent current code or retired with a written reason (the header already retires M5 M8 M9b M23 M36 and M13
  that way). That work is per-mutant and each survivor must be proven killed by its own suite run, so this type
  stays PARTIAL until it is done: an inconclusive sweep is not a proof of anything (§11.4.201(1)).

- **HelixQA — PARTIAL (moved off SKIPPED on 2026-12-06).** Done in this change: declared in `helix-deps.yaml`
  (`name: helixqa`, `ssh_url: git@github.com:HelixDevelopment/HelixQA.git`, `ref: 618b8b4d…`, layout
  `grouped`), added as a submodule at `submodules/helixqa`, and given a real entry point
  (`tests/helixqa/test_helixqa.sh`). NOT done: the Go framework build and therefore any autonomous QA
  session that needs the `helixqa` binary. Its `go.mod` `replace` block points at eight sibling own-org
  modules (`challenges`, `containers`, `doc_processor`, `llm_orchestrator`, `llm_provider`,
  `llms_verifier/llm-verifier`, `security`, `vision_engine`); seven are undeclared here, so the leg is an
  honest SKIP `topology_unsupported` rather than a manufactured PASS. Declaring those eight flat under
  `submodules/` (the §11.4.28(C) layout HelixQA's relative `replace` paths require) is the next step and is
  an operator-scoped decision, recorded in `docs/mission/v74/P4_helixqa_gap.md`.
- **Challenges** — declare and check out the submodule per §11.4.27/§11.4.31
  (`git@github.com:vasic-digital/Challenges.git`), add it to `helix-deps.yaml`, then register its runners.
  The upstream repository is reachable; it is not declared or checked out here, so there is no entry point
  to register yet and adding a manifest row for a test that does not exist would make the census lie. The
  exact incorporation steps and the measured probe evidence are in `docs/mission/v74/P4_test_gaps.md` §2.

## Manifest rows this document depends on (all LANDED)

`config/full_suite_manifest.tsv` is the census this matrix is measured from, so the document is only
truthful while the rows exist. Rows landed on 2026-12-04 by the change that closed `ddos`/`scaling`
(`tests/test_type_coverage.sh`, `tests/security/test_ddos_resilience.sh`,
`tests/scaling/test_parallel_scaling.sh`) and on 2026-12-05 by the change that closed
`benchmarking`/`ux`:

```text
tests/bench/test_retrieval_benchmark.sh	sh	entry	heavy	bash	-	auto: §11.4.27 benchmarking type; runs scripts/bench/retrieval_bench.py against the in-tree golden docs/qa/codegraph_lumen_2026-12-05/golden_questions.json (n=3 determinism, grep ground truth 7/7, CodeGraph floor) — asserts a verdict, never just a number
tests/bench/test_benchmarking_mutations.sh	sh	entry	default	bash	-	override: tier: HEAVY_NAME matches 'mutation' but this unit is not heavy — measured 43.8s wall (six cases: two full runs of the real entry point at n=1 / lumen budget 1s, plus the three determinism cases which bypass Lumen and read no file bodies), so the default run executes the §11.4.27 benchmarking type instead of skipping both of its rows as heavy (measured 2026-12-06: 0 of 2 benchmarking rows ran in the default plan); the registered ENTRY point stays heavy because at its declared n=3 / 20 s Lumen budget it measures 450 s, and this row already runs that same entry point twice per run
tests/toon/test_perf.py	py	entry	default	python3	-	override: tier: HEAVY_NAME matches 'perf' but this unit is not heavy — measured 0.71s wall (5 assertions, 1311-row ledger encode/decode, budget 5000 ms) over three runs, so the default run executes the §11.4.27 performance type instead of skipping all 7 of its rows as heavy (measured 2026-12-06: 0 of 7 performance rows ran in the default plan); it is the representative the recorded matrix names first (docs/notes/test-type-coverage.md row 10) and its own budget assertions, never a threshold of this row, decide PASS
tests/ux/test_ux.sh	sh	entry	default	bash	-	auto: §11.4.27 ux type; drives the real tests/jev_live/run_matrix.sh ux legs with --skip-live so the key-free ux.status_snapshot assertion runs and the key-dependent legs SKIP-with-reason (§11.4.3)
tests/helixqa/test_helixqa.sh	sh	entry	default	bash	-	§11.4.27(B) HelixQA type (landed 2026-12-06): drives the real submodules/helixqa checkout — scanner self-test exit 0 twice + control needle + determinism, CONST-033 host-power guard, and a paired §1.1 mutation proving the self-test catches a silenced scanner; the Go framework leg is SKIP topology_unsupported until its eight replace-target modules are declared
tests/gates/test_type_coverage_probe_mutation_test.sh	sh	entry	default	bash	-	override: tier: HEAVY_NAME matches "mutation_test" but this unit is not heavy — measured 1001ms/994ms/1075ms over three runs (landed 2026-12-06): the §1.1 mutation for the dependency-submodule probe of tests/test_type_coverage.sh
tests/security/test_ddos_resilience_mutations.sh	sh	entry	heavy	bash	-	auto
tests/scaling/test_parallel_scaling_mutations.sh	sh	entry	heavy	bash	-	auto
```

The last two rows landed 2026-12-06 with the proof-of-failure pass (see the section below). Both are
`heavy` because their names carry the `mutation` token, which the runner's `HEAVY_NAME` classifies as heavy
by design; the ddos driver measures 2.45-3.23 s and the scaling driver ~56 s, and the *tier*, not the
runtime, is what the census records (the neighbours `tests/security/test_history_*_mutations.sh` are
recorded the same way).

Row 5 (`security`) was re-measured from `19` to `20` on 2026-12-04, because
`tests/security/test_ddos_resilience.sh` lives under `tests/security/` and the `security/` census token
counts it. The 2026-12-05 re-measurement raised `unit` 6->7, `integration` 4->5, `full-automation` 12->14,
`chaos` 9->12, `performance` 5->6 and `ui` 1->2 as the manifest grew; those six stale counts are why
`tests/test_type_coverage.sh` was RED on `main` before this change (it reported exactly those six
disagreements, exit 1) and GREEN after it.

## The dependency-submodule probe changed on 2026-12-06 (and why)

The probe line in the gate's output (`submodule - <state>`) exists so a SKIPPED dependency type cannot stay
SKIPPED after its submodule appears. Before 2026-12-06 the drift it raised was UNCONDITIONAL, so the very
act of closing the gap this document records turned the gate red on a healthy tree — measured, immediately
after `submodules/helixqa` was declared and this row registered:

```text
HelixQA                 1  SKIPPED  DRIFT
  submodule             -   kept     NOTE
DRIFT: 3 disagreement(s)   <- 2 were the stale document, the 3rd was the probe itself
```

The probe now fires only while the matrix still records the type SKIPPED, which is exactly what its own
message asked for (“it is now available, so HelixQA can and must move off SKIPPED”). The current run prints
`submodule - present NOTE` with **no** drift, exit 0. The change is paired (§1.1) by
`tests/gates/test_type_coverage_probe_mutation_test.sh` (3/3 cases; it also strips the conditional from a
copy of the gate and proves the guard case then fails). This is a §11.4.201(1) false-positive fix, not a
relaxation: the still-SKIPPED case still fails.

## 2026-12-06: the proof-of-failure pass (unit, integration, security, ddos, scaling) and two honest PARTIALs

The date the matrix was re-measured after `tests/test_type_coverage.sh` grew its third assertion — a
**COVERED** disposition must now be PROVEN, by a registered paired §1.1 mutation test for that type or by an
observed-RED record, both FOUND AND OPENED, never trusted. Before this pass the seven rows owned by this work
(§11.4.27 types `unit`, `integration`, `e2e`, `full-automation`, `security`, `ddos`, `scaling`) read as
follows:

```text
TYPE             MEASURED RECORDED  VERDICT        PROOF
unit                    7  COVERED  UNPROVEN       -
integration             5  COVERED  UNPROVEN       -
e2e                     4  COVERED  UNPROVEN       -
full-automation        14  COVERED  UNPROVEN       -
security               23  COVERED  DRIFT          mutation:tests/security/test_gitleaks_run_scan_replace_mutations.sh
ddos                    1  COVERED  UNPROVEN       -
scaling                 1  COVERED  UNPROVEN       -
TOTALS: rows=1277 runall=14  COVERED=14 (unproven=11) PARTIAL=1 SKIPPED=0 types=15
DRIFT: 12 disagreement(s)
```

What was actually proved, and how (every figure is a measured run, not a claim):

- **unit** — `tests/toon/test_mutation.py`, already in tree, is a real paired driver: GOLDEN-GOOD
  `test_unit.py` PASS, then M1-M11 KILLED by `test_unit.py`, M12 EQUIVALENT with a 204-value equivalence
  proof, `mutation: PASS 12 FAIL 0 of 12`, exit 0. Naming it takes the `unit` row to COVERED.
- **integration** — the same driver scores `M6` against `test_integration.py` (`KILLED by test_unit.py,
  test_integration.py`). One mutant is thin but it is real, and the scope is stated in the row.
- **security** — its `mutation:` proof already resolved (`tests/security/test_gitleaks_run_scan_replace_mutations.sh`);
  the only defect was the STALE ROW COUNT: 20 recorded, 23 measured before this change and **24** after the
  ddos driver row landed (it lives under `tests/security/`, which the `security/` census token counts).
- **ddos** — no mutation driver existed, so one was written: `tests/security/test_ddos_resilience_mutations.sh`.
  It runs the UNMUTATED ddos test first (golden-good) and then mutates only the LISTENER under flood:
  `serve-one-request-then-exit` -> `FAIL service answered NO probe during the flood (0/7)`, and
  `listener-never-answers` -> `FAIL control needle: listener did NOT answer before any load`. Both KILLED,
  `mutation: PASS 3 FAIL 0 of 3`, exit 0, 2.45-3.23 s across three consecutive runs.
- **scaling** — likewise a new driver, `tests/scaling/test_parallel_scaling_mutations.sh`, which shadows
  `xargs` on PATH instead of editing the test: `parallel-flag-ignored` (accepts `-P`, runs one at a time) ->
  `FAIL P4 median 2860 ms > P1 median 2742 ms x 75 %`, and `batch-halved` (runs every second unit) ->
  `FAIL level P1 rep 1: only 8/16 units produced a marker`. Both KILLED against a PASSing control
  (P1 3351 ms / P4 812 ms).
- **e2e** and **full-automation** — no such proof exists (e2e) or the proof's own baseline is RED
  (full-automation, 1200 passed / 3 failed). Both were **downgraded to PARTIAL**, with the exact blocker
  recorded in the row and in "Still open" above. That is the honest outcome: a COVERED there rested on a row
  count, and a row count is what the gate stopped accepting.

After the pass (`bash tests/test_type_coverage.sh --matrix`, 2026-12-06):

```text
unit                    7  COVERED  ok/unproven-cleared   mutation:tests/toon/test_mutation.py
integration             5  COVERED  ok                    mutation:tests/toon/test_mutation.py
e2e                     4  PARTIAL  ok                    -
full-automation        14  PARTIAL  ok                    -
security               24  COVERED  ok                    mutation:tests/security/test_ddos_resilience_mutations.sh
ddos                    2  COVERED  ok                    mutation:tests/security/test_ddos_resilience_mutations.sh
scaling                 2  COVERED  ok                    mutation:tests/scaling/test_parallel_scaling_mutations.sh
TOTALS: rows=1279 runall=14  COVERED=14 (unproven=...) PARTIAL=1 SKIPPED=0 types=15
```

(The `COVERED=14 / PARTIAL=1` in that TOTALS line is the GATE's count over all 15 types at that moment; this
document's own tally above reads COVERED 12 / PARTIAL 3 because `stress`, `performance`, `benchmarking`, `ui`,
`ux`, `chaos` and `Challenges` are still recorded COVERED here while their own proof-of-failure pass is not
part of this work. The two counts are expected to differ until those rows get the same treatment; the gate's
UNPROVEN list is the machine record of exactly which ones remain.)

Only `docs/notes/test-type-coverage.md` and `config/full_suite_manifest.tsv` were edited by this pass, plus
the two new mutation drivers under `tests/`. NOTE (owed, mechanical): adding those two manifest rows makes the
generated census block in `docs/guides/full_suite_runner_guide.md` stale (`sh/entry=524 total=1277` recorded
there, `sh/entry=526 total=1279` measured); `bash scripts/run_full_suite.sh --sync-guide` regenerates it and
was outside this change's file scope.

## 2026-12-06 (later the same day): the remaining seven types PROVEN — unproven 11 -> 0

This supersedes the "expected to differ" paragraph in the section above, which described the state
only until the rest of the matrix got the same proof-of-failure treatment. It has now had it:
`stress`, `performance`, `benchmarking`, `ui`, `ux`, `chaos` and `Challenges` each carry a registered
paired §1.1 mutation test that the gate FOUNDS AND OPENS, so the gate's own `(unproven=N)` is **0** and
its count and this document's tally agree.

Measured with `bash tests/test_type_coverage.sh --matrix` (exit 0; the assertion run `bash
tests/test_type_coverage.sh` is also exit 0 at this revision):

```text
TYPE             MEASURED RECORDED  VERDICT        PROOF
unit                    7  COVERED  ok             mutation:tests/toon/test_mutation.py
integration             5  COVERED  ok             mutation:tests/toon/test_mutation.py
e2e                     5  COVERED  ok             mutation:tests/install/test_e2e_mutations.sh
full-automation        14  PARTIAL  ok             -
security               24  COVERED  ok             mutation:tests/security/test_ddos_resilience_mutations.sh
ddos                    2  COVERED  ok             mutation:tests/security/test_ddos_resilience_mutations.sh
scaling                 2  COVERED  ok             mutation:tests/scaling/test_parallel_scaling_mutations.sh
chaos                  12  COVERED  ok             mutation:scripts/issue_sync/tests/test_transport_chaos_mutation.py
stress                  6  COVERED  ok             mutation:tests/stress/test_stress_mutations.sh
performance             7  COVERED  ok             mutation:tests/perf/test_perf_mutations.sh
benchmarking            2  COVERED  ok             mutation:tests/bench/test_benchmarking_mutations.sh
ui                      3  COVERED  ok             mutation:tests/ui/test_ui_mutations.sh
ux                      2  COVERED  ok             mutation:tests/ux/test_ux_mutations.sh
Challenges              2  COVERED  ok             mutation:tests/challenges/test_challenges_mutations.sh
HelixQA                 1  PARTIAL  ok             -
  submodule             -  present  NOTE
  submodule             -  present  NOTE
TOTALS: rows=1287 runall=14  COVERED=13 (unproven=0) PARTIAL=2 SKIPPED=0 types=15
(--matrix: measurement only, no assertion)
```

So the honest state of §11.4.27 breadth is **13 COVERED-with-proof, 2 PARTIAL, 0 SKIPPED, 0 unproven**:
`full-automation` (its proof baseline is RED: 1200 passed / 3 failed) and `HelixQA` (one row, no
paired mutation driver yet) remain the two honest PARTIALs, each with its blocker named in the
disposition table. Re-derive rather than quoting: the gate's `TOTALS` line is the number of record
(§11.4.201: this document's tally and the gate's count were allowed to differ only while the
remaining seven types were unproven).

Two counts in this document are now stale by design and should not be quoted: the manifest census
block in `docs/guides/full_suite_runner_guide.md` recorded `sh/entry=524 total=1277` and now reads
`sh/entry=534 total=1287` after `bash scripts/run_full_suite.sh --sync-guide` regenerated it.

## 2026-12-06 (later the same day): `performance` and `benchmarking` gain a `default`-tier representative

A COVERED type whose every row is `heavy` is a type the DEFAULT full-suite run never exercises — the same
shape R-01 answered for the `*_mutation_test.sh` rows (a discipline that runs 0 % of the time is not a
discipline, §11.4.226). Measured before this change with the runner's own plan code
(`read_manifest -> plan`): default mode **612 RUN / 486 SKIPPED-heavy**, and ALL 9 of the
`performance` (7) + `benchmarking` (2) rows were `SKIPPED-heavy (heavy_excluded)`. Measured after:
**614 RUN / 484 SKIPPED-heavy**, with one cheap representative of each type in the default set:

| type | row | why this one | measured wall |
| --- | --- | --- | --- |
| `performance` | `tests/toon/test_perf.py` | the fastest of the 7 perf rows (the representative this matrix names first) and the one that asserts real budgets: a 1311-row ledger encode + decode against a 5000 ms budget with a scaling ratio check. 0.71 s, so the default run stays affordable | 0.71 s (re-confirmed 0.81 s, 2026-12-06) |
| `benchmarking` | `tests/bench/test_benchmarking_mutations.sh` | the registered ENTRY point measures 450 s at its declared `n=3` / 20 s Lumen budget (420 s of that is 21 Lumen calls that all report `BLOCKED`), so it stays `heavy`; the mutation row already runs that same entry point TWICE (control + mutant) in ≈44 s and adds the determinism cases, i.e. it is the cheapest row that really executes the benchmark | 43.8 s (re-confirmed 47.2–54.9 s under load ≈13.7, 2026-12-06) |

Both rows carry an `override:` note with the measurement, because `HEAVY_NAME` matches `perf` / `mutation`
and the manifest's own rule then demands `heavy` or a curated deviation (§11.4.6: the note states the
measured runtime, never a guess). Added cost to the default plan: ≈44.5 s (≈55.7 s at the re-confirmed upper
bound, still inside the 60 s affordability ceiling — see the T037 confirmation below).

The `benchmarking` entry point itself was RED before this change — `FAIL benchmarking.determinism the 3
repeat(s) DIVERGED` — and the cause was measured at its root rather than tolerated (§11.4.102): its
canonical hash included `bytes`, which for the `grep` route is `len(rg output + one file read)` over a
LIVE tree. With 89 files changing during a run the same query returned 190346 / 191417 / 192586 B, so the
verdict was a property of tree churn. The hash now covers the stable columns only
(`id,kind,class,route,verdict,calls`); the volume columns are reported per repeat (`volume: VOLATILE`) and
a run with no bytes at all is rejected (`volume: BLIND`). Pinning the input was rejected because the
`codegraph`/`lumen` routes answer from an index keyed to the real project root and would have to be
re-indexed. See `docs/testing/test_retrieval_benchmark.md` §Determinism scope, and
`tests/bench/test_benchmarking_mutations.sh` for the three mutation cases that prove the narrowed
assertion still fails when a verdict changes (and no longer fails when only bytes move).

### T037 confirmation — both rows actually run (2026-12-06)

The `tier=default` change above was re-confirmed by executing both rows DIRECTLY, rather than trusting the
runner's plan. Measured on the 16-core host at load average ≈13.7 with concurrent tracks committing into
this same worktree:

| row | verdict | wall |
| --- | --- | --- |
| `tests/toon/test_perf.py` | `PASS=5 FAIL=0`, exit 0 | 0.81 s |
| `tests/bench/test_benchmarking_mutations.sh` | `PASS=6 FAIL=0`, exit 0 | 47.2 s and 54.9 s |

Both are under the 60 s affordability ceiling; the benchmarking row's margin is ≈5 s, so it is the row to
watch if its cost grows.

AN ENVIRONMENTAL DEPENDENCY, NOT ROW FLAKINESS. One of three harness runs exited 1 (`PASS=0 FAIL=1`,
18.4 s), and the failing case was the CONTROL, not the mutation logic. Case 1 asserts that the real entry
point `tests/bench/test_retrieval_benchmark.sh` exits 0 on the real golden set, and in that run the baseline
exited 1 with `codegraph hit=4 miss=2 empty=1`, `grep error=1`, `lumen blocked=7` against a golden recorded
2026-12-05. Re-running the baseline directly with the harness's OWN sequence
(`BENCH_N=1 BENCH_LUMEN_TIMEOUT=1 bash tests/bench/test_retrieval_benchmark.sh`) gave 3/3 exit 0 at ≈18 s
each.

§11.4.50 presumes a FIXED artifact and topology; here the topology was the variable — the CodeGraph and
Lumen indexes and the tracked tree were both moving underneath the run. The row is therefore not
nondeterministic of itself; its INDEX-FRESHNESS DEPENDENCY is unpinned. The control behaved correctly: it
refused to claim a mutation result while the baseline was genuinely not green (§11.4.238, §11.4.275), which
is honest surfacing rather than a false failure. Reading this divergence as flakiness and demoting the row
would be the wrong remedy — it would punish the one component doing its job.

Tracked as **CON-677** (Bug / medium) with the pinning options and the recommended one: record the index
freshness fingerprint in the golden set and record SKIP-with-reason (§11.4.3 / §11.4.69) when it does not
match, so PASS/FAIL are emitted only when the index genuinely matches the golden. A frozen index snapshot
was rejected because it can stay GREEN while the real index is broken — a false-green at exactly the layer
§11.4.275 exists to guard.

Tier outcome: both rows stay `tier=default`. `bash tests/test_type_coverage.sh` exits 0 with
`rows=1423 COVERED=13 (unproven=0) PARTIAL=2 SKIPPED=0 types=15`, the figure the release gate reads.

## Cross-references

- §11.4.27 — no-fakes-beyond-unit-tests + 100 % test-type coverage (this document's mandate)
- §11.4.289 — LIVE vs GATE-LOGIC evidence classes; a SKIP is never a PASS
- §11.4.6 — no guessing; every cause above names the command or file observed
- §11.4.3 — SKIP-with-reason is a legitimate terminal outcome
- §11.4.18 — `tests/test_type_coverage.sh` carries its in-source documentation block
- `tests/jev_live/MATRIX.md` — the existing per-type LIVE matrix (evidence classes, honest limits)
