# P4 — Close the HelixQA gap (§11.4.27(B))

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:05:17Z |
| Status | active |

## Table of contents

- [1. Was it reachable? YES — measured, not assumed](#1-was-it-reachable-yes-measured-not-assumed)
- [2. What was done](#2-what-was-done)
  - [2.1 Submodule incorporated (§11.4.27(B) / §11.4.31)](#21-submodule-incorporated-11427b-11431)
  - [2.2 helix-deps.yaml entry (and the gate that demanded it)](#22-helix-depsyaml-entry-and-the-gate-that-demanded-it)
  - [2.3 A REAL entry point registered (§11.4.27(B), §11.4.289)](#23-a-real-entry-point-registered-11427b-114289)
  - [2.4 A gate defect the incorporation EXPOSED, and its paired fix (§11.4.201(1) / §1.1)](#24-a-gate-defect-the-incorporation-exposed-and-its-paired-fix-1142011-11)
- [3. The REMAINING blocker — stated plainly](#3-the-remaining-blocker-stated-plainly)
  - [What incorporating it would require (the decision this mission does NOT take)](#what-incorporating-it-would-require-the-decision-this-mission-does-not-take)
- [4. §11.4.3 SKIP reason code recorded for this type](#4-1143-skip-reason-code-recorded-for-this-type)
- [5. Files changed](#5-files-changed)
- [6. Validation and residual findings](#6-validation-and-residual-findings)
- [7. Owed work (tracked, not silently dropped — §11.4.197 / §11.4.302)](#7-owed-work-tracked-not-silently-dropped-114197-114302)

**Summary (one sentence):** HelixQA **is reachable and is now incorporated** — declared in
`helix-deps.yaml`, checked out at `submodules/helixqa` at `618b8b4dc1f4f3cc1198d649c72364ef848caeb6`, with a
real entry point registered (`tests/helixqa/test_helixqa.sh`, measured `PASS=6 FAIL=0 SKIP=1`, exit **0**,
determinism IDENTICAL) — so the type moved off `SKIPPED` to an honest **PARTIAL**; the Go QA framework
itself still does not build here because its `go.mod` composes **eight own-org modules** through
`replace ../<name>` and seven of them are undeclared, which is the remaining blocker recorded below with the
exact command and its exact error.

## 1. Was it reachable? YES — measured, not assumed

The upstream repository exists and this host can read it:

```text
$ timeout 60 git ls-remote git@github.com:HelixDevelopment/HelixQA.git
618b8b4dc1f4f3cc1198d649c72364ef848caeb6	HEAD
ad8b12b157d5b63af5c843da29d53276ad8755a2	refs/heads/chore/flat-tool-submodules
fb4ad5317f3b7003222b544146d407fd49d39f4c	refs/heads/feature/helixllm-full-extension
3faf888f66642f19369333f419b28a7d494c33b8	refs/heads/feature/vision-no-bluff
29484c5b5188f0a1f132dae3b012a845d989847c	refs/heads/lava-pin/2026-06-08-android-executor
618b8b4dc1f4f3cc1198d649c72364ef848caeb6	refs/heads/main
0c3ec218ddff496fd2a19a0452efd6738ec931c0	refs/heads/master
… (tags too)
---EXIT:0
```

**Before this change it was neither declared nor present** (§11.4.6, two measured probes):

```text
$ grep -in "helixqa" .gitmodules
(no output) — exit 1
$ find . -maxdepth 4 -iname "*helixqa*" -not -path "./.git/*"
./scripts/catalog-engine/lib/parse_helixqa.py
./docs/scripts/parse_helixqa.md
$ ls submodules/
MVT agentic-validation anti_bluff … wave-dpctf        # no helixqa
```

So the gap was an **INCORPORATION** gap, not a missing/private upstream — exactly as
`docs/notes/test-type-coverage.md` row 15 had already recorded before this change.

## 2. What was done

### 2.1 Submodule incorporated (§11.4.27(B) / §11.4.31)

```text
$ git submodule add git@github.com:HelixDevelopment/HelixQA.git submodules/helixqa
Cloning into '/home/milosvasic/Projects/constitution/submodules/helixqa'...
---EXIT:0
$ git ls-files -s submodules/helixqa
160000 618b8b4dc1f4f3cc1198d649c72364ef848caeb6 0	submodules/helixqa
$ cat .gitmodules | tail -3
[submodule "submodules/helixqa"]
	path = submodules/helixqa
	url = git@github.com:HelixDevelopment/HelixQA.git
```

The checkout has **no nested `.gitmodules`** (`git ls-files .gitmodules` → empty), so it neither nests nor
duplicates the canon (§11.4.28(C)); its own three dependencies live in its own tracked `helix-deps.yaml`.

### 2.2 helix-deps.yaml entry (and the gate that demanded it)

The manifest-presence gate named the omission precisely **before** the entry existed:

```text
$ bash scripts/gates/cm_helix_deps_manifest_present.sh
FAIL	.	root	undeclared own-org submodule submodules/helixqa (git@github.com:HelixDevelopment/HelixQA.git): add a deps entry for it
VERDICT: FAIL (pass=1 fail=1 blind=10 skip_third_party=17 known=0)
---EXIT:1
```

Entry added (`layout: grouped`, matching every other `submodules/*` engine):

```yaml
  - name: helixqa
    ssh_url: git@github.com:HelixDevelopment/HelixQA.git
    ref: 618b8b4dc1f4f3cc1198d649c72364ef848caeb6   # pinned sha = the recorded gitlink; origin/main tip (2026-12-06)
    why: "§11.4.27(B) HelixQA QA-orchestration framework …"
    layout: grouped
```

Both deps gates after the entry:

```text
$ bash scripts/gates/cm_helix_deps_manifest_present.sh
PASS	submodules/helixqa	leaf	tracked, well-formed helix-deps.yaml
VERDICT: BLIND (pass=2 fail=0 blind=10 skip_third_party=17 known=0)     # exit 2 — BLIND comes from the ten
                                                                       # submodules that are not checked out
                                                                       # in this clone (pre-existing)
$ bash scripts/gates/cm_helix_deps_ref_matches_gitlink.sh
✅ MATCH  helixqa: ref 618b8b4dc1f4f3cc1198d649c72364ef848caeb6 == gitlink 618b8b4dc1f4 (submodules/helixqa)
```

The `ref_matches_gitlink` gate still exits 1 on this clone, for **two pre-existing drifts unrelated to this
change** — `claude_toolkit: ref 0f2101c != gitlink 9a9b494f52b4` and
`design-toolkit: ref bfad9dc != gitlink e5fee6c660b9`. Reported, not touched (§11.4.293 scope discipline).

### 2.3 A REAL entry point registered (§11.4.27(B), §11.4.289)

`tests/helixqa/test_helixqa.sh` (one manifest row: `sh entry default bash -`) drives the **real**
submodule — no stub, no fabricated provider, no re-implemented logic:

| assertion | what it proves | how |
| --- | --- | --- |
| `helixqa.pin` | the thing under test is the pinned thing | child `git rev-parse HEAD` == the parent's recorded gitlink |
| `helixqa.scanner_selftest` | HelixQA's own anti-bluff scanner works | `submodules/helixqa/scripts/anti-bluff/tests/run-fixtures.sh` — 7 fixtures, real exit code, run twice |
| `helixqa.control_needle` | the run was not blind | exactly 7 fixture verdicts **and** the string `Scanner self-test PASSED` (§11.4.201(7)(b)) |
| `helixqa.determinism` | the measurement repeats | two runs, identical `fixture⇥verdict` signature (§11.4.50) |
| `helixqa.mutation` | the self-test is NOT a rubber stamp | a **copy** of `lib/go.sh` neutered to `scan_go() { :; }` in scratch → the self-test must exit non-zero with `Scanner self-test FAILED` (§1.1) |
| `helixqa.host_power_guard` | HelixQA's CONST-033 host-safety guard works | `scripts/host-power-management/check-no-suspend-calls.sh` → exit 0 |
| `helixqa.go_build` | the framework builds — **only when it can** | `go build ./...` if all eight `replace` targets carry a `go.mod`; otherwise SKIP `topology_unsupported` |

Measured run (verbatim, 2026-12-06):

```text
$ bash tests/helixqa/test_helixqa.sh
PASS helixqa.pin the checkout is at the recorded gitlink 618b8b4dc1f4
PASS helixqa.scanner_selftest the real anti-bluff scanner self-test exited 0 on both runs
PASS helixqa.control_needle the self-test really reported all 7 fixture verdicts and 'Scanner self-test PASSED'
PASS helixqa.determinism two runs produced identical fixture verdict signatures (7 fixture(s))
PASS helixqa.mutation the neutered scanner copy exited 1 with 'Scanner self-test FAILED' — the self-test genuinely catches a silent scanner (§1.1)
PASS helixqa.host_power_guard CONST-033 found no host-level power-state call site in the checkout (exit 0)
SKIP helixqa.go_build the Go QA framework is NOT buildable in this hub: go.mod replace targets absent — challenges doc_processor llm_orchestrator llm_provider llms_verifier/llm-verifier security vision_engine (reason topology_unsupported: the required sibling-module topology is absent, §11.4.3/§11.4.69; never a FAIL — the code is healthy, §11.4.1)
helixqa: PASS=6 FAIL=0 SKIP=1 determinism=IDENTICAL
---EXIT:0
```

The declared-dependency-absent path is real too (a root with no `submodules/helixqa`):

```text
SKIP helixqa.submodule submodules/helixqa is not checked out — git submodule update --init submodules/helixqa (reason topology_unsupported: …)
helixqa: PASS=0 FAIL=0 SKIP=1 determinism=n/a
---EXIT:77
```

### 2.4 A gate defect the incorporation EXPOSED, and its paired fix (§11.4.201(1) / §1.1)

Registering the row turned `tests/test_type_coverage.sh` red on a **healthy** tree. Its
dependency-submodule probe fired unconditionally:

```text
$ bash tests/test_type_coverage.sh          # immediately after the row landed, before the fix
HelixQA                 1  SKIPPED  DRIFT
  submodule             -  present  NOTE
DRIFT: 3 disagreement(s)
  - HelixQA: document records 0 row(s) but the manifest measures 1        <- real, stale doc (fixed)
  - HelixQA: recorded SKIPPED but the manifest now has 1 row(s)           <- real, stale doc (fixed)
  - HelixQA: submodule probe changed to 'present' — it is now available … <- FALSE POSITIVE
---EXIT:1
```

The probe's own message says the type “can and must move off SKIPPED”; once it HAS, a present submodule is
the expected state, and failing there is exactly the false-positive refusal §11.4.201(1) forbids. The probe
now fires **only while the matrix still records that type SKIPPED**. Paired mutation
`tests/gates/test_type_coverage_probe_mutation_test.sh` (its own manifest row, `override: tier:` with
measured 1001/994/1075 ms so it stays in the default suite):

```text
$ bash tests/gates/test_type_coverage_probe_mutation_test.sh
PASS case_drift_fires a present submodule with a still-SKIPPED matrix fails the gate (exit 1, reason printed)
PASS case_registered_is_green a present submodule with a registered PARTIAL type passes the gate (exit 0, OK needle)
PASS case_mutation_applied the gate with the conditional removed FAILS the registered fixture (exit 1) — the conditional is load-bearing
cases: PASS=3 FAIL=0
---EXIT:0
```

After doc re-measurement the gate is green and deterministic:

```text
$ bash tests/test_type_coverage.sh
Challenges              0  SKIPPED  ok
HelixQA                 1  PARTIAL  ok
  submodule             -  present  NOTE
TOTALS: rows=1255 runall=14  COVERED=13 PARTIAL=1 SKIPPED=1 types=15
OK: measured reality matches the recorded §11.4.27 test-type matrix
---EXIT:0     (two consecutive runs byte-identical)
```

## 3. The REMAINING blocker — stated plainly

HelixQA is a **Go** QA-orchestration framework (`module digital.vasic.helixqa`). Its `go.mod` composes
eight own-org modules through a `replace` block pointing at **sibling** directories:

```text
$ sed -n '/^replace/,/^)/p' submodules/helixqa/go.mod
replace (
	digital.vasic.challenges => ../challenges
	digital.vasic.containers => ../containers
	digital.vasic.docprocessor => ../doc_processor
	digital.vasic.llmorchestrator => ../llm_orchestrator
	digital.vasic.llmprovider => ../llm_provider
	digital.vasic.llmsverifier => ../llms_verifier/llm-verifier
	digital.vasic.security => ../security
	digital.vasic.visionengine => ../vision_engine
)
```

Because the submodule lives at `submodules/helixqa`, those `../<name>` paths resolve to
`submodules/<name>`. Measured:

```text
$ cd submodules/helixqa && go build ./...
cmd/helixqa/main.go:31:2: digital.vasic.challenges@v0.0.0 (replaced by ../challenges): reading ../challenges/go.mod: open /home/milosvasic/Projects/constitution/submodules/challenges/go.mod: no such file or directory
pkg/autonomous/playwright_executor.go:13:2: digital.vasic.challenges@v0.0.0 (replaced by ../challenges): reading ../challenges/go.mod: open /home/milosvasic/Projects/constitution/submodules/challenges/go.mod: no such file or directory
pkg/autonomous/coordinator.go:15:2: digital.vasic.challenges@v0.0.0 (replaced by ../challenges): reading ../challenges/go.mod: open /home/milosvasic/Projects/constitution/submodules/challenges/go.mod: no such file or directory
… 68 error lines in total, ALL naming ../challenges
---EXIT:1
```

Honest detail (§11.4.6 / §11.4.273): the toolchain **stops at the first unresolvable module**, so the error
names only `../challenges` even though eight targets are declared. That is why the test's presence probe
reads the `replace` block from `go.mod` instead of inferring from the error text, and why it reports all
seven missing targets rather than one.

Measured state of each declared target today (`-f <dir>/go.mod`):

| target (`submodules/…`) | present? |
| --- | --- |
| `containers` | **yes** — `module digital.vasic.containers` (a plain source copy: no `.git`, which is why the deps gates report it `BLIND`) |
| `challenges` | no |
| `doc_processor` | no |
| `llm_orchestrator` | no |
| `llm_provider` | no |
| `llms_verifier/llm-verifier` | no |
| `security` | no |
| `vision_engine` | no |

### What incorporating it would require (the decision this mission does NOT take)

§11.4.28(C)/§11.4.31 require every dependency of a submodule to live **flat at the project root** — here
`submodules/<name>` — never nested inside the engine. To make the Go framework (and therefore any
autonomous HelixQA session that needs the `helixqa` binary) buildable, all eight must be declared and
checked out flat. Concretely:

1. **Operator decision** (§11.4.66) — eight further own-org submodules in the constitution hub is a
   footprint/architecture call, not a repair. Recommended scope split: `challenges` first (it is also the
   `Challenges` test type's missing dependency, row 14 of the matrix, so one incorporation closes **two**
   §11.4.27 gaps), then the other seven.
2. For each: `git submodule add <ssh_url> submodules/<name>` + a `helix-deps.yaml` entry with the recorded
   gitlink as `ref` + `layout: grouped`.
3. Re-run `cm_helix_deps_manifest_present.sh` and `cm_helix_deps_ref_matches_gitlink.sh` (expect PASS once
   every own-org engine is a real checkout — today ten are `BLIND` because they are absent or plain copies).
4. Then `helixqa.go_build` self-upgrades from SKIP to a real `go build ./...` PASS/FAIL with no test change,
   and the matrix row 15 can move from PARTIAL to COVERED once an autonomous HelixQA session is also run.

## 4. §11.4.3 SKIP reason code recorded for this type

**`topology_unsupported`.**

Recorded in the test's own SKIP line, in the manifest row note, and in the matrix
(`docs/notes/test-type-coverage.md` row 15). Rationale against the closed set of §11.4.69 — the code is
chosen by what is actually absent, not by convenience:

| candidate | verdict |
| --- | --- |
| **`topology_unsupported`** | **CHOSEN** — the required *component topology* (the eight sibling Go modules the module graph composes) is absent. This is the same code the repo already uses for an absent execution environment (`tests/scaling/test_parallel_scaling.sh`: `reason=missing_tool:python3 topology_unsupported`). |
| `artifact_not_yet_built` | REJECTED — says only “not built yet”, i.e. it hides the cause and implies a build alone would fix it. The build cannot succeed until the dependencies are declared, so it under-describes the precondition. |
| `feature_disabled_by_config` | REJECTED — nothing is disabled by a feature toggle; the components are simply not present. |
| `hardware_not_present` | REJECTED — this is not a hardware condition (§11.4.6: naming it would be a misstatement). |
| `network_unreachable_external` | REJECTED — the upstream was reached successfully in §1. |
| `operator_attended` | REJECTED — no human is needed; the missing piece is a declaration. |
| `geo_restricted` | REJECTED — unrelated. |

The type-level disposition is **PARTIAL** (not SKIPPED): one real entry point runs and passes, one leg
skips. `PARTIAL` is the gate's own recorded middle for exactly this state.

## 5. Files changed

| file | change |
| --- | --- |
| `.gitmodules` | `[submodule "submodules/helixqa"]` added |
| `submodules/helixqa` | gitlink `618b8b4dc1f4f3cc1198d649c72364ef848caeb6` |
| `helix-deps.yaml` | `helixqa` entry (`ssh_url`, `ref`, `why`, `layout: grouped`) |
| `tests/helixqa/test_helixqa.sh` | new — the real §11.4.27(B) entry point (7 assertions) |
| `tests/gates/test_type_coverage_probe_mutation_test.sh` | new — §1.1 paired mutation for the probe fix |
| `config/full_suite_manifest.tsv` | 2 rows added (the two files above) |
| `tests/test_type_coverage.sh` | probe drift made conditional on a still-SKIPPED matrix |
| `docs/testing/test_type_coverage.md` | edge-case table, internal behaviour, last-verified (§11.4.18) |
| `docs/notes/test-type-coverage.md` | row 15 → PARTIAL, tally, still-open, manifest rows, probe note, Revision 4 |
| `docs/guides/full_suite_runner_guide.md` | census block regenerated by `--sync-guide` (generated, 1 line) |
| `docs/mission/v74/P4_helixqa_gap.md` | this document |

## 6. Validation and residual findings

```text
bash tests/helixqa/test_helixqa.sh                                  -> exit 0  (PASS=6 FAIL=0 SKIP=1, determinism IDENTICAL)
bash tests/gates/test_type_coverage_probe_mutation_test.sh          -> exit 0  (3/3 cases)
bash tests/test_type_coverage.sh                                    -> exit 0  (HelixQA 1 PARTIAL ok; runs byte-identical)
bash scripts/gates/cm_helix_deps_manifest_present.sh                -> exit 2  BLIND, PASS for submodules/helixqa, fail=0
bash scripts/gates/cm_helix_deps_ref_matches_gitlink.sh             -> exit 1  helixqa ✅ MATCH; 2 PRE-EXISTING drifts
bash scripts/run_full_suite.sh --verify-manifest                    -> exit 3  11 problems, ALL pre-existing
```

- `--verify-manifest` was **already red before this change** and stays red with the *same* eleven
  “census file without manifest row” problems (measured: 11 before my rows, 12 with my rows + a stale guide
  block, 11 after `--sync-guide`; none of the eleven names a file this change touches). Control needle:
  `grep helixqa` over the problem list → **0**.
- `cm_helix_deps_ref_matches_gitlink.sh` DRIFTs on `claude_toolkit` and `design-toolkit` — pre-existing, not
  fixed here (§11.4.293: stay inside the issue's context; report, don't sprawl).
- **Concurrent writer observed:** during this task `scripts/workable-items/{intake_lint,remint_ids,secret_canon}.py`
  were modified in the same working tree by another session (mtimes 00:59:53 / 01:00:22 / 01:00:28). None of
  those edits are mine and none are touched by this change; the orchestrator should expect them in
  `git status`.
- Not claimed: any autonomous HelixQA QA **session**, any Vision pass, any bank execution — those need the
  built binary and the eight dependencies (§3). The type is PARTIAL for exactly that reason.

## 7. Owed work (tracked, not silently dropped — §11.4.197 / §11.4.302)

1. Decide (operator, §11.4.66) whether to declare the eight HelixQA `replace` targets flat under
   `submodules/`; if yes, `challenges` first — it closes matrix row 14 (`Challenges`) as well.
2. After that, promote matrix row 15 from PARTIAL to COVERED with an autonomous-session entry point
   (bank execution) as the second registered row.
3. Fix the two pre-existing `helix-deps.yaml` ref drift entries (`claude_toolkit`, `design-toolkit`).
4. Row the eleven pre-existing census files that lack manifest rows (they make `--verify-manifest` exit 3
   for the whole suite).
