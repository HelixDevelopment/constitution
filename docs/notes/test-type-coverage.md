# Test-type coverage matrix (§11.4.27)

**Revision:** 6
**Last modified:** 2026-12-06T17:00:30Z

**Summary (one sentence):** as measured on 2026-12-06 against `config/full_suite_manifest.tsv` (1255 rows),
**13 of the 15 §11.4.27 test types are COVERED, 1 is PARTIAL and 1 is SKIPPED** with a recorded reason —
`ddos` and `scaling` were closed on 2026-12-04, `ux` and `benchmarking` on 2026-12-05, **HelixQA moved off
SKIPPED on 2026-12-06** (submodule declared + checked out at `618b8b4`, one real entry point registered)
and is honestly PARTIAL because its Go framework cannot be built in this hub while its eight own-org
`replace` targets are undeclared, leaving only `Challenges` SKIPPED.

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
| 1 | unit | 7 | COVERED | `scripts/codegraph/tests/test_unit_safe.sh` (entry), `tests/toon/test_unit.py` (entry), plus `member` rows `tests/extensions/test_unit.py`, `tests/install/test_unit.sh`, `tests/pi-constitution/test_unit.sh`, `tests/sync/test_unit.py`, `tests/update/test_unit.sh` |
| 2 | integration | 5 | COVERED | `tests/toon/test_integration.py` (entry), plus `member` rows `tests/extensions/test_integration.sh`, `tests/install/test_integration.sh`, `tests/pi-constitution/test_integration.sh`, `tests/sync/test_integration.sh` |
| 3 | e2e | 4 | COVERED | `tests/*/test_e2e.sh` |
| 4 | full-automation | 14 (`kind=runall`) + runner | COVERED | `scripts/run_full_suite.sh` invokes every `runall` row; the manifest itself is the machine census of the whole suite. The 14 `runall` rows are the per-area aggregators (`tests/{decisions,extensions,install,layout,pi-constitution,prompts,sync,toon,update}/run_all.sh`, `tests/wizard_ui`, …); `tests/layout/run_all.sh` alone drives 19 suites — see `docs/mission/v74/P4_test_gaps.md` §4 for its measured wall time (it is long, not hung) |
| 5 | security | 20 | COVERED | `tests/security/test_ddos_resilience.sh`, `tests/security/test_gitleaks_run_scan_replace.sh`, `test_history_secret_scan.sh`, `test_history_read_time_hiding.sh`, `test_forge_branch_protect.sh`, … (each with a `_mutations` sibling) |
| 6 | ddos | 1 | COVERED | `tests/security/test_ddos_resilience.sh` — a **real** loopback flood. It starts a real `python3` threading HTTP listener on an ephemeral `127.0.0.1` port, proves it answers ONE request first (the control needle, §11.4.201(7)(b) — without it "it stayed up" proves nothing), then applies 300 concurrent connections at `xargs -P 40` while a separate probe loop measures whether it still answers inside a 2000 ms deadline. PASS only if it answered before, during (>= 50 % of probes) and after the flood, and the listener process is still alive; SKIP (77) when `python3`/`xargs` are absent; FAIL (1) if any probe phase loses the service. Bounded (~3 s wall), trapped cleanup, no network egress. Measured 2026-12-04: control needle 19 ms; 9–11 during-flood probes taken, 100 % answered, slowest 798 ms; after-flood 20 ms; 300 flood connections, all children exit 0. |
| 7 | scaling | 1 | COVERED | `tests/scaling/test_parallel_scaling.sh` — a **hermetic** parallelism ramp with no network and no gateway: the SAME 16 real CPU-work units (`python3`) run at `xargs -P1/2/4/8`, 3 repetitions per level, median taken on a monotonic `date +%s%N` clock. It asserts (a) no level errored and every level really executed all 16 units, (b) P4 <= P1 x 110 % (non-regression) and (c) P4 <= P1 x 75 %, i.e. a >= 1.33x speedup — assertion (c) exists because a runner that silently IGNORES the parallel flag runs serially at every level, scores P4 == P1 (ratio 1.00) and would **pass** (b); it cannot pass (c) (measured: forcing `-P 1` gives ratio 1.06 and FAILs, exit 1). SKIP (77) on a uniprocessor, absent tooling, or loadavg1 > 2 x nproc. Bounded (~25 s here), trapped cleanup. Measured 2026-12-04 at load ~15–16.7 on 16 cores: P1 3199–3762 ms, P2 1690–2189 ms, P4 1073–1150 ms (2.98–3.27x), P8 783–1071 ms. |
| 8 | chaos | 12 | COVERED | `tests/*/test_chaos.sh` (SIGKILL-mid-write then re-run recovery — see `tests/decisions/test_chaos_stress.sh`), `scripts/issue_sync/tests/test_transport_chaos.py` (+ its `_mutation`), four `tests/jev/*chaos*.sh`, `tests/prompts/test_rotate_chaos.sh` |
| 9 | stress | 5 | COVERED | `tests/*/test_stress_perf.sh`, `tests/prompts/test_rotate_stress_perf.sh` |
| 10 | performance | 6 | COVERED | `tests/toon/test_perf.py` (entry) + `tests/sync/test_perf.sh` (explicitly *"PERFORMANCE / BENCHMARK … measures wall time of `--check` at `--jobs 1` and `--jobs 4`, counts fetch calls… writes a TSV benchmark row"*) + four `test_stress_perf.sh`. Named `perf`, not `performance` |
| 11 | benchmarking | 1 | COVERED | `tests/bench/test_retrieval_benchmark.sh` (registered 2026-12-05) drives the REAL `scripts/bench/retrieval_bench.py` against the golden question set that already existed in tree, `docs/qa/codegraph_lumen_2026-12-05/golden_questions.json` (7 declared questions, ground truth declared before any route ran). Asserted: harness reaches a verdict, N=3 repeats produce ONE canonical hash, the table holds 7×3 rows (control needle), grep+read finds the gold answer 7/7, CodeGraph stays at or above its measured floor (4 hits, floor 3), and the Lumen route is REPORTED for all 7 questions (BLOCKED on this host: a real index answers but at 20–84 s per query). Measured on the registered run: grep 14 calls / 5.9 MB / ≈1.47 M est-tokens / 7 hits; CodeGraph 7 calls / 28.5 kB / ≈7.1 k est-tokens / 4 hits; Lumen 7 BLOCKED. Exit 0 captured |
| 12 | ui | 2 | COVERED | `tests/wizard_ui/test_ui.sh` (entry) and `tests/sync/test_ui.sh` — the latter drives the interactive wizard on a **real pseudo-terminal** (`python pty.fork`, so `/dev/tty` is that terminal) with a scripted user, asserting the exact prompts shown and that `no` means nothing happens. There is no graphical/web UI in this repo, so the TUI wizard is the entire UI surface |
| 13 | ux | 1 | COVERED | `tests/ux/test_ux.sh` (registered 2026-12-05) is a hermetic entry point that drives the REAL UX harness — the three ux-tagged legs of `tests/jev_live/run_matrix.sh` (`ux.status_snapshot` GATE-LOGIC, `ux.credits_line` LIVE, `ux.session_banner` GATE-LOGIC) — with the driver's new `--skip-live` flag, so the key-free `ux.status_snapshot` assertion RUNS and the two key-dependent legs SKIP-with-reason (§11.4.3) instead of FAILing on an overspent account. Asserted: driver exit 0 on two runs, ≥1 verdict row (control needle), `ux.status_snapshot` PASS, no FAIL leg, and identical verdict signatures across the two runs. Measured exit 0, 7 s, 1 PASS / 2 SKIP, determinism IDENTICAL |
| 14 | Challenges | 1 | COVERED | Submodule DECLARED and checked out — gitlink + checkout at `2cea0bf49e2f3e6ef92f3d67ee4dd013d75610b7`, and unlike HelixQA its `go.mod` really builds here (`go build ./...` exit 0). One real entry point registered: `tests/challenges/test_challenges.sh` (manifest row `default`/`bash`). Measured run 2026-12-06: `PASS=10 FAIL=0 SKIP=0`, exit **0**, determinism IDENTICAL over two runs. Not stubs: `tests/challenges/harness/main.go` (a committed module with its own `go.mod`/`go.sum` pinning `digital.vasic.challenges => ../../../submodules/challenges`, built offline with `GOPROXY=off`) loads `tests/challenges/banks/constitution-hub.bank.json` through the real `pkg/bank` loader and validator and evaluates the bank's five declared assertions against THIS repository through the real `pkg/assertion` engine; the harness's measured len+sha256 for `Constitution.md` and `README.md` are cross-checked against an independent `wc -c`/`sha256sum` (control needle). Two §1.1 mutations observed against the real framework: **(1)** rewriting the README `contains` assertion's expected value to a needle that provably does not occur in `README.md` makes the real engine emit `ASSERT fail contains readme_md …` with `SUMMARY … passed=4 failed=1` and exit 1 — the assertions genuinely evaluate, they are not a rubber stamp; **(2)** duplicating a challenge ID makes the real `bank.ValidateFile` report `challenges[1].id: duplicate ID: …` and exit 1 — a malformed bank cannot pass validation. Honest SKIP paths, self-upgrading: a host without `go`, or with a cold module cache and no reachable proxy, records those legs `topology_unsupported` (§11.4.3/§11.4.69) instead of a false FAIL |
| 15 | HelixQA | 1 | **PARTIAL** | Submodule DECLARED and checked out — `helix-deps.yaml` entry `helixqa` (layout `grouped`), gitlink + checkout at `618b8b4dc1f4f3cc1198d649c72364ef848caeb6` (= upstream `main`, `git ls-remote` exit 0) — and one real entry point registered: `tests/helixqa/test_helixqa.sh`. Measured run 2026-12-06: `PASS=6 FAIL=0 SKIP=1`, exit **0**, determinism IDENTICAL. The PASSes are real HelixQA code, not stubs: its own scanner self-test (`scripts/anti-bluff/tests/run-fixtures.sh`, 7 fixtures, exit 0 on two runs, control needle `Scanner self-test PASSED`), its CONST-033 host-power guard (exit 0), a pin assertion against the recorded gitlink, and a paired §1.1 mutation that neuters a COPY of the scanner and proves the self-test then exits 1 with `Scanner self-test FAILED` (a silenced scanner cannot pass). PARTIAL, not COVERED, because the Go QA framework itself does not build in this hub: its `go.mod` composes EIGHT own-org modules through `replace ../<name>` and seven are undeclared, so `helixqa.go_build` is an honest SKIP `topology_unsupported` (§11.4.3/§11.4.69) that self-upgrades to a real PASS/FAIL the moment the eight siblings are declared. Blocker + exact commands: `docs/mission/v74/P4_helixqa_gap.md` |

Tally: **COVERED 14** (`unit`, `integration`, `e2e`, `full-automation`, `security`, `ddos`, `scaling`,
`chaos`, `stress`, `performance`, `benchmarking`, `ui`, `ux`, `Challenges`) / **PARTIAL 1** (`HelixQA`) /
**SKIPPED 0** = 15.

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
tests/ux/test_ux.sh	sh	entry	default	bash	-	auto: §11.4.27 ux type; drives the real tests/jev_live/run_matrix.sh ux legs with --skip-live so the key-free ux.status_snapshot assertion runs and the key-dependent legs SKIP-with-reason (§11.4.3)
tests/helixqa/test_helixqa.sh	sh	entry	default	bash	-	§11.4.27(B) HelixQA type (landed 2026-12-06): drives the real submodules/helixqa checkout — scanner self-test exit 0 twice + control needle + determinism, CONST-033 host-power guard, and a paired §1.1 mutation proving the self-test catches a silenced scanner; the Go framework leg is SKIP topology_unsupported until its eight replace-target modules are declared
tests/gates/test_type_coverage_probe_mutation_test.sh	sh	entry	default	bash	-	override: tier: HEAVY_NAME matches "mutation_test" but this unit is not heavy — measured 1001ms/994ms/1075ms over three runs (landed 2026-12-06): the §1.1 mutation for the dependency-submodule probe of tests/test_type_coverage.sh
```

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

## Cross-references

- §11.4.27 — no-fakes-beyond-unit-tests + 100 % test-type coverage (this document's mandate)
- §11.4.289 — LIVE vs GATE-LOGIC evidence classes; a SKIP is never a PASS
- §11.4.6 — no guessing; every cause above names the command or file observed
- §11.4.3 — SKIP-with-reason is a legitimate terminal outcome
- §11.4.18 — `tests/test_type_coverage.sh` carries its in-source documentation block
- `tests/jev_live/MATRIX.md` — the existing per-type LIVE matrix (evidence classes, honest limits)
