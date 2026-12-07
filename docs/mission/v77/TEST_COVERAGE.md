# v77 Phase 1 — test-type coverage, smallest detail (§11.4.27 / §11.4.169 / §11.4.289)

**Revision:** 1
**Last modified:** 2026-12-07T12:49:30Z
**Status:** active
**Author:** worker subagent (Phase 1 discovery)

Read-only audit apart from the two deliverables it wrote:
`docs/mission/v77/TEST_COVERAGE.tsv` and this file. Every verdict labelled
**MEASURED-BY-ME** was produced by a command run in this session; everything else is
labelled **RECORDED** and names who recorded it. No verdict is asserted that this
session did not produce (§11.4.6 / §11.4.262).

## 1. The gate, run first and quoted verbatim

Command: `bash tests/test_type_coverage.sh` (exit 0), 2026-12-07.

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
TOTALS: rows=1419 runall=14  COVERED=13 (unproven=0) PARTIAL=2 SKIPPED=0 types=15
OK: measured reality matches the recorded §11.4.27 test-type matrix (every manifest path exists; every COVERED type is proven by a mutation test or an observed-RED record)
```text

So the recorded state is **COVERED=13, PARTIAL=2 (full-automation, HelixQA), SKIPPED=0** —
the same shape the mission brief carried in. The gate is honest about what it proves: it
proves every manifest path exists and every COVERED type has a *proof artefact* (a paired
§1.1 mutation test, opened not trusted). It does **not** prove the type's tests ran and
passed on any given tree, and it does not model `tier`.

## 2. What the gate's row counts actually count

`config/full_suite_manifest.tsv` (1419 data rows) has columns
`path kind class tier runner covered_by note`, with `class ∈ {entry, member, fixture, excluded}`
and `tier ∈ {default, heavy}`. The runner's own census line (from `--list`) agrees with an
independent census I ran over `git ls-files`:

```text
census: go/entry=5 js/entry=5 js/excluded=5 py/entry=44 py/excluded=51 py/fixture=24 py/member=37 runall/entry=13 runall/excluded=1 sh/entry=659 sh/excluded=43 sh/fixture=124 sh/member=408 total=1419
```text

Entry rows: 5+5+44+13+659 = **726** — matching `awk '$3=="entry"'` at 726. A second,
independent census over tracked files (test-named files under `tests/` or `*/tests/`,
`fixtures/` excluded) reproduced the gate's MEASURED column exactly for all eleven
token-attributed types (7, 5, 5, 2, 2, 12, 6, 7, 2, 3, 2), which is the control needle for
this section: the gate's numbers are real file counts, not carrier matches.

Two row-count caveats measured here:

- **security 24 ≠ 24 tests.** 7 of the 24 rows are `fixtures/` rows
  (`fixtures/bin/curl`, `fixtures/bin/gh`, `fixtures/bin/gitleaks`, `fixtures/fake_gh.py`,
  `fixtures/fake_gitleaks.py`, `fixtures/fake_gitleaks_detect.py`, `fixtures/forge_fixture.py`).
  Real security test files = **17** (`tests/security/test_*.sh`).
- **ddos rows live inside `tests/security/`**, so the same two files are counted once under
  `security` and once under `ddos`.

## 3. Does each type actually run by default? (measured plan, not assumed)

The default plan cannot be read from the runner directly at HEAD — see §6, finding F3. I
measured it by running the real planner (`scripts/full_suite/run_full_suite.py`) from a
**/tmp copy patched only with the one missing `global rotate_heavy` declaration**, with
`--root` pointing at this repository, in `--list` mode:

```text
HEAVY-ROTATION: enabling 20 of 358 heavy gate-mutation unit(s) (cursor -> 20); full coverage over ceil(358/20) runs. The default set remains PARTIAL by construction -- this bounds the gap, it does not close it.
```text

| Plan | RUN units | SKIPPED-heavy |
| --- | --- | --- |
| default (no `--include-heavy`) | 612 | 486 |
| `--include-heavy` | 912 | 0 |

Entry rows never invoked in **either** plan: **0** (726 entry rows, all 726 appear as RUN
under `--include-heavy`). 10 of the 293 `entry`+`default` rows are absent from the default
plan **by design** — they are `runall-members` aggregates whose members run alone instead
(`tests/{extensions,install,jev,pi-constitution,prompts,sync,update,decisions}/run_all.sh`,
`scripts/{fastcycle,mechanical}/tests/run_all.sh`). So there is no *declared-but-never-invoked*
entry row; the gap is in the `tier` dimension, not the existence dimension.

`tier` is the decisive column, and it is invisible to the coverage gate:

| type | default RUN units | verdict |
| --- | --- | --- |
| unit | 6 | runs by default |
| integration | 4 | runs by default |
| e2e | 3 | runs by default (members; the type's only `entry` row is heavy) |
| full-automation | 5 (`runall-whole`) | runs by default |
| security | 11 of 17 entries | runs by default |
| ddos | 1 | runs by default |
| scaling | 1 | runs by default |
| chaos | 1 of 12 rows | runs by default (the rest heavy) |
| stress | 1 (the mutation meta-test) | runs by default |
| **performance** | **0** | **never runs in a default run** |
| **benchmarking** | **0** | **never runs in a default run** |
| ui | 3 | runs by default |
| ux | 2 | runs by default |
| Challenges | 2 | runs by default |
| HelixQA | 1 | runs by default |

Verbatim from the measured default plan for the two zero-row types:

```text
SKIPPED-heavy tests/bench/test_retrieval_benchmark.sh  (heavy_excluded)
SKIPPED-heavy tests/bench/test_benchmarking_mutations.sh  (heavy_excluded)
SKIPPED-heavy tests/perf/test_perf_mutations.sh  (heavy_excluded)
SKIPPED-heavy tests/toon/test_perf.py  (heavy_excluded)
SKIPPED-heavy tests/sync/test_perf.sh  (heavy_excluded (member of tests/sync/run_all.sh))
SKIPPED-heavy tests/install/test_stress_perf.sh  (heavy_excluded (member of tests/install/run_all.sh))
SKIPPED-heavy tests/pi-constitution/test_stress_perf.sh  (heavy_excluded (member of tests/pi-constitution/run_all.sh))
SKIPPED-heavy tests/prompts/test_rotate_stress_perf.sh  (heavy_excluded (member of tests/prompts/run_all.sh))
```text

This is the still-open half of the known gap from the mission brief. The gap moved, it did
not close: rows for `performance` and `benchmarking` now exist in the manifest (7 and 2),
so the *existence* half was fixed; but **every one of those 9 rows is `tier=heavy`**, so a
default full-suite run still executes **zero** performance units and **zero** benchmarking
units. `scripts/run_full_suite.sh` documents this outcome as verdict
`5 PARTIAL-DEFAULT-SET` ("default set clean, heavy units NOT run") — i.e. the default run is
green **by construction** on exactly the two types the mission cares about.

## 4. The benchmarking RED, verified first-hand

Command: `bash tests/bench/test_retrieval_benchmark.sh` (heavy tier, run directly).
**Exit 1, 462 s.** Output, verbatim:

```text
PASS benchmarking.bench_exit the harness reached a verdict (rc=1, 3 repeat(s), 462s)
FAIL benchmarking.determinism the 3 repeat(s) DIVERGED (or never ran) — a non-deterministic measurement is not evidence
PASS benchmarking.table_complete the results table holds 21 row(s) = 7 question(s) x 3 route(s) (control needle)
PASS benchmarking.grep_ground_truth grep+read found the gold answer on all 7 question(s)
PASS benchmarking.codegraph_floor CodeGraph answered 4 question(s) (floor 3)
PASS benchmarking.lumen_reported the Lumen route reported a verdict for all 7 question(s) (blocked=7 — BLOCKED is a reported non-measurement, never a miss)
#   grep       questions=7 calls=14 bytes=5968952 est_tokens=1492238 hit=7 miss=0 empty=0 error=0 blocked=0
#   codegraph  questions=7 calls=7 bytes=28550 est_tokens=7137 hit=4 miss=2 empty=1 error=0 blocked=0
#   lumen      questions=7 calls=7 bytes=0 est_tokens=0 hit=0 miss=0 empty=0 error=0 blocked=7
benchmarking: PASS=5 FAIL=1
# evidence kept for the failing run: /mnt/DATA7TB/claude-tmp/test-bench.jW8KOC
```text

**The exact failing assertion** is `tests/bench/test_retrieval_benchmark.sh:133`:

```bash
  fail "benchmarking.determinism the $N repeat(s) DIVERGED (or never ran) — a non-deterministic measurement is not evidence"
```text

It fires because the harness (`scripts/bench/retrieval_bench.py`) exits non-zero when the
three repeats' canonical hashes differ. Measured per-repeat hashes and the differing cells,
from the retained evidence:

```text
repeat 1/3 canonical=4a28cd3b2350e508
repeat 2/3 canonical=a95a270a2fb2c09f
repeat 3/3 canonical=ee8bda0e70f60131
determinism: DIVERGED (n=3, canonical=4a28cd3b2350e508)
```text

```text
--- diff results.rep1.tsv results.rep2.tsv
14c14
< S2  structural  py  grep  HIT  2  190346  47586  top=AGENTS.html(+read=capped)
> S2  structural  py  grep  HIT  2  191417  47854  top=AGENTS.html(+read=capped)
17c17
< S3  structural  sh  grep  HIT  2  290618  72654  top=AGENTS.html(+read=capped)
> S3  structural  sh  grep  HIT  2  291344  72836  top=AGENTS.html(+read=capped)
20c20
< S4  structural  py  grep  HIT  2  195815  48954  top=AGENTS.html(+read=capped)
> S4  structural  py  grep  HIT  2  196873  49218  top=AGENTS.html(+read=capped)
--- diff results.rep2.tsv results.rep3.tsv
2c2
< M1  semantic  py  grep  HIT  2  4920311  1230078  top=AGENTS.html(+read=capped)
> M1  semantic  py  grep  HIT  2  4927263  1231816  top=AGENTS.html(+read=capped)
```text

Root cause of the divergence, as far as this session measured it:

1. Only the **grep route's `bytes` column** (and its derived `est_tokens`) differs between
   repeats. Verdicts, `calls`, and both other routes are byte-identical across all three
   repeats; wall seconds are explicitly excluded from the canonical hash
   (`wall_seconds (excluded from the canonical hash)`).
2. `bytes` for the grep route is `len(rg output)` over the **whole live project tree**
   (`route_grep` builds `["rg", …, "-e", q["grep"], "."]`). The harness decontaminates only
   its **own** output directory (`-g !<rel-out>/**`, §11.4.201(10)).
3. During this run (13:33–13:41 local, 462 s) **89 files under the project changed**, including
   files written by concurrent agents of this same wave:
   `docs/mission/v77/{WORK_INVENTORY,REQUIREMENTS,ANCHORS…}.{md,tsv}`, `docs/findings/verification_v76.md`,
   `docs/mission/v76/TRIAGE.md`, logo renders under `docs/qa/logo-2026-12-04/`, `.codegraph/codegraph.db-shm`,
   and 60+ `.ruff_cache` entries. Those writes land inside the tree `rg` searches, so the same
   query returns a different payload each repeat (e.g. S2: 190 346 → 191 417 → 192 586 bytes,
   monotonically increasing as siblings write).

Honest boundary: this shows the measurement is **not reproducible on a tree that other agents
are writing to**. Whether the canonical hash would also diverge on a frozen tree (a genuine
harness non-determinism) is **UNCONFIRMED** — I did not freeze the tree, and freezing it would
have meant copying the repository. What is proven is narrower and sufficient for the finding:
the `benchmarking` type's only default-eligible instrument cannot produce a canonical hash on
a live, concurrently-edited tree, and the type does not run at all in a default run.

Also measured, and relevant: the Lumen route is **BLOCKED for 7 of 7 questions** (0 bytes,
0 tokens) — one third of the benchmark's declared matrix contributes no measurement, and the
codegraph route MISSes 2 + is EMPTY on 1, so the reported 4-of-7 structural recall is the
whole live signal the type currently carries.

## 5. Per-type verdicts I produced (everything else is NOT-RUN-BY-ME)

| type | command | result |
| --- | --- | --- |
| unit | `python3 tests/toon/test_unit.py` | rc=0, `unit: PASS 185 FAIL 0` |
| integration | `python3 tests/toon/test_integration.py` | rc=0, `integration: PASS 28 FAIL 0` |
| e2e | `bash tests/install/test_e2e.sh` | rc=0, 77 s |
| security | — | not run (only its ddos member was run) |
| ddos | `bash tests/security/test_ddos_resilience.sh` | rc=0, `RESULT: PASS` |
| scaling | `bash tests/scaling/test_parallel_scaling.sh` | **SKIP rc=77**, reason `host_noise` |
| chaos | — | not run |
| stress | `bash tests/stress/test_stress_mutations.sh` | rc=0, `PASS stress.control` + mutation killed |
| performance | `bash tests/perf/test_perf_mutations.sh`, `bash tests/sync/test_perf.sh` | rc=0 (28 s), rc=0 (32 s) |
| benchmarking | `bash tests/bench/test_retrieval_benchmark.sh` | **FAIL rc=1** (§4) |
| ui | `bash tests/wizard_ui/test_ui.sh`, `bash tests/ui/test_ui_mutations.sh` | rc=0; `PASS ui.mutation_applied`, `PASS ui.mutation_killed` |
| ux | `bash tests/ux/test_ux.sh` | rc=0, `ux: PASS=1 FAIL=0 SKIP=2 determinism=IDENTICAL` |
| Challenges | `bash tests/challenges/test_challenges.sh` | rc=0, `challenges: PASS=10 FAIL=0 SKIP=0 determinism=IDENTICAL` |
| HelixQA | `bash tests/helixqa/test_helixqa.sh` | rc=0 but **PARTIAL**: `helixqa: PASS=6 FAIL=0 SKIP=1` |

The two SKIPs, verbatim, because both matter:

```text
   SKIP reason=host_noise: repetitions of the same level varied by more than 60% of their median: P8(166%)
   The host was too contended to measure scaling. This is NOT a pass and NOT a failure (§11.4.3).
```text

```text
SKIP helixqa.go_build the Go QA framework is NOT buildable in this hub: 6 of 8 go.mod replace target(s) unsatisfied: [../doc_processor — declared-not-incorporated, exists upstream at git@github.com:HelixDevelopment/DocPr…
```text

`helixqa` therefore exercises **only** its anti-bluff scanner self-test and pin check; the
HelixQA framework itself never builds here, which is exactly what `PARTIAL` means for it.

## 6. Findings a reader must act on

**F1 (P0, blocks every default measurement) — the full-suite runner's default path crashes.**
`scripts/full_suite/run_full_suite.py` assigns `rotate_heavy` inside `main()` (the
`--rotate-heavy` branch) without a `global` declaration, so `rotate_heavy` is a *local* and
the plan-time check `if not heavy and rotate_heavy:` raises `UnboundLocalError` for **every
non-heavy invocation**. Measured 2026-12-07: `bash scripts/run_full_suite.sh --list` → exit 1
with

```text
  File ".../scripts/full_suite/run_full_suite.py", line 4919, in main
    if not heavy and rotate_heavy:
                     ^^^^^^^^^^^^
UnboundLocalError: cannot access local variable 'rotate_heavy' where it is not associated with a value
```text

and a real (non-`--list`) default run reproduces it —
`bash scripts/run_full_suite.sh --allow-unvalidated-recent-work --only ZZZ_NO_SUCH_UNIT` → the
same traceback, exit 1, **nothing ran**. `--include-heavy` is unaffected (the `if not heavy`
short-circuits), which is why heavy-only workflows have not noticed. Note the file was being
edited by a concurrent agent during this audit (20 insertions / 8 deletions in the working
tree) and the defect was still present at 13:48 local, and again at 13:51 local
(`--list` → exit 1, the same traceback, zero lines of plan output). My default-plan
enumeration in §3 came
from a /tmp copy carrying only the one-line `global rotate_heavy` fix, so the *numbers* are
the real planner's, and the *runner* is still broken at HEAD.

**F2 — `performance` and `benchmarking` run in zero default runs.** Nine manifest rows
(7 + 2), every one `tier=heavy`. The default plan marks all nine `SKIPPED-heavy`. The mission
brief's "no entry/default manifest row" gap has narrowed to "no `tier=default` row"; the
effect on a default run is unchanged.

**F3 — several types are "covered" only by a §1.1 mutation meta-test.** `stress` (1 default
RUN unit), `perf` (0), `ui` (1 of 3), `ux` (1 of 2), `benchmarking` (mutation test only in the
heavy set), `chaos` (1 of 12 rows) — the unit that actually executes by default is the
mutation test that proves the *suite can fail*, not a stress/performance benchmark of the
product under those conditions. That is a legitimate §1.1 artefact and the coverage gate is
right to accept it as *proof of the claim*; it is not evidence that the product was ever
measured under stress/perf/bench conditions in a default run.

**F4 — e2e/UI coverage of the user-facing entry points is effectively zero.** Controlled
census over 20 top-level user-facing scripts (positive control `setup` = 34 test-file
references, negative control fabricated name = 0):

| script | test-file refs | e2e/ui refs | any integration/unit ref |
| --- | --- | --- | --- |
| install.sh | 13 | 0 | 0 |
| update.sh | 17 | 0 | 1 |
| setup.sh | 34 | 0 | 0 |
| install_constitution.sh | 14 | **2** | 1 |
| update_constitution.sh | 17 | 0 | 1 |
| run_full_suite.sh | 22 | 0 | 0 |
| verify-all-constitution-rules.sh | 4 | 0 | 0 |
| release.sh | 22 | 0 | 0 |
| **release_tag.sh** | **0** (0 also by stem) | 0 | 0 |
| release_publish_gitea.sh | 11 | 0 | 0 |
| issue_sync.sh | 0 | 0 | 0 |
| **issues_sync_pipeline.sh** | **0** by stem | 0 | 0 |
| post_update_hook.sh | 37 | 0 | 0 |
| doc_revision_bump.sh | 4 | 0 | 0 |
| codegraph_update.sh | 1 | 0 | 0 |
| **filter_prompt_history.sh** | **0** by stem | 0 | 0 |
| token_accounting.sh | 3 | 0 | 0 |
| install_cli_agent_plugins.sh | 13 | 0 | 0 |
| subagent_tier.sh | 1 | 0 | 0 |
| install_action_prefix.sh | 10 | 0 | 0 |

Reading it honestly: **1 of 20** user-facing scripts (`install_constitution.sh`) is
referenced by an e2e/UI test; **3 of 20** (`release_tag.sh`,
`issues_sync_pipeline.sh`, `filter_prompt_history.sh`) have **zero** references in any test
file by name or stem; the rest are referenced only by unit/integration/mutation tests that
drive their parts. `issue_sync.sh`'s engine is well tested (21 stem references under
`scripts/issue_sync/tests/`) but the shell **entry point** itself has none — the tests import
the Python package, not the CLI wrapper.

**F5 — test doubles outside unit tests (§11.4.289(B)).** Measured doubles inventory:

- `tests/security/fixtures/`: `bin/curl`, `bin/gh`, `bin/gitleaks`, `fake_gh.py`,
  `fake_gitleaks.py`, `fake_gitleaks_detect.py`, `forge_fixture.py` — the security type's
  "secret scanner works" evidence is produced against **fake** external tools.
- `scripts/codegraph/tests/fixtures/stub_cg/bin/codegraph` (+ `codegraph_stock`,
  `lib/dist/…`) and `stub_patch_tool.sh` / `stub_probe_tool.sh` — stub structural-index binary.
- `tests/jev/` (105 tracked files): `fixtures/bin/{claude,claude-providers,curl,git,llmctl,kimi,…}`,
  `fixtures/bin-hosted/curl`, `fixtures/bin-place/llmctl`, `fixtures/jev_server.py` — a whole
  fake-provider fleet. Plus `tests/jev_live/fixtures/fixture_server.py`, a fixture server for
  the "live" matrix.

Verdict per type: **LIVE-class** — `unit`, `integration`, `e2e`, `ui` (drives the real
`scripts/lib/wizard_ui.sh`), `Challenges` (real Go harness + bank), `HelixQA` (real submodule
checkout + real scanner; framework SKIPped), `benchmarking` (real repo, real `rg`/`codegraph`,
Lumen BLOCKED), `scaling` (real 16-unit scaling, aborted on host noise). **Doubles in the
path** — `security` (fake gitleaks/gh/curl), the `codegraph`-dependent tests (stub binary),
`tests/jev` and `tests/ux`'s jev legs (`--skip-live` → 2 legs SKIP), i.e. their results may
not be cited as proof the real integration works (§11.4.289(B)/(D)).

**F6 — HelixQA is PARTIAL for a concrete, fixable reason:** 6 of 8 `go.mod` replace targets
are unsatisfied in this hub, so the QA framework does not build and only its self-test runs.

**F7 — the host is contended, and one type says so instead of lying.** `scaling` SKIPped with
`host_noise` (P8 varied 166%) at loadavg 15.1/16 during this audit. That is the correct
behaviour (§11.4.3); it also means scaling quality cannot be measured on this host while a
parallel wave is running.

## 7. What this audit did NOT establish

- It did not run the default 612-unit plan (the runner is broken at HEAD — F1) or the 912-unit
  heavy plan. No claim is made about the PASS rate of either.
- It did not run `security` (17 files), `chaos` (12) or `full-automation` (14 `run_all.sh`)
  as complete types; those rows carry **RECORDED** dispositions only.
- It did not freeze the tree for the benchmark, so the "would it diverge on a clean tree"
  question stays **UNCONFIRMED** (§4).
- Row counts prove files exist and are registered; they do not prove a type's assertions are
  strong. Only the runs in §5 and §4 carry my own verdicts.

## 8. Recommended next steps (for the parent, in priority order)

1. Fix F1 (`global rotate_heavy` in `main()`, or make it a module read) — nothing about
   default-suite coverage can be measured or trusted until the default path runs.
2. Give `performance` and `benchmarking` at least one `tier=default` row (a short N=1 smoke
   variant) so the default run exercises them instead of skipping all nine rows — F2.
3. Make the benchmark decontaminate the whole *changing* tree, not just its own out dir
   (snapshot the tree, or hash-match-set instead of byte length), and record the Lumen route
   as unavailable rather than letting it sit BLOCKED inside the matrix — §4.
4. Add an e2e test for the three zero-reference entry points (`release_tag.sh`,
   `issues_sync_pipeline.sh`, `filter_prompt_history.sh`) — F4.
5. Unblock `helixqa.go_build` (satisfy or drop the 6 unsatisfied `go.mod` replaces) —
   F6.
