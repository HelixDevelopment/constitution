# Test-type coverage matrix (§11.4.27)

**Revision:** 1
**Last modified:** 2026-12-04T12:40:00Z

**Summary (one sentence):** as measured on 2026-12-04 against `config/full_suite_manifest.tsv` (1133 rows, 485 `entry` + 420 `member`), **9 of the 15 §11.4.27 test types are COVERED, 2 are PARTIAL, and 4 are SKIPPED** with a recorded reason — the two real breadth gaps are `ddos` and `scaling`, and the two dependency-submodule types (`Challenges`, `HelixQA`) are absent because those submodules are not declared or checked out.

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
| 5 | security | 19 | COVERED | `tests/security/test_gitleaks_run_scan_replace.sh`, `test_history_secret_scan.sh`, `test_history_read_time_hiding.sh`, `test_forge_branch_protect.sh`, … (each with a `_mutations` sibling) |
| 6 | ddos | 0 | **SKIPPED** | No traffic/load generator exists anywhere: `grep -ril -E 'ddos\|soak\|load.?test' --include='*.sh' --include='*.py' tests/ scripts/` returns only `tests/extensions/test_unit.py` and `scripts/fastcycle/tests/test_host_guard_red.sh`, neither of which generates load. The `jev_live` `flood.integrity` leg is 1500 concurrent *local file appends* — a failure-path concurrency flood, **not** network DDoS, and is not labelled as one (§11.4.289 clause (D): never relabel). |
| 7 | scaling | 0 | **SKIPPED** | The only concurrency-ramp assertion in the repo is `scale.ramp` in `tests/jev_live/run_matrix.sh:203` (`xargs -P{1,2,4,8}` against the live decision gateway). It is gated on `LIVE_OK` and **skips with reason `"no key"`** when no provider key is present, and that whole driver is registered `excluded` (manifest line 972: *"manual LIVE test-matrix driver … not part of the hermetic default suite"*). No hermetic scaling entry point exists. |
| 8 | chaos | 9 | COVERED | `tests/*/test_chaos.sh` (SIGKILL-mid-write then re-run recovery — see `tests/decisions/test_chaos_stress.sh`), plus three `tests/jev/s4_round14_sweep_*_chaos_test.sh` |
| 9 | stress | 5 | COVERED | `tests/*/test_stress_perf.sh`, `tests/prompts/test_rotate_stress_perf.sh` |
| 10 | performance | 5 | COVERED | `tests/sync/test_perf.sh` (explicitly *"PERFORMANCE / BENCHMARK … measures wall time of `--check` at `--jobs 1` and `--jobs 4`, counts fetch calls… writes a TSV benchmark row"*) + four `test_stress_perf.sh`. Named `perf`, not `performance`. |
| 11 | benchmarking | 0 by name | **PARTIAL** | A real hermetic benchmark exists — `tests/sync/test_perf.sh` prints a TSV benchmark row (`$SB/bench.tsv`) and is in the manifest as a `member` row — but no row/file carries the `bench` token and no trend harness aggregates the rows. The decision-layer token benchmark (`bench.tokens`/`bench.before_arm` in `tests/jev_live/run_matrix.sh:218-230`) needs live provider usage accounting and `bench.before_arm` **skips by design** (`tests/jev_live/MATRIX.md`, "Honest limits": *"token savings stay UNCONFIRMED (§11.4.283 is not claimed)"*). |
| 12 | ui | 1 | COVERED | `tests/sync/test_ui.sh` — drives the interactive wizard on a **real pseudo-terminal** (`python pty.fork`, so `/dev/tty` is that terminal) with a scripted user, and asserts the exact prompts shown and that `no` means nothing happens. There is no graphical/web UI in this repo (`find . -maxdepth 2 -name '*.html'` → none; `styles/` holds only `default-md.css`/`default-pdf.css`), so the TUI wizard is the entire UI surface. |
| 13 | ux | 0 | **PARTIAL** | The same `tests/sync/test_ui.sh` asserts user-visible prompt text and the no-op-on-`no` behaviour, i.e. real UX assertions, but they are filed under `ui` only; the dedicated `ux.*` legs (`ux.status_snapshot`, `ux.credits_line`, `ux.session_banner`) live solely inside the `excluded` `jev_live` driver. Verified they cannot be promoted hermetically as-is: with the provider key withheld (`JEV_LIVE_REAL_KEYS=/nonexistent/keys.sh`, run twice, identical both times) `ux.status_snapshot` **PASS**es, `ux.session_banner` **SKIP**s, and `ux.credits_line` **FAIL**s with `"no numeric remaining in the Credits line"` — the leg FAILs instead of skipping without a key, so a deterministic offline `ux` entry point cannot be produced without changing that driver (out of this change's file scope). |
| 14 | Challenges | 0 | **SKIPPED** | No Challenges submodule: `grep -iE 'challeng\|helixqa' .gitmodules` → none; `git submodule status \| grep -iE 'challeng\|helixqa'` → none; `ls submodules/` (26 entries) contains no `Challenges`. Capability genuinely absent from this checkout. |
| 15 | HelixQA | 0 | **SKIPPED** | Same evidence as #14: the HelixQA submodule is neither declared in `.gitmodules` nor checked out under `submodules/`. |

Tally: **COVERED 9** (`unit`, `integration`, `e2e`, `full-automation`, `security`, `chaos`,
`stress`, `performance`, `ui`) / **PARTIAL 2** (`benchmarking`, `ux`) / **SKIPPED 4** (`ddos`,
`scaling`, `Challenges`, `HelixQA`) = 15.

## What would make each non-COVERED type covered

Nothing below is claimed done. Each is the concrete, checkable next step.

- **ddos** — add a bounded, loopback-only load generator (a soak/flood driver against a local
  listener, e.g. `tests/ddos/test_local_flood.sh`) that asserts the target stays responsive and
  sheds cleanly. Must be hermetic and bounded (§12.6/§12.12) and must never point at a remote host.
  It would be recorded as `ddos` only if it actually generates traffic volume.
- **scaling** — the `scale.ramp` assertion already exists; it needs (a) a hermetic target substitute
  that is a *real local* service (not a fixture — §11.4.289), or (b) a `--class gate-logic` selector
  on `tests/jev_live/run_matrix.sh` so the offline legs can be registered in the default suite.
- **benchmarking** — aggregate the existing `$SB/bench.tsv` rows into a trend file with a regression
  bound, and register that as a `benchmark` entry point; or wire the `bench.tokens` AFTER arm into a
  key-gated heavy tier. Do not cite `bench.before_arm` — it is SKIP by design.
- **ux** — add a class filter to `tests/jev_live/run_matrix.sh` (or a `--skip-live` flag) so
  `ux.status_snapshot` runs hermetically and `ux.credits_line` SKIPs rather than FAILs without a key.
- **Challenges / HelixQA** — declare and check out the two submodules per §11.4.27/§11.4.31
  (`git@github.com:vasic-digital/Challenges.git`, `git@github.com:HelixDevelopment/HelixQA.git`),
  add them to `helix-deps.yaml`, then register their runners.

## Recommended manifest rows (for the manifest owner — NOT added by this change)

This change intentionally does not touch `config/full_suite_manifest.tsv`. The one row it adds to the
census set is its own verifier:

```text
tests/test_type_coverage.sh	sh	entry	default	bash	-	auto: §11.4.27 test-type coverage matrix verifier; recomputes per-type row counts from config/full_suite_manifest.tsv and FAILs when this document and the manifest disagree
```

No other row is recommended: every type that has a real capability is already registered, and the
four SKIPPED types have no entry point to register. Adding a row for a test that does not exist
would make the census lie.

## Cross-references

- §11.4.27 — no-fakes-beyond-unit-tests + 100 % test-type coverage (this document's mandate)
- §11.4.289 — LIVE vs GATE-LOGIC evidence classes; a SKIP is never a PASS
- §11.4.6 — no guessing; every cause above names the command or file observed
- §11.4.3 — SKIP-with-reason is a legitimate terminal outcome
- §11.4.18 — `tests/test_type_coverage.sh` carries its in-source documentation block
- `tests/jev_live/MATRIX.md` — the existing per-type LIVE matrix (evidence classes, honest limits)
