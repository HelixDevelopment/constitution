# P4 #6 — Test-Type Coverage: which of the 15 required types exist AND actually run

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:35:50Z |
| Status | active |

## Table of contents

- [1. Per-type coverage table](#1-per-type-coverage-table)
- [2. The measured failures](#2-the-measured-failures)
  - [2.1 e2e — `exit=1`: a REAL defect, deterministic, and it is the installer contradicting itself](#21-e2e-exit1-a-real-defect-deterministic-and-it-is-the-installer-contradicting-itself)
  - [2.2 full-automation — `exit=124`: timeout, insufficient budget (not a pass, not a defect)](#22-full-automation-exit124-timeout-insufficient-budget-not-a-pass-not-a-defect)
  - [2.3 stress — `exit=124`: **correcting the earlier capture** — it PASSES](#23-stress-exit124-correcting-the-earlier-capture-it-passes)
- [3. Zero-coverage types and whether that is legitimate (§11.4.3 requires a reason)](#3-zero-coverage-types-and-whether-that-is-legitimate-1143-requires-a-reason)
  - [3.1 ux — manifest 0, but a real UX harness EXISTS and RUNS → **NOT legitimate**](#31-ux-manifest-0-but-a-real-ux-harness-exists-and-runs-not-legitimate)
  - [3.2 benchmarking — manifest 0, and no golden input in-tree → **NOT legitimate**](#32-benchmarking-manifest-0-and-no-golden-input-in-tree-not-legitimate)
  - [3.3 Challenges — root repo 0; exists only in submodules → **NOT legitimate against §11.4.27(B)**](#33-challenges-root-repo-0-exists-only-in-submodules-not-legitimate-against-11427b)
  - [3.4 HelixQA — entirely absent → **clear violation, zero legitimate reason**](#34-helixqa-entirely-absent-clear-violation-zero-legitimate-reason)
- [4. Findings ranked](#4-findings-ranked)
- [5. What was NOT verified (honest boundary)](#5-what-was-not-verified-honest-boundary)

Scope: the root repository's declared test corpus — `config/full_suite_manifest.tsv` (1251 entries after the
`#`-comment header) — plus a live sample run per type. Mandate: §11.4.27(B) / §11.4.169 (15 required types).

Anti-bluff posture: every "runs" claim below cites a **real captured exit code** from a **real sample
execution**. A type is never marked covered because a file exists. Types that could not be executed are marked
NOT RUN with the reason, and are never presented as covered.

Evidence reused (not re-run from scratch): `/tmp/v74_p2_exec.tsv`, `/tmp/v74_p2_exec.out`, `/tmp/v74_p2_logs/`.

---

## 1. Per-type coverage table

`manifest` = entries in `config/full_suite_manifest.tsv` matching the type. `sample` = the concrete file actually
executed here. `exit` = the real captured exit code.

| # | Type | manifest | sample executed | exit | verdict |
|---|------|---------:|-----------------|-----:|---------|
| 1 | unit | 7 | `tests/toon/test_unit.py`, `tests/sync/test_unit.py` | 0, 0 | **COVERED** — runs, passes |
| 2 | integration | 5 | `tests/toon/test_integration.py` | 0 | **COVERED** — runs, passes (3s) |
| 3 | e2e | 4 | `tests/install/test_e2e.sh` | 1 | **COVERED, RED** — real defect, see §2.1 |
| 4 | full-automation | 14 | `tests/layout/run_all.sh` | 124 | **COVERED** — TIMEOUT, see §2.2 |
| 5 | security | 20 | `tests/security/test_forge_branch_protect.sh` | 0 | **COVERED** — runs, passes (51s) |
| 6 | ddos | 1 | `tests/security/test_ddos_resilience.sh` | 0 | **COVERED** — runs, passes |
| 7 | scaling | 1 | `tests/scaling/test_parallel_scaling.sh` | 0 | **COVERED** — runs, passes (17s) |
| 8 | chaos | 12 | `scripts/issue_sync/tests/test_transport_chaos.py` | 0 | **COVERED** — runs, passes |
| 9 | stress | 5 | `tests/install/test_stress_perf.sh` | 124 → **0** | **COVERED** — timeout was budget-only, see §2.3 |
| 10 | performance | 6 | `tests/toon/test_perf.py` | 0 | **COVERED** — runs, passes |
| 11 | ui | 2 | `tests/wizard_ui/test_ui.sh` | 0 | **COVERED** — runs, passes |
| 12 | ux | **0** | `tests/jev_live/run_matrix.sh --only ux` | 1 | **EXISTS + RUNS, unregistered**, see §3.1 |
| 13 | benchmarking | **0** | `scripts/bench/retrieval_bench.py --help` | 2 | **NOT RUN** — no golden input, see §3.2 |
| 14 | Challenges | **0** | `submodules/containers/challenges/scripts/ux_end_to_end_flow_challenge.sh` | 0 | **SUBmodule only, SKIP**, see §3.3 |
| 15 | HelixQA | **0** | — | not run | **ZERO — absent**, see §3.4 |

Summary: **11 of 15 types are genuinely covered by an executed sample. 1 runs but is unregistered (ux). 1 is
unrunnable without absent inputs (benchmarking). 1 exists only inside a submodule and my sample merely
SKIPped (Challenges). 1 is entirely absent (HelixQA).**

---

## 2. The measured failures

### 2.1 e2e — `exit=1`: a REAL defect, deterministic, and it is the installer contradicting itself

The suite reports `e2e: PASS 30 FAIL 1`. The single failing assertion:

```
FAIL curl|bash update exit 0 (expected [0] got [5])
```

**Deterministic, not flaky:** three consecutive runs produced byte-identical logs
(`/tmp/v74_p2_logs/e2e_test_e2e.sh.log`, `e2e_run2.log`, `e2e_run3.log`; `diff` = identical).

**Not the no-push guard.** A decisive probe (`/tmp/e2e_update_probe.sh`, replicating test_e2e.sh's exact
ADD→advance→UPDATE sequence over HTTP + `curl | bash`) captured the installer's own error text, which the test
discards:

```
[update-constitution] gitlink staged in the project; review and commit it yourself (never pushed by this script)
  release shim created: <p1>/scripts/release.sh -> ../submodules/constitution/scripts/release/release_all.sh
[constitution] ERROR: verify: status_only_expected_paths FAILED
[constitution] ERROR: unexpected changed paths: scripts/
UPDATE rc=5
```

Reflog `^update by push` counts on `refs/remotes/*` were **0 before and 0 after** the run, for both the project
and the submodule — so `S_PUSHED` never fired and the installer never pushed (it contains no push invocation at
all; `grep` finds 0 real `git push` calls). Exit 5 comes from the other arm: `vrc=5`.

**Root cause.** On the UPDATE path the installer creates its release shim at `<root>/scripts/release.sh`. Its
own strict verifier allow-list does not include that path (`scripts/install_constitution.sh:1943`):

```bash
case "$p" in .gitmodules|"$HI_SUB"|CLAUDE.md|AGENTS.md|GEMINI.md|QWEN.md) continue ;; esac
```

`scripts/` is absent from that list, so the path the installer *itself* just created is classified
`unexpected` → `status_only_expected_paths FAILED` → `vrc=5` → `exit 5`.

The discriminator for why the ADD case passes and the UPDATE case fails is `strict`
(`install_constitution.sh:2241`, default `1`): `add.out` contains **no** "release shim created" line, while
`upd.out` does — the shim is first created on the UPDATE path, where the strict check is active. Under
`strict=0` the same path is only `info`, which is why no other case trips it.

**Why this is a defect and not an environment artifact.** The work was done correctly — verified independently
in the same probe: submodule fast-forwarded to the target tag, `gitlink == submodule HEAD` (`db1f38ab…` both),
`submodule status --porcelain` empty. Only the reported exit status is wrong. A first update of any consumer
project that lacks the shim therefore returns failure while succeeding — a §11.4.1-class wrong-FAIL, and it
would make every consumer's documented update path look broken.

**Same root cause, second surface.** The longer full-automation run
(`/tmp/v74_p2_logs/fullauto_update_runall.log`) fails repeatedly with the identical pollution:

```
FAIL sig_sweep(A/TERM@34): status is only the user's change
     (expected [ M shared.txt|] got [ M shared.txt|?? scripts/release.sh|])
```

So one untracked-shim defect corrupts two independent suites. Fixing the allow-list / shim placement resolves
both.

### 2.2 full-automation — `exit=124`: timeout, insufficient budget (not a pass, not a defect)

`/tmp/v74_p2_logs/fullauto_layout_runall.log` ends mid-suite: 5 sub-tests completed, all
`rc=0` with `PASS=49/45/53/13/23 FAIL=0`, then the log truncates. The 200 s cap cut the run off. This is
**INCONCLUSIVE**, not a pass — the suite never reached a verdict. Treating it as green would be exactly the
absence-of-error PASS §11.4/§11.4.1 forbids.

### 2.3 stress — `exit=124`: **correcting the earlier capture** — it PASSES

The earlier table recorded `stress exit=124 TIMEOUT 201s`. That was a **budget artifact, not a failure**. A
longer-budget rerun by the previous worker is present and conclusive:

```
tests/install/test_stress_perf.sh  →  stress_perf: PASS 12 FAIL 0     exit=0
```
(`/tmp/v74_p2_logs/stress_long.log`, `/tmp/v74_p2_logs/stress_long.rc` = `exit=0`)

The 50-iteration stress block alone consumes ~139 s plus a peak-RSS measurement, so 201 s truncates it
mid-run — the truncated log ends at the RSS step. **stress is COVERED and PASSING**; only the timeout budget
was wrong.

Observation while reading that log (out of scope here, flagged not fixed): the truncated run's teardown emits
`safe_rm_rf: REFUSED (all) — protected list has no absolute entry: .../scripts/lib/protected_paths.list`.
That is a §11.4.287-adjacent signal worth its own item; it does not affect the verdict above because the
longer run completed and cleaned up.

---

## 3. Zero-coverage types and whether that is legitimate (§11.4.3 requires a reason)

### 3.1 ux — manifest 0, but a real UX harness EXISTS and RUNS → **NOT legitimate**

`tests/jev_live/run_matrix.sh --only ux` executed 3 UX-tagged checks: **1 PASS, 1 FAIL, 1 SKIP** (`exit=1`):

```
PASS ux  GATE-LOGIC  ux.status_snapshot   status text has title/Mode/Endpoints sections
FAIL ux  LIVE        ux.credits_line      remaining=-0.2 is NEGATIVE: the account is overspent
                                          (status flagged EXHAUSTED; top up OpenRouter)
SKIP ux  GATE-LOGIC  ux.session_banner    no detection record (auto/bootstrap test not in this selection)
```

The FAIL is an **environment/account** condition, not a product defect: the check asserts real OpenRouter
credits are numeric and not negative, and the account is genuinely overspent (`-0.2`, `EXHAUSTED`). The harness
is reporting reality correctly. The SKIP is an honest selection-scoped SKIP (§11.4.3), never a PASS.

Why this is not legitimate as "zero": the type is **absent from `config/full_suite_manifest.tsv`** while a
working harness with ux-tagged checks exists. That is a §11.4.27(B) registration gap — the type silently does
not run in the full suite. Remediation: register the ux checks in the manifest.

### 3.2 benchmarking — manifest 0, and no golden input in-tree → **NOT legitimate**

Two benchmark harnesses exist (`scripts/bench/retrieval_bench.py`, `scripts/lumen/lumen_verify.sh`) but both
**require a `--golden <file.json>`** and no such golden set exists anywhere in the root tree (searched; the only
`golden*` JSON hits are unrelated fastcycle fixtures). My attempt therefore ended at the usage guard:

```
$ python3 scripts/bench/retrieval_bench.py --help     → exit=0   (tool is real and executable)
$ python3 scripts/bench/retrieval_bench.py (no golden) → exit=2   (usage: --golden FILE must exist)
```

So benchmarking is **tooling-present, evidence-absent**: it cannot produce a verdict, and it is not in the
manifest. §11.4.260/§11.4.275 call for measured, reproducible benchmarking, so "no runnable benchmark" is a
gap, not an acceptable zero. `scripts/lumen/tests/test_lumen_verify.sh` is a *unit test of the harness*, not a
benchmark run, and does not satisfy the type.

### 3.3 Challenges — root repo 0; exists only in submodules → **NOT legitimate against §11.4.27(B)**

No `challenges/` directory exists at root. The only real Challenge banks are
`submodules/containers/challenges/` and `submodules/continuum/test/challenges/`. One sample was executed:

```
bash submodules/containers/challenges/scripts/ux_end_to_end_flow_challenge.sh  → exit=0
  [1/5] SKIP: CONTAINERS_BIN unset — SKIP-OK: #env-binary-missing
  === Containers UX Challenge: PASSED (SKIP-OK) ===
```

Honest reading: the Challenge **harness executes and is well-formed**, but my sample exited 0 through a
`SKIP-OK` path (§11.4.3 SKIP-with-reason) — it did **not** exercise the product. I therefore do not claim
Challenge coverage from this run; a `CONTAINERS_BIN`-bearing run is still owed. Separately, the manifest's one
`challenge` token hit (`cm_unchallenged_capability_blocks_release_mutation_test.sh`) is a **name collision** —
a gate mutation test, not a Challenge.

§11.4.27(B) requires the Challenges submodule to be fully incorporated with Challanges driving the project. A
root repository with zero Challenge entries in its own suite is a real gap.

### 3.4 HelixQA — entirely absent → **clear violation, zero legitimate reason**

No HelixQA directory, submodule, bank or session exists (searched to depth 4 for `*helixqa*`). The only related
artifact is `scripts/catalog-engine/lib/parse_helixqa.py`, a **parser** of HelixQA output that parses nothing in
this repo. §11.4.27(B) names HelixQA as a *required dependency submodule* with autonomous sessions executing
every registered test bank. Here the type has **no tests at all**, and no §11.4.3 reason exists for that absence
— this is the most serious of the four zero-coverage findings.

---

## 4. Findings ranked

1. **P1 — real defect (agent-fixable, two suites affected):** the installer's strict verifier rejects its own
   release shim (`scripts/release.sh`), so a *successful* first update exits 5. Causes e2e `exit=1` (30/1, fully
   deterministic) and the `sig_sweep ... ?? scripts/release.sh` FAILs in full-automation. Evidence: probe output
   + `install_constitution.sh:1943` allow-list.
2. **P1 — mandate gap:** HelixQA absent entirely (§11.4.27(B)); zero tests, no legitimate reason.
3. **P2 — mandate gap:** Challenges absent at root, present only in submodules; root suite has no Challenge.
4. **P2 — registration gap:** ux harness exists and runs but is not in the manifest, so the full suite never
   exercises UX.
5. **P3 — evidence gap:** benchmarking has harnesses but no golden inputs and no manifest row.
6. **P3 — measurement artifact (corrected, not a defect):** stress was never failing; only its timeout budget
   was too small. full-automation's 124 is likewise a truncated run and must be treated INCONCLUSIVE, not green.

## 5. What was NOT verified (honest boundary)

- No full-suite run; one sample per type (plus two unit samples). Coverage is per-type presence + one real
  execution, not a census of all 1251 manifest entries.
- full-automation never reached a verdict (timeout); its green/red status is UNCONFIRMED beyond the shim FAILs
  already observed in the longer log.
- Challenges: no sample exercised a real product path (SKIP-OK only).
- benchmarking: never executed a benchmark; only the usage guard was reached.
- The e2e fix is diagnosed but **not implemented** here — this document is a measurement, not a repair.
