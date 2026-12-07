# v76 — Test-type coverage audit (§11.4.27 / §11.4.169)

**Revision:** 2
**Last modified:** 2026-12-07T11:36:34Z
**Status:** active

Audit of this repository's coverage against the fifteen test types §11.4.27(B) / §11.4.169 require
(unit, integration, e2e, full-automation, security, ddos, scaling, chaos, stress, performance,
benchmarking, ui, ux, Challenges, HelixQA). Every number below was produced by a command recorded in
§10; nothing is copied from a gate's own claim without opening what the gate counted.

## Table of contents

- [1. Headline verdict](#1-headline-verdict)
- [2. Method and commands](#2-method-and-commands)
- [3. Type × status matrix — census](#3-type--status-matrix--census)
- [4. Type × status matrix — executed evidence and audit verdict](#4-type--status-matrix--executed-evidence-and-audit-verdict)
- [5. Per-type findings and what would need to exist](#5-per-type-findings-and-what-would-need-to-exist)
- [6. Challenges and HelixQA: incorporated? banks executed?](#6-challenges-and-helixqa-incorporated-banks-executed)
- [7. Tests that run nowhere](#7-tests-that-run-nowhere)
- [8. Quarantined and permanently-skipped tests](#8-quarantined-and-permanently-skipped-tests)
- [9. Actionable work this audit raises](#9-actionable-work-this-audit-raises)
- [10. Honest boundary](#10-honest-boundary)
- [11. Evidence appendix](#11-evidence-appendix)

---

## 1. Headline verdict

**The gate passes. The gate is not the whole truth, and this audit found five things the gate cannot see.**

1. **`bash tests/test_type_coverage.sh` → exit 0, `OK`.** `TOTALS: rows=1419 runall=14 COVERED=13
   (unproven=0) PARTIAL=2 SKIPPED=0 types=15`. Two runs (verify + `--matrix`) produced identical numbers,
   so the measurement is deterministic (§11.4.50).
2. **All fifteen types have real, executable implementations on disk — none is ABSENT.** Thirteen carry a
   real executed PASS (twelve clean, `ux` passing 1 of 3 legs); one is **RED today** — `benchmarking` fails
   its own §11.4.50 determinism criterion (`benchmarking: PASS=5 FAIL=1`, exit 1, reproduced by this
   audit); one is **PARTIAL/UNCONFIRMED** — `full-automation`, whose paired mutation sweep cannot conclude
   because the sweep's own baseline is red (recorded; not re-run here).
3. **Two types execute in ZERO default runs.** `performance` and `benchmarking` have **no
   `entry/default` row at all** — every one of their rows is tier `heavy`, which `run_full_suite.sh` runs
   only under `--include-heavy` (§11.4.40 retest). A normal (non-retest) full-suite run exercises neither
   type. The type gate counts manifest rows, and a row count is tier-blind.
4. **`full-automation` cannot reach `COVERED` under the gate's current attribution rule even when its
   sweep goes green**: the type's proof token is `runall` (the gate's own `proof_token()`), so a proof
   artefact must have `runall` *and* `mutation` in its path — `tests/test_run_full_suite_mutations.sh`,
   the actual paired mutation driver, has neither. A green sweep would leave the disposition at PARTIAL
   until either the proof file is renamed/registered to carry both tokens or the matrix evidence column
   names a `red-record` (the gate's second accepted form).
5. **The HelixQA type executes HelixQA's anti-bluff *scanner*, not a HelixQA *bank* or QA session.**
   `submodules/helixqa/banks/` holds **202** bank files; no row in `config/full_suite_manifest.tsv` runs
   any of them, and the leg that would (`helixqa.go_build`) is an honest `SKIP topology_unsupported`
   because 6 of the framework's 8 `go.mod` replace targets are not incorporated (§6.3).

## 2. Method and commands

| # | Command | What it establishes |
| --- | --- | --- |
| 1 | `bash tests/test_type_coverage.sh` | the recorded disposition (§11.4.27 matrix) against the manifest census; exit 0 = agreement |
| 2 | `bash tests/test_type_coverage.sh --matrix` | the same measurement without the assertion — used to prove determinism |
| 3 | `grep -v '^#' config/full_suite_manifest.tsv` → 1419 data rows | the census body the gate measures |
| 4 | per-token `awk` over the census | row counts per type with the gate's own tokens **and** with looser tokens (§11.4.201(7)(a): a token is not the thing) |
| 5 | per-type `class`/`tier` cross-tab | how many rows of each type are `entry/default` (run every time) vs `entry/heavy` (run only with `--include-heavy`) |
| 6 | `git ls-files` + pattern match → 1445 candidate test files, `comm -23` against the manifest's 1419 paths | tests on disk that no manifest row names |
| 7 | `bash scripts/gates/cm_flaky_test_quarantine_wired.sh` | whether the quarantine discipline has a subject |
| 8 | direct execution of one real test per type (bounded `timeout`), captured under `/tmp/auditv76/run_*.out` | a *fresh* PASS today, not a quoted historical one |
| 9 | `grep -c 'replace '` + existence probe over `submodules/helixqa/go.mod` | which HelixQA replace targets are actually satisfied |

Real-test executions were run directly (not through `run_full_suite.sh`) so that each type's own test is
named and its verdict quoted verbatim. That is a **deliberate deviation** from the runner: the runner's
verdict line proves the *unit* passed, while this audit needed the *type* mapped to a file.

## 3. Type × status matrix — census

`gate rows` = the count `tests/test_type_coverage.sh` prints (its own token set). `loose rows` = rows
matching an unanchored substring of the same concept, the upper bound. `entry d/h` = `entry`-class rows
of tier `default` / `heavy`; only `entry` rows are executed directly by the runner.

| # | Type | gate rows | loose rows | entry d/h | recorded disposition | gap the census shows |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | unit | 7 | 11 | 3 / 0 | COVERED | gate token `test_unit` misses `*_unit.sh` (4 rows), e.g. `tests/jev/test_token_proof_unit.sh` |
| 2 | integration | 5 | 9 | 3 / 1 | COVERED | gate token `test_integration` misses `test_setup_integration.sh`-shaped names |
| 3 | e2e | 5 | 11 | 1 / 1 | COVERED | 9 of 11 loose rows are not `test_e2e*`; several are live/stub-server e2e legs |
| 4 | full-automation | 14 (`runall`) | 14 | 14 aggregators | **PARTIAL** | no proof artefact can satisfy the gate's `runall`+`mutation` attribution (see §1.4) |
| 5 | security | 24 | 31 | 12 / 6 | COVERED | 11 default + 6 heavy rows in `tests/security/`; the rest are gates that carry the token |
| 6 | ddos | 2 | 2 | 1 / 1 | COVERED | one real test + one mutation test; no `tests/ddos/` directory — lives in `tests/security/` |
| 7 | scaling | 2 | 2 | 1 / 1 | COVERED | one real test + one mutation test |
| 8 | chaos | 12 | 12 | 1 / 4 | COVERED | 12 rows but only 1 default entry; the rest are heavy or member |
| 9 | stress | 6 | 6 | 1 / 0 | COVERED | the real stress tests are `member` rows run via `run_all.sh` aggregators |
| 10 | performance | 7 | 7 | **0 / 2** | COVERED | **no default-tier entry** — runs only under `--include-heavy` |
| 11 | benchmarking | 2 | 2 | **0 / 2** | COVERED | **no default-tier entry** — runs only under `--include-heavy` |
| 12 | ui | 3 | 3 | 2 / 0 | COVERED | the real UI tests are `tests/wizard_ui/test_ui.sh` and `tests/sync/test_ui.sh`, not `tests/ui/test_ui.sh` |
| 13 | ux | 2 | 2 | 2 / 0 | COVERED | the only ux entry withholds its live legs by default (`--skip-live`) |
| 14 | Challenges | 2 | 2 | 2 / 0 | COVERED | one real test + one mutation test; bank is repo-local |
| 15 | HelixQA | 1 | 1 | 1 / 0 | **PARTIAL** | one entry; no bank/session run; Go leg SKIP |

## 4. Type × status matrix — executed evidence and audit verdict

`fresh` = executed by this audit on 2026-12-07, verbatim tail quoted. `recorded` = the newest prior
measurement, cited with its source file. The audit verdict is deliberately **stricter** than the gate's
`COVERED`/`PARTIAL`, because it separates "registered" from "executes and passes".

| # | Type | Executed evidence | Audit verdict |
| --- | --- | --- | --- |
| 1 | unit | **fresh** `tests/toon/test_unit.py` → `unit: PASS 185 FAIL 0`, exit 0 | **COVERED** |
| 2 | integration | **fresh** `tests/toon/test_integration.py` → `integration: PASS 28 FAIL 0`, exit 0 | **COVERED** |
| 3 | e2e | **fresh** `tests/install/test_e2e.sh` → `e2e: PASS 31 FAIL 0`, exit 0 | **COVERED** |
| 4 | full-automation | **recorded** 2026-12-06: mutation driver reports `FAIL baseline: unmutated copy fails (passed=1200 failed=3); nothing concluded` (`docs/notes/test-type-coverage.md` row 4, evidence column) | **PARTIAL** — real rows, no concluding proof |
| 5 | security | **fresh** `tests/security/test_history_secret_scan.sh` → `RESULT: 45/45 passed`, exit 0; recorded 2026-12-06 full-type run `exit 0`, 51 s (`docs/mission/v74/P4_test_type_final.md` row 5) | **COVERED** |
| 6 | ddos | **fresh** `tests/security/test_ddos_resilience.sh` → `RESULT: PASS`, exit 0 | **COVERED** |
| 7 | scaling | **fresh** `tests/scaling/test_parallel_scaling.sh` → `RESULT: PASS`, exit 0 (16 units × 3 reps, tolerance 110 %) | **COVERED** |
| 8 | chaos | **fresh** `tests/sync/test_chaos.sh` → `sync-chaos: PASS 58 FAIL 0`, exit 0 | **COVERED** |
| 9 | stress | **fresh** `tests/stress/test_stress_mutations.sh` → `stress-mutations: PASS=3 FAIL=0`, exit 0 (drives the real `tests/*/test_stress_perf.sh`) | **COVERED** |
| 10 | performance | **fresh** `python3 tests/toon/test_perf.py` → `perf: PASS 5 FAIL 0`, exit 0 | **COVERED but tier-gated** — never runs in a default suite run |
| 11 | benchmarking | **fresh FAIL** `tests/bench/test_retrieval_benchmark.sh` → `FAIL benchmarking.determinism the 3 repeat(s) DIVERGED (or never ran) — a non-deterministic measurement is not evidence`; `benchmarking: PASS=5 FAIL=1`, exit 1. Same criterion failed 2026-12-06 (`P4_test_type_final.md` row 11) | **COVERED but RED** — registered and proven, currently failing §11.4.50 determinism; also tier-gated (both rows heavy) |
| 12 | ui | **fresh** `tests/ui/test_ui_mutations.sh` → `ui-mutations: PASS=3 FAIL=0`, exit 0 (drives the real `tests/wizard_ui/test_ui.sh`) | **COVERED** |
| 13 | ux | **fresh** `tests/ux/test_ux.sh` → `ux: PASS=1 FAIL=0 SKIP=2 determinism=IDENTICAL`, exit 0 | **PARTIAL in substance** — 2 of 3 legs SKIP by default (`--skip-live`) |
| 14 | Challenges | **fresh** `tests/challenges/test_challenges.sh` → `challenges: PASS=10 FAIL=0 SKIP=0 determinism=IDENTICAL`, exit 0 (real submodule build + real bank loader/validator + real assertion engine) | **COVERED** |
| 15 | HelixQA | **fresh** `tests/helixqa/test_helixqa.sh` → `helixqa: PASS=6 FAIL=0 SKIP=1 determinism=IDENTICAL`, exit 0; the SKIP is `helixqa.go_build` | **PARTIAL** — no bank/session executed |

Tally: **13 types with a fresh executed PASS** (twelve clean; `ux` runs 1 of its 3 legs; `HelixQA` runs its
scanner but no bank), **1 RED** (`benchmarking`, determinism), **1 PARTIAL/UNCONFIRMED**
(`full-automation`, baseline red — recorded, not re-run), **0 ABSENT**. Of the 13, **2 execute in no
default run** (`performance`, `benchmarking`).

## 5. Per-type findings and what would need to exist

### 5.1 unit — COVERED
Implementations: `tests/toon/test_unit.py` (entry), `scripts/codegraph/tests/test_unit_safe.sh` (entry),
plus members `tests/{extensions,install,pi-constitution,sync,update}/test_unit.*`. Proof of failure:
`tests/toon/test_mutation.py`. Four further unit tests carry no gate token
(`tests/jev/test_token_proof_unit.sh`, `tests/token_efficiency/test_token_efficiency_unit.sh`,
`tests/prompts/test_rotate_unit.sh`, `scripts/fastcycle/tests/test_fc_supervisor_unit.sh`) — covered, but
invisible to the gate's `test_unit` token. *Nothing needed for coverage; a token widening would make the
census honest.*

### 5.2 integration — COVERED
Implementations: `tests/{extensions,install,pi-constitution,sync}/test_integration.sh`,
`tests/toon/test_integration.py`, `tests/wizard_ui/test_setup_integration.sh`. Proof:
`tests/toon/test_mutation.py`. Nothing needed.

### 5.3 e2e — COVERED
Implementations: `tests/install/test_e2e.sh` (entry, default) + `tests/install/test_e2e_mutations.sh`
(the §1.1 proof), plus live/stub-server e2e legs `tests/jev/test_bootstrap_e2e_stub_server.sh`,
`tests/jev/test_detection_producer_gate_e2e.sh`, `tests/jev/test_token_proof_e2e_live.sh` (heavy),
`tests/{action_prefix,decisions,extensions,pi-constitution,prompts,sync}/test_*e2e*`. Nothing needed.

### 5.4 full-automation — **PARTIAL**
Implementations: 14 `kind=runall` aggregators (`tests/*/run_all.sh`,
`scripts/{anchors,fastcycle,mechanical}/tests/run_all.sh`) driven by `scripts/run_full_suite.sh` →
`scripts/full_suite/run_full_suite.py` over the 1419-row manifest.
Blocker (recorded, not re-run by this audit — see §10): the paired mutation driver
`tests/test_run_full_suite_mutations.sh` copies the runner and requires the unmutated baseline to be
green; it is not. The three recorded baseline failures are inside `tests/test_run_full_suite.sh`, and I
confirmed the assertions that produce them exist in the current file — `CON-030 r4 io lint`
(`sites=… problems=…`, assertion at `tests/test_run_full_suite.sh:1558`), its positive control (line
1562) and `CON-027`'s `PREMISE GONE: the CON-027 re-proof block was not found` (line 2393). So the
recorded failure is consistent with today's tree rather than stale.
**What would need to exist:** (a) class the 7 unclassed engine I/O sites (`# io:`) or extend the lint's
roster so `problems=0`; (b) restore the CON-027 re-proof block the driver looks for; (c) re-run
`tests/test_run_full_suite_mutations.sh` to a green sweep (all mutants killed, baseline 0 failures);
(d) **and** make the proof attributable — rename/register the driver so its path carries `runall`+`mutation`
(e.g. `tests/runall_mutations.sh`) **or** name a `red-record` in the matrix evidence column, because the
gate's `proof_token(full-automation)="runall"` rule rejects `test_run_full_suite_mutations.sh` today.

### 5.5 security — COVERED
Implementations: 11 `entry/default` tests under `tests/security/` (secret scan, history read-time hiding,
shallow/ref-collision/deadlock/caller-config variants, gitleaks replace, forge branch protect, GitHub
Actions inventory-disable, ddos resilience) + 6 `entry/heavy` mutation tests for them. Two selected rows
executed fresh this audit (`test_history_secret_scan.sh` 45/45; the ddos one below). Nothing needed.

### 5.6 ddos — COVERED
Implementations: `tests/security/test_ddos_resilience.sh` (real, entry/default, fresh PASS) +
`tests/security/test_ddos_resilience_mutations.sh` (proof, heavy). There is **no `tests/ddos/` directory**
— the type lives inside `tests/security/`, which is why the gate needs the `ddos` token rather than a
directory. Nothing needed.

### 5.7 scaling — COVERED
Implementations: `tests/scaling/test_parallel_scaling.sh` (fresh PASS; 16 units, 3 reps, levels 1/2/4/8,
tolerance 110 %) + `test_parallel_scaling_mutations.sh` (proof). Nothing needed.

### 5.8 chaos — COVERED
Implementations: `scripts/issue_sync/tests/test_transport_chaos.py` (real) +
`test_transport_chaos_mutation.py` (proof), plus `tests/{decisions,extensions,install,pi-constitution,prompts,sync}/test_chaos*.sh`
and three `tests/jev/s4_round14_*_chaos_test.sh`. Only 1 of the 12 rows is `entry/default`; the other
default rows here are `member`s of `run_all.sh` aggregators, and 4 are heavy. Nothing needed, but note the
thin default-tier surface.

### 5.9 stress — COVERED
Implementations: `tests/pi-constitution/test_stress_perf.sh` (real) + the same file in
`tests/{extensions,install}/`, `tests/prompts/test_rotate_stress_perf.sh` — **all four are `member` rows**,
run only through their area's `run_all.sh`; the only `entry` row is the mutation test
`tests/stress/test_stress_mutations.sh`, which itself drives the real one. So the type's *only* direct
entry is its proof. Nothing needed, but the real stress tests have no independent entry point.

### 5.10 performance — COVERED, but executes in no default run
Implementations: `tests/toon/test_perf.py` (the only real entry, tier **heavy**, fresh PASS 5/0),
`tests/perf/test_perf_mutations.sh` (proof, heavy), `tests/sync/test_perf.sh` (member, heavy), three
`tests/*/test_stress_perf.sh` (heavy members). **All 7 rows are heavy.**
**What would need to exist:** at least one `entry/default` performance test (or re-tier
`tests/toon/test_perf.py` to `default` if its runtime allows), so that a normal suite run measures it. The
gate cannot see this because it counts rows, not tiers.

### 5.11 benchmarking — COVERED but **RED today** on §11.4.50 determinism; also executes in no default run
Implementations: `tests/bench/test_retrieval_benchmark.sh` (real, heavy; drives grep / CodeGraph / Lumen
routes against the 7-question golden set in `docs/qa/codegraph_lumen_2026-12-05/golden_questions.json`) +
`tests/bench/test_benchmarking_mutations.sh` (proof, heavy). **Both rows heavy**, so the type runs only
under `--include-heavy`.
**Fresh run (2026-12-07): `benchmarking: PASS=5 FAIL=1`, exit 1.**

```text
FAIL benchmarking.determinism the 3 repeat(s) DIVERGED (or never ran) — a non-deterministic measurement is not evidence
PASS benchmarking.grep_ground_truth   grep+read found the gold answer on all 7 question(s)
PASS benchmarking.codegraph_floor     CodeGraph answered 4 question(s) (floor 3)
PASS benchmarking.lumen_reported      the Lumen route reported a verdict for all 7 question(s) (blocked=7)
```

This reproduces the 2026-12-06 result (`FAIL benchmarking.determinism the 3 repeat(s) DIVERGED`, 453 s of
a 780 s budget — not a timeout, `docs/mission/v74/P4_test_type_final.md` row 11), so the failure is
durable, not a flake. Note the third aggregate line: **`lumen … blocked=7`** — the Lumen route produced
**zero** measurements, so the benchmark's Lumen comparison currently carries no data (a reported
non-measurement, but not evidence either; cf. `docs/mission/v74/P4_lumen_zero_files.md`).
**What would need to exist:** (a) a determinism fix — the 3 repeats must produce identical verdict
signatures (the §11.4.50 requirement the test itself enforces); (b) the Lumen route must actually answer
(7 blocked → measured) or the comparison must be declared out of scope honestly; (c) a default-tier smoke
entry so the type is exercised outside a retest. Only after (a)+(b) does the type deserve a PASS.

### 5.12 ui — COVERED
Implementations: the real UI tests are `tests/wizard_ui/test_ui.sh` and `tests/sync/test_ui.sh` (both
`entry/default`); the gate-token row `tests/ui/test_ui_mutations.sh` is the proof and drives
`tests/wizard_ui/test_ui.sh` under `WIZ_OVERRIDE=<mutant>`. Note `tests/ui/` contains **no**
`test_ui.sh` — a reader who goes looking for the type's real test in the directory named after the type
finds only the mutation driver. Nothing needed for coverage; a discoverability wrinkle.

### 5.13 ux — PARTIAL in substance (gate records COVERED)
Implementations: `tests/ux/test_ux.sh` (entry/default; drives `tests/jev_live/run_matrix.sh --only ux
--skip-live`) + `tests/ux/test_ux_mutations.sh` (proof). Fresh run: `PASS=1 FAIL=0 SKIP=2`.
**The 2 SKIPs are the key-dependent live UX legs**, withheld by `--skip-live` by design (no network egress,
no provider key). So the type is registered and proven, but only 1 of its 3 assertions run in CI.
**What would need to exist:** a live-mode ux entry that is allowed to run where a provider key is present
(a separate `tier=heavy`/opt-in row), so the 2 withheld legs are executed by *something*.

### 5.14 Challenges — COVERED (see §6)
### 5.15 HelixQA — **PARTIAL** (see §6)

## 6. Challenges and HelixQA: incorporated? banks executed?

### 6.1 Declarations (both are real submodules, pinned)

| Submodule | `.gitmodules` path | `helix-deps.yaml` entry | pinned ref | checked out |
| --- | --- | --- | --- | --- |
| Challenges | `submodules/challenges` → `git@github.com:vasic-digital/Challenges.git` | `name: challenges` (§11.4.27(B) rationale in the `why:`) | `2cea0bf49e2f3e6ef92f3d67ee4dd013d75610b7` | yes |
| HelixQA | `submodules/helixqa` → `git@github.com:HelixDevelopment/HelixQA.git` | `name: helixqa` (layout `grouped`) | `618b8b4dc1f4f3cc1198d649c72364ef848caeb6` | yes |

Both are named in `helix-deps.yaml` with a §11.4.27(B) justification, and both are registered as
`entry/default` manifest rows — so both run in a default suite run, not only in a retest.

### 6.2 Challenges — the framework is genuinely exercised
`tests/challenges/test_challenges.sh` (entry/default, **fresh: `PASS=10 FAIL=0 SKIP=0`**, exit 0) builds
the pinned checkout (`go build ./...` on the real tree), compiles `tests/challenges/harness/main.go`
offline (`GOPROXY=off`) against the framework pinned in `tests/challenges/harness/go.mod`, loads and
validates the **real** bank `tests/challenges/banks/constitution-hub.bank.json` with the framework's own
loader/validator (`bank_loaded`, 0 errors, 5 challenges), evaluates all 5 assertions through the real
assertion engine (`assertions_pass`), cross-checks `len+sha256` of `Constitution.md`/`README.md` against an
independent measurement (control needle), proves two-run determinism, and carries two §1.1 mutations
(`mutation_assertion`: a mutated assertion value makes exactly one assertion FAIL; `mutation_validator`: a
duplicated challenge ID is reported by the real validator). Proof is registered separately as
`tests/challenges/test_challenges_mutations.sh` (mirrored root, GREEN then RED).
**Banks executed: yes — one bank (5 challenges, 5 assertions) really is executed.** The submodule's own
`banks/` tree (`examples/`, `yole/`) is *not* used; the bank is repo-local, which is the right shape (the
bank encodes *this* repository's claims).

### 6.3 HelixQA — framework present, bank/session NOT executed
`tests/helixqa/test_helixqa.sh` (entry/default, **fresh: `PASS=6 FAIL=0 SKIP=1`**, exit 0) asserts the pin,
runs HelixQA's own anti-bluff **scanner self-test** (`scripts/anti-bluff/tests/run-fixtures.sh`, 7 fixtures,
two runs, control needle `Scanner self-test PASSED`), runs its CONST-033 host-power guard, proves two-run
determinism, and carries a §1.1 mutation that neuters a *copy* of the scanner and proves the self-test then
exits 1 (`Scanner self-test FAILED`).
**But:** `submodules/helixqa/banks/` contains **202 bank files** and no manifest row runs any of them —
`grep -in 'bank' tests/helixqa/test_helixqa.sh` returns **0 hits** (the file's only mention of a QA
session is prose in its header comment, line 7), and no other manifest row names a bank. The leg that
would drive the Go QA framework is `helixqa.go_build`, which is an honest `SKIP topology_unsupported`. So the type's *framework* is exercised; the type's *product* (an autonomous QA
session over test banks, §11.4.27(B)/§11.4.278) is not.
**Why the Go leg skips — measured, not quoted:** `submodules/helixqa/go.mod` declares 8 unique
`replace ../<name>` targets; **2 are satisfied** (`challenges`, `containers`) and **6 are not**
(`doc_processor`, `llm_orchestrator`, `llm_provider`, `llms_verifier/llm-verifier`, `security`,
`vision_engine`). The test's own SKIP line agrees (`6 of 8 go.mod replace target(s) unsatisfied`).
**Doc drift found:** `docs/mission/v74/P4_helixqa_gap.md` says "seven of them are undeclared"; the measured
number today is **six** (`containers` is now present). The gap doc needs a one-line correction, or it will
be quoted as seven forever.
**What would need to exist:** (a) the 6 missing sibling modules incorporated flat at
`submodules/<name>` with `helix-deps.yaml` entries and `install_upstreams` (§11.4.28(C), §11.4.31,
§11.4.36), after which `helixqa.go_build` becomes a real PASS/FAIL and the Go framework row can move to
COVERED; (b) **independently of (a)**, a bank-running entry — e.g. a new `tests/helixqa/test_helixqa_bank.sh`
that runs one of the 202 bank files through the framework and captures machine evidence — because even a
green Go build would not prove a bank was executed unless something runs one.

## 7. Tests that run nowhere

### 7.1 On disk but named by no manifest row — 127 files, all accounted for

Census: 1445 candidate test files from `git ls-files` (fallback: 1419 manifest paths). `comm -23` gives
**127** files with no manifest row:

| Count | Kind | Verdict |
| --- | --- | --- |
| 123 | `_test.go` under `scripts/{workable-items:85, label-sync:18, llm-alias-health:8, doc_integrity:7, scheduled-work-engine:5}` | **run** — each module is covered by a `runner=go-test` manifest row, which runs `go test ./...` over the package tree (`scripts/workable-items` row 945, `scripts/label-sync` 868, `scripts/llm-alias-health` 884, `scripts/scheduled-work-engine` 928, `scripts/doc_integrity` 141). Not orphans. |
| 2 | `scripts/codegraph/tests/fixtures/stub_cg/lib/dist/{bin/codegraph.js, db/index.js}` | fixtures of the stub CodeGraph CLI — not tests |
| 1 | `tests/challenges/harness/main.go` | the harness compiled **by** `tests/challenges/test_challenges.sh` — not a standalone test |
| 1 | `tests/extensions/fixtures/hooks-fixture/mcp/server.js` | MCP fixture server — not a test |

**No real test script is unlisted.** The reverse direction (a manifest row naming a missing path) is
refused by the gate itself (`exit 2`, "a counted row is not a test"), and the gate passed.

### 7.2 Excluded rows — 100 of 1419 (7 %), each with a recorded reason

`class=excluded` rows are never executed by `run_full_suite.sh`. Reason histogram (from the `note`
column): `tool` 39, `helper` 19, `library` 16, `oracle` 11, `gate` 9, `fake` 4, `data` 2. Eight carry a
`test_*` basename (`scripts/codegraph/tests/test_resolve{1,2}_*`); I spot-checked that they are driven:
`test_resolve1_probe.js` is invoked from `test_resolve1.sh:82`, `test_resolve2_probe.js` from
`test_resolve2.sh:56`, and the manifest note for `test_resolve1_probe.js` says so explicitly. Changes to
this set are review-locked by `config/full_suite_excluded.lock` (path + sha256-16 per row, with an
append-only `# accepted` chain).

### 7.3 Heavy rows — 508 of 1419 (36 %) execute only under `--include-heavy`

`scripts/full_suite/run_full_suite.py` emits `SKIPPED-heavy` for a heavy unit unless `--include-heavy` is
passed (unit plan line 4818; verdict vocabulary line 1673; header line 1769: "tier default | heavy (run
only with --include-heavy)"). A default `run_full_suite.sh` run therefore touches **663 default rows**,
not 1419. For **performance** and **benchmarking** *every* entry is heavy, so those two types execute in
**zero** default runs (§5.10, §5.11).

## 8. Quarantined and permanently-skipped tests

### 8.1 Quarantine — the discipline exists, the directory does not
`bash scripts/gates/cm_flaky_test_quarantine_wired.sh` → `VERDICT: SKIP`, exit 0:
"no quarantine directory (`tests/quarantine`) and no declared runner: the discipline has no subject in
this tree (§11.4.96 latent binding, never a PASS)".
**Interpretation (not a pass):** zero tests are quarantined — §11.4.50's "the ideal quarantine is empty" —
but the mechanism is *latent*, so nothing would catch a flake being quarantined without a tracked item or a
deadline until a runner is declared. `tests/quarantine/` does not exist; no `CM_BLOCKING_SUITE_RUNNERS`
declaration was found.
**What would need to exist:** `CM_BLOCKING_SUITE_RUNNERS` declared (e.g. `scripts/run_full_suite.sh`) and
the runner naming the quarantine directory beside an exclusion idiom, which flips the gate from SKIP
(latent) to PASS-with-no-subject.

### 8.2 Known-failure table: 2 narrow, tracked tolerances (not zero)
`config/full_suite_known_failures.tsv` carries exactly **2** data rows, both `reason:rc_3+tracked` pinned to
the same workable item **CON-047** (still open in `docs/Issues.md`):

| Row | Signature | Tracked id | What is tolerated |
| --- | --- | --- | --- |
| `tests/gates/test_gate_env_census_jq_regions.sh` | `reason:rc_3+tracked` | CON-047 | exit 3 (BLIND — no FAIL) while its five KNOWN-FAIL cases K1–K5 are pinned to CON-047 |
| `tests/gates/test_gate_env_census_closure.sh` | `reason:rc_3+tracked` | CON-047 | exit 3 while KNOWN-FAIL case N3 is pinned to CON-047 |

Both tolerances are self-revoking: the table is guarded by `run_full_suite.sh --check-known-open`, which
exits 1 once CON-047 leaves Issues. So no FAIL/TIMEOUT is being silently tolerated — the tolerance covers
a *BLIND* (no-FAIL) exit that the guard itself documents, and it disappears with its item.

### 8.3 Permanently skipped legs (closed, enumerated)
| Skip | Where | Permanent? |
| --- | --- | --- |
| `helixqa.go_build` → `topology_unsupported` | `tests/helixqa/test_helixqa.sh` | until 6 replace targets are incorporated (§6.3) |
| ux live legs (2 of 3) → withheld by `--skip-live` | `tests/ux/test_ux.sh` | until a live-mode entry exists (§5.13) |
| 508 heavy rows | `run_full_suite.py` | not permanent — `--include-heavy` runs them (§7.3) |
| 100 `excluded` rows | manifest | permanent by design, each with a reason (§7.2) |
| `PRLC_TEST_SKIP_LIVE=1` leg | `tests/release/test_pr_landing_check.sh:181` | opt-in skip, reported as a SKIP line, never PASS |

I found **no test that unconditionally SKIPs its whole body and exits 0** — the SKIP-shaped hits in
`tests/bench`, `tests/ui`, `tests/stress` etc. are conditional control-needle/absent-tool branches inside
tests that otherwise assert.

## 9. Actionable work this audit raises

| # | Finding | Smallest honest fix |
| --- | --- | --- |
| 0 | **benchmarking is RED today**: `FAIL benchmarking.determinism the 3 repeat(s) DIVERGED` (fresh, exit 1; reproduced from 2026-12-06) — and its Lumen route reports 7/7 BLOCKED, so that comparison carries no data | make the 3 repeats produce identical verdict signatures (§11.4.50), and either make Lumen answer or declare the Lumen leg out of scope honestly |
| 1 | `performance` and `benchmarking` execute in no default run (all rows heavy) | add one `entry/default` test per type, or re-tier the existing real test if its runtime permits |
| 2 | `full-automation` cannot reach COVERED even when green (`runall`+`mutation` attribution) | rename/register the driver as e.g. `tests/runall_mutations.sh`, or name a `red-record` in the matrix evidence cell |
| 3 | `full-automation` sweep baseline is red (7 unclassed I/O sites; missing CON-027 re-proof block) | fix the 3 recorded baseline failures, then re-run the sweep to green |
| 4 | HelixQA: 202 bank files, none executed | a bank-running entry that drives one of the 202 banks with captured evidence |
| 5 | HelixQA: 6 of 8 replace targets missing | incorporate them flat (§11.4.28(C)/§11.4.31/§11.4.36); gap doc says 7 — correct it |
| 6 | ux live legs never run | an opt-in live-mode ux row |
| 7 | quarantine gate is latent (SKIP, no runner declared) | declare `CM_BLOCKING_SUITE_RUNNERS` and have the runner exclude `tests/quarantine` |
| 8 | unit/integration/e2e census tokens miss real tests | widen the gate's tokens, or record why the narrow tokens are deliberate |
| 9 | `tests/stress/test_stress_perf.sh` has no independent entry | promote one member to `entry`, so the real stress test runs without its proof wrapper |

None of these is a "the tests do not exist" finding: every type has a real, executed implementation. They
are all "the coverage is real but the measurement, the tiering, or the execution path understates or
hides it" findings.

## 10. Honest boundary

- **Not measured by this audit:** the 1419-row `run_full_suite.sh` baseline was **not** re-run (it is a
  multi-hour heavy retest). The three `full-automation` baseline failures are therefore quoted from the
  2026-12-06 record, **not** re-observed — but I verified the assertions that produce them exist in the
  current file (`tests/test_run_full_suite.sh:1558`, `:1562`, `:2393`), so the record is consistent with
  today's tree. Its *current* colour stays `UNCONFIRMED` until someone runs it.
- **One test per type was executed, not the whole type.** `security` (31 rows) was represented by two
  fresh runs plus its 2026-12-06 full-type run; `chaos` by one; `stress` by its mutation driver. A single
  green representative does not prove every row of the type passes. The 2026-12-06 artifact
  (`docs/mission/v74/P4_test_type_final.md`) carries the per-type full-run exit codes and should be read
  beside this one.
- **Row counts are a proxy.** The gate's own docstring says a row count is not proof of coverage; this
  audit adds tier and execution evidence, but a row that runs and passes still does not prove the type is
  *adequately* covered for the risk surface (§11.4.118 discovery pressure stands).
- **`loose rows` are an upper bound, not a better measurement.** An unanchored substring count is exactly
  the §11.4.201(7)(a) carrier hazard the gate guards against: the raw two-letter substring `ui` matches
  **60** manifest rows (19 of them `build*`-shaped) while the gate's `test_ui` token matches 3. Loose
  counts are shown to bound the gate's narrow tokens, never to replace them.
- Type coverage here is the **constitution hub's own** repository. Consumer projects must run their own
  census; nothing in this document transfers.

## 11. Evidence appendix

### 11.1 The gate (§11.4.27 matrix) — run 1

```text
$ bash tests/test_type_coverage.sh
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
TOTALS: rows=1419 runall=14  COVERED=13 (unproven=0) PARTIAL=2 SKIPPED=0 types=15
OK: measured reality matches the recorded §11.4.27 test-type matrix (every manifest path exists; every COVERED type is proven by a mutation test or an observed-RED record)
EXIT=0
```

### 11.2 Determinism — run 2 (`--matrix`)

Identical numbers, `(--matrix: measurement only, no assertion)`, exit 0. §11.4.50 satisfied.

### 11.3 Census arithmetic

```text
manifest data rows (grep -v '^#'):            1419
by class:  entry 726 | member 445 | fixture 148 | excluded 100
by tier:   default 663 | heavy 508 | '-' 248
runall aggregators: 14
go-test package rows: 5  (covering 123 *_test.go files)
```

### 11.4 Per-type executed evidence (fresh, 2026-12-07) — verbatim tails

```text
unit        tests/toon/test_unit.py                 unit: PASS 185 FAIL 0                       EXIT=0
integration tests/toon/test_integration.py          integration: PASS 28 FAIL 0                EXIT=0
e2e         tests/install/test_e2e.sh               e2e: PASS 31 FAIL 0                        EXIT=0
security    tests/security/test_history_secret_scan.sh  RESULT: 45/45 passed                  EXIT=0
ddos        tests/security/test_ddos_resilience.sh  RESULT: PASS                              EXIT=0
scaling     tests/scaling/test_parallel_scaling.sh  RESULT: PASS                              EXIT=0
chaos       tests/sync/test_chaos.sh                sync-chaos: PASS 58 FAIL 0                EXIT=0
stress      tests/stress/test_stress_mutations.sh   stress-mutations: PASS=3 FAIL=0           EXIT=0
performance python3 tests/toon/test_perf.py         perf: PASS 5 FAIL 0                       EXIT=0
ui          tests/ui/test_ui_mutations.sh           ui-mutations: PASS=3 FAIL=0               EXIT=0
ux          tests/ux/test_ux.sh                     ux: PASS=1 FAIL=0 SKIP=2 determ.=IDENTICAL EXIT=0
Challenges  tests/challenges/test_challenges.sh     challenges: PASS=10 FAIL=0 SKIP=0         EXIT=0
HelixQA     tests/helixqa/test_helixqa.sh           helixqa: PASS=6 FAIL=0 SKIP=1             EXIT=0
benchmarking tests/bench/test_retrieval_benchmark.sh  benchmarking: PASS=5 FAIL=1 (determinism) EXIT=1
```

Raw logs: `/tmp/auditv76/run_*.out`, `/tmp/auditv76/type_coverage.out`.

### 11.5 HelixQA SKIP line (verbatim)

```text
SKIP helixqa.go_build the Go QA framework is NOT buildable in this hub: 6 of 8 go.mod replace target(s)
unsatisfied: [../doc_processor — declared-not-incorporated …] [../llm_orchestrator …]
[../llm_provider …] [../llms_verifier/llm-verifier …] [../security …] [../vision_engine …]
(reason topology_unsupported: the required sibling-module topology is not present in this checkout,
§11.4.3/§11.4.69; never a PASS and never a FAIL — the code is healthy, §11.4.1)
```

Independent probe of the same claim:

```text
$ grep -oE '\.\./[a-zA-Z0-9_./-]+' submodules/helixqa/go.mod | sort -u | sed 's|^\.\./||' \
    | while read -r p; do [ -e "submodules/$p" ] && echo "OK $p" || echo "MISSING $p"; done
OK      challenges
OK      containers
MISSING doc_processor
MISSING llm_orchestrator
MISSING llm_provider
MISSING llms_verifier/llm-verifier
MISSING security
MISSING vision_engine
```

### 11.6 Quarantine gate verdict

```text
$ bash scripts/gates/cm_flaky_test_quarantine_wired.sh
VERDICT: SKIP
CM-FLAKY-TEST-QUARANTINE-WIRED: SKIP -- no quarantine directory (tests/quarantine) and no declared
runner: the discipline has no subject in this tree (§11.4.96 latent binding, never a PASS)
```

### 11.7 Benchmarking — fresh run of `tests/bench/test_retrieval_benchmark.sh`

```text
FAIL benchmarking.determinism the 3 repeat(s) DIVERGED (or never ran) — a non-deterministic measurement is not evidence
PASS benchmarking.grep_ground_truth grep+read found the gold answer on all 7 question(s)
PASS benchmarking.codegraph_floor CodeGraph answered 4 question(s) (floor 3)
PASS benchmarking.lumen_reported the Lumen route reported a verdict for all 7 question(s) (blocked=7 — BLOCKED is a reported non-measurement, never a miss)
# aggregates (docs/qa/codegraph_lumen_2026-12-05/golden_questions.json, n=3, lumen budget 20s):
#   grep       questions=7 calls=14 bytes=5955303 est_tokens=1488825 hit=7 miss=0 empty=0 error=0 blocked=0
#   codegraph  questions=7 calls=7  bytes=28550   est_tokens=7137    hit=4 miss=2 empty=1 error=0 blocked=0
#   lumen      questions=7 calls=7  bytes=0       est_tokens=0       hit=0 miss=0 empty=0 error=0 blocked=7
benchmarking: PASS=5 FAIL=1
# evidence kept for the failing run: /mnt/DATA7TB/claude-tmp/test-bench.xMkfoK
EXIT=1
```

`tests/bench/test_retrieval_benchmark.sh` is `entry/heavy`, drives grep / CodeGraph / Lumen against a
pre-declared 7-question golden set at 3 repeats, and is the only real benchmarking test. The failure
reproduces the 2026-12-06 record; the earlier `PASS=6 FAIL=0` was a 1-repeat smoke, which §11.4.50 does
not accept as evidence. Raw log: `/tmp/auditv76/run_bench.out`.

### 11.8 Unlisted-file census command

```text
git ls-files | grep -Ev '^(submodules|\.git|node_modules|docs/qa)/' \
  | grep -E '(^|/)tests?/.*\.(sh|py|go|js|ts)$|(^|/)test_[^/]*\.(sh|py|go|js|ts)$|_test\.(go|py)$|_mutations?\.(sh|py)$|mutation_test\.(sh|py)$' \
  | LC_ALL=C sort -u > /tmp/auditv76/d.txt
LC_ALL=C sort -u <manifest paths> > /tmp/auditv76/m.txt
comm -23 /tmp/auditv76/d.txt /tmp/auditv76/m.txt | wc -l     # 127
```
