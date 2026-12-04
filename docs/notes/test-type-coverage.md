# Test-type coverage matrix (§11.4.27)

**Revision:** 2
**Last modified:** 2026-12-04T13:39:14Z

**Summary (one sentence):** as measured on 2026-12-04 against `config/full_suite_manifest.tsv` (1138 rows, 490 `entry` + 420 `member`), **11 of the 15 §11.4.27 test types are COVERED, 2 are PARTIAL, and 2 are SKIPPED** with a recorded reason — `ddos` and `scaling` were closed on 2026-12-04 by two hermetic entry points (rows 6 and 7 below), and the two types still SKIPPED are the dependency submodules (`Challenges`, `HelixQA`), absent because those submodules are neither declared nor checked out.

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

Measured output (verbatim, 2026-12-04):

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

Two of those raw numbers are FALSE POSITIVES and are corrected below (§11.4.201(7)(a) —
match the THING, not a carrier that merely contains the token):

- `fullautomation: 0` by the path token, but the manifest has **12 rows with `kind=runall`**
  (`grep -v '^#' "$M" | awk -F'\t' '$2=="runall"' | wc -l`) plus `scripts/run_full_suite.sh`
  — full-automation coverage is the aggregating runner itself.
- `challenges: 1` is the file `scripts/gates/cm_unchallenged_capability_blocks_release_mutation_test.sh`;
  the substring `challeng` matches **"un**challeng**ed"**, not the Challenges test type. Real count: 0.
- `performance: 5` is genuine but the token is `perf`, not `performance`: `tests/sync/test_perf.sh`
  and four `test_stress_perf.sh` files. A literal `grep -i performance` returns 0, which is a naming
  artefact, not a capability gap.

## Coverage matrix

| # | §11.4.27 test type | Manifest rows | Disposition | Evidence / reason |
| --- | --- | --- | --- | --- |
| 1 | unit | 6 | COVERED | `tests/*/test_unit.sh`, `tests/extensions/test_unit.py`, `tests/sync/test_unit.py`, `scripts/codegraph/tests/test_unit_safe.sh` |
| 2 | integration | 4 | COVERED | `tests/*/test_integration.sh` |
| 3 | e2e | 4 | COVERED | `tests/*/test_e2e.sh` |
| 4 | full-automation | 12 (`kind=runall`) + runner | COVERED | `scripts/run_full_suite.sh` invokes every `runall` row; the manifest itself is the machine census of the whole suite |
| 5 | security | 20 | COVERED | `tests/security/test_ddos_resilience.sh`, `tests/security/test_gitleaks_run_scan_replace.sh`, `test_history_secret_scan.sh`, `test_history_read_time_hiding.sh`, `test_forge_branch_protect.sh`, … (each with a `_mutations` sibling) |
| 6 | ddos | 1 | COVERED | `tests/security/test_ddos_resilience.sh` — a **real** loopback flood. It starts a real `python3` threading HTTP listener on an ephemeral `127.0.0.1` port, proves it answers ONE request first (the control needle, §11.4.201(7)(b) — without it "it stayed up" proves nothing), then applies 300 concurrent connections at `xargs -P 40` while a separate probe loop measures whether it still answers inside a 2000 ms deadline. PASS only if it answered before, during (>= 50 % of probes) and after the flood, and the listener process is still alive; SKIP (77) when `python3`/`xargs` are absent; FAIL (1) if any probe phase loses the service. Bounded (~3 s wall), trapped cleanup, no network egress. Measured 2026-12-04: control needle 19 ms; 9–11 during-flood probes taken, 100 % answered, slowest 798 ms; after-flood 20 ms; 300 flood connections, all children exit 0. |
| 7 | scaling | 1 | COVERED | `tests/scaling/test_parallel_scaling.sh` — a **hermetic** parallelism ramp with no network and no gateway: the SAME 16 real CPU-work units (`python3`) run at `xargs -P1/2/4/8`, 3 repetitions per level, median taken on a monotonic `date +%s%N` clock. It asserts (a) no level errored and every level really executed all 16 units, (b) P4 <= P1 x 110 % (non-regression) and (c) P4 <= P1 x 75 %, i.e. a >= 1.33x speedup — assertion (c) exists because a runner that silently IGNORES the parallel flag runs serially at every level, scores P4 == P1 (ratio 1.00) and would **pass** (b); it cannot pass (c) (measured: forcing `-P 1` gives ratio 1.06 and FAILs, exit 1). SKIP (77) on a uniprocessor, absent tooling, or loadavg1 > 2 x nproc. Bounded (~25 s here), trapped cleanup. Measured 2026-12-04 at load ~15–16.7 on 16 cores: P1 3199–3762 ms, P2 1690–2189 ms, P4 1073–1150 ms (2.98–3.27x), P8 783–1071 ms. |
| 8 | chaos | 9 | COVERED | `tests/*/test_chaos.sh` (SIGKILL-mid-write then re-run recovery — see `tests/decisions/test_chaos_stress.sh`), plus three `tests/jev/s4_round14_sweep_*_chaos_test.sh` |
| 9 | stress | 5 | COVERED | `tests/*/test_stress_perf.sh`, `tests/prompts/test_rotate_stress_perf.sh` |
| 10 | performance | 5 | COVERED | `tests/sync/test_perf.sh` (explicitly *"PERFORMANCE / BENCHMARK … measures wall time of `--check` at `--jobs 1` and `--jobs 4`, counts fetch calls… writes a TSV benchmark row"*) + four `test_stress_perf.sh`. Named `perf`, not `performance`. |
| 11 | benchmarking | 0 by name | **PARTIAL** | A real hermetic benchmark exists — `tests/sync/test_perf.sh` prints a TSV benchmark row (`$SB/bench.tsv`) and is in the manifest as a `member` row — but no row/file carries the `bench` token and no trend harness aggregates the rows. The decision-layer token benchmark (`bench.tokens`/`bench.before_arm` in `tests/jev_live/run_matrix.sh:218-230`) needs live provider usage accounting and `bench.before_arm` **skips by design** (`tests/jev_live/MATRIX.md`, "Honest limits": *"token savings stay UNCONFIRMED (§11.4.283 is not claimed)"*). |
| 12 | ui | 1 | COVERED | `tests/sync/test_ui.sh` — drives the interactive wizard on a **real pseudo-terminal** (`python pty.fork`, so `/dev/tty` is that terminal) with a scripted user, and asserts the exact prompts shown and that `no` means nothing happens. There is no graphical/web UI in this repo (`find . -maxdepth 2 -name '*.html'` → none; `styles/` holds only `default-md.css`/`default-pdf.css`), so the TUI wizard is the entire UI surface. |
| 13 | ux | 0 | **PARTIAL** | The same `tests/sync/test_ui.sh` asserts user-visible prompt text and the no-op-on-`no` behaviour, i.e. real UX assertions, but they are filed under `ui` only; the dedicated `ux.*` legs (`ux.status_snapshot`, `ux.credits_line`, `ux.session_banner`) live solely inside the `excluded` `jev_live` driver. Verified they cannot be promoted hermetically as-is: with the provider key withheld (`JEV_LIVE_REAL_KEYS=/nonexistent/keys.sh`, run twice, identical both times) `ux.status_snapshot` **PASS**es, `ux.session_banner` **SKIP**s, and `ux.credits_line` **FAIL**s with `"no numeric remaining in the Credits line"` — the leg FAILs instead of skipping without a key, so a deterministic offline `ux` entry point cannot be produced without changing that driver (out of this change's file scope). |
| 14 | Challenges | 0 | **SKIPPED** | No Challenges submodule: `grep -iE 'challeng\|helixqa' .gitmodules` → none; `git submodule status \| grep -iE 'challeng\|helixqa'` → none; `ls submodules/` (26 entries) contains no `Challenges`. Capability genuinely absent from this checkout. |
| 15 | HelixQA | 0 | **SKIPPED** | Same evidence as #14: the HelixQA submodule is neither declared in `.gitmodules` nor checked out under `submodules/`. |

Tally: **COVERED 11** (`unit`, `integration`, `e2e`, `full-automation`, `security`, `ddos`, `scaling`,
`chaos`, `stress`, `performance`, `ui`) / **PARTIAL 2** (`benchmarking`, `ux`) / **SKIPPED 2**
(`Challenges`, `HelixQA`) = 15.

## What would make each non-COVERED type covered

Nothing below is claimed done.

Closed on 2026-12-04 and therefore no longer gaps: **ddos** -> `tests/security/test_ddos_resilience.sh`
and **scaling** -> `tests/scaling/test_parallel_scaling.sh` (rows 6 and 7 above; both hermetic, bounded,
with an honest SKIP path). Their earlier gap analysis, kept as lineage: the repo had no traffic/load
generator at all (`grep -ril -E 'ddos\|soak\|load.?test'` found only non-generators), and the only
concurrency ramp was `scale.ramp` in `tests/jev_live/run_matrix.sh:203`, gated on `LIVE_OK`, skipped
without a key, and inside a driver registered `excluded` — neither was a hermetic entry point.
- **benchmarking** — aggregate the existing `$SB/bench.tsv` rows into a trend file with a regression
  bound, and register that as a `benchmark` entry point; or wire the `bench.tokens` AFTER arm into a
  key-gated heavy tier. Do not cite `bench.before_arm` — it is SKIP by design.
- **ux** — add a class filter to `tests/jev_live/run_matrix.sh` (or a `--skip-live` flag) so
  `ux.status_snapshot` runs hermetically and `ux.credits_line` SKIPs rather than FAILs without a key.
- **Challenges / HelixQA** — declare and check out the two submodules per §11.4.27/§11.4.31
  (`git@github.com:vasic-digital/Challenges.git`, `git@github.com:HelixDevelopment/HelixQA.git`),
  add them to `helix-deps.yaml`, then register their runners.

## Recommended manifest rows (for the manifest owner — NOT added by this change)

This change intentionally does not touch `config/full_suite_manifest.tsv`. Three rows are recommended.
The matrix above is only consistent with the manifest once the two type rows are present — adding the
document rows WITHOUT the manifest rows makes `tests/test_type_coverage.sh` FAIL with
`ddos: recorded COVERED but the manifest has 0 rows`, which is the drift gate doing its job, so this
document edit and the manifest rows must land in the same commit:

```text
tests/test_type_coverage.sh	sh	entry	default	bash	-	auto: §11.4.27 test-type coverage matrix verifier; recomputes per-type row counts from config/full_suite_manifest.tsv and FAILs when this document and the manifest disagree
tests/security/test_ddos_resilience.sh	sh	entry	default	bash	-	auto: §11.4.27 ddos type; hermetic loopback flood (300 connections, xargs -P 40) against a real python3 HTTP listener, with a control needle and a during-flood answer ratio
tests/scaling/test_parallel_scaling.sh	sh	entry	default	bash	-	auto: §11.4.27 scaling type; hermetic parallelism ramp (P1/2/4/8, median of 3) on local CPU work, with a non-regression and an anti-serialisation assertion
```

One more consequence, OUTSIDE the two types this change closes and therefore NOT applied here: row 5
(`security`) records `19`, but `tests/security/test_ddos_resilience.sh` lives under `tests/security/`,
so the `security/` census token measures **20** as soon as that row lands. Row 5 must be re-measured to
`| 5 | security | 20 | COVERED | …` in the same commit, or the verifier reports
`security: document records 19 row(s) but the manifest measures 20`.

No other row is recommended beyond those three: `Challenges` and `HelixQA` remain SKIPPED because those
submodules are neither declared nor checked out, so they have no entry point to register, and adding a
row for a test that does not exist would make the census lie.

## Cross-references

- §11.4.27 — no-fakes-beyond-unit-tests + 100 % test-type coverage (this document's mandate)
- §11.4.289 — LIVE vs GATE-LOGIC evidence classes; a SKIP is never a PASS
- §11.4.6 — no guessing; every cause above names the command or file observed
- §11.4.3 — SKIP-with-reason is a legitimate terminal outcome
- §11.4.18 — `tests/test_type_coverage.sh` carries its in-source documentation block
- `tests/jev_live/MATRIX.md` — the existing per-type LIVE matrix (evidence classes, honest limits)
