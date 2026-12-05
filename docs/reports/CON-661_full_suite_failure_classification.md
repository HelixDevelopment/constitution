# CON-661 — full-suite failure classification (evidence report)

**Date:** 2026-12-05
**Scope:** every unit in `config/full_suite_manifest.tsv` (default tier) re-run on this host, each failure
classified from captured output (§11.4.199 exact-sequence, §11.4.201(1) no false-positive FAIL).
**Host:** clean-ish checkout, submodules initially uninitialised, `/tmp` a 16 GiB tmpfs at 79 % full.

## 0. The suite could not be run as a suite (§11.4.40 gate is closed)

`bash scripts/run_full_suite.sh` exits **3 MANIFEST-MISMATCH, 43 problems, nothing was run**. The manifest at
HEAD has no row for **32 census files** (tests/extensions, tests/jev, tests/net, tests/toon,
plugins/*.test.mjs, three mutant drivers) and 6 wrong `tests/wizard_ui` rows (CON-651 landed those tests without
regenerating the manifest), one stale guide census block, and an **excluded-set lock that only the operator may
accept** (`--verify-manifest --accept-excluded-change <rostered id>`; roster = `i@mvasic.ru`; an agent that
accepts it forges an operator decision, §11.4.240).

`--generate-manifest --write` was run: **43 -> 11 problems**. The 11 that remain are not agent-fixable:

| # | problem | owner |
|---|---|---|
| 1 | `tests/net/stub_servers.py` excluded row needs `reason: <category>: <why>` | next manifest run |
| 2 | `tests/wizard_ui/lib.sh` helper reason must read `helper: sourced by <path>` | CON-651 |
| 3 | `tests/wizard_ui/run_all.sh` — value outside the closed set | CON-651 |
| 4-7 | 4 `tests/wizard_ui/test_*.sh` not run by that `run_all.sh` | CON-651 |
| 8 | `tests/wizard_ui/test_mutations.sh` heavy-looking name, tier default | CON-651 |
| 9 | `tests/jev/run_all.sh` runall-whole covers heavy members | tests/jev owner |
| 10 | `docs/guides/full_suite_runner_guide.md` census block stale (`--sync-guide`) | mechanical |
| 11 | excluded-set lock needs the operator | operator |

So all per-unit evidence below was collected by running each unit through a spawner that **mirrors
`run_full_suite.py`'s `run_unit()` exactly** (nice/ionice prefix, `start_new_session=True`, stdin `/dev/null`,
isolated HOME/TMPDIR/XDG, the runner's base env, internal timer). Verdicts: rc 0 = PASS, rc 77 with last line
`SKIP reason=<code>` = SKIP, anything else = FAIL.

### Two harness artefacts were disproven before any verdict was trusted

1. A coreutils `timeout` wrapper setpgids the child (the runner has no such wrapper). It made
   `scripts/fastcycle/timing/fc_timer_selftest.sh` report **7 false FAILs** on signal-handling assertions.
2. A `nohup` launcher leaves HUP/INT/QUIT `SIG_IGN` across exec; it made the same unit report an 8th.
   Fix: the spawner resets those dispositions in the child.

With the exact spawn that unit is **170/170 PASS**. It was never broken. Any verdict produced before this
correction was discarded and re-run — that is the whole point of §11.4.199.

## 1. Real defects found

### D1 (fixed) — vue subset re-probed on every resolve; a cached-subset guarantee silently lost
`scripts/codegraph/tests/test_resolve1.sh` **R5 FAIL**: `{"n":336,"vue_scan_1st":336,"vue_scan_2nd":1,...}`.
The patch intends "the `.vue` subset is derived once per file-list identity". Commit `26624f73`
("resolve1 re-derived for upstream 1.6.4") rebuilt the patch but **kept the stock in-loop
`if (!file.endsWith('.vue')) continue;` inside the loop over the cached subset**, so each `resolveComponent`
still ran one `endsWith('.vue')` per `.vue` file: the cache hit, the guarantee did not. On a repository with
many `.vue` files this is O(#refs x #vueFiles) again — the exact cost the patch exists to remove.
`docs/scripts/resolve1.md` already documented the intended shape ("drops the per-file `endsWith('.vue')` test
because the subset is already filtered"), i.e. **the code had diverged from its own specification**.
Fix: `VUE_LOOP_NEW` ends at the loop head (`runner_patches/resolve1.py`). Proof: `test_resolve1.sh` R1-R5b PASS.
Paired §1.1 mutation: **M6** in `test_resolve1_mutate.py` reintroduces exactly that guard and requires R5 RED.

### D2 (fixed) — the codegraph guard gate was RED on the real tree
`scripts/codegraph/tests/test_guard.sh` **G9 FAIL**: `GUARD FAIL files=1598 offenders=1 ->
codegraph/tests/test_mcpro1_shape.sh:159: direct-stock-init-index`. That line runs the *built* runner to assert
it refuses `index` (exit 78) — a legitimate red-test — but it lacked the inline exemption the guard documents
(`# codegraph-guard: allow <reason>`) and every other red-test in the tree carries. So
`codegraph_guard.sh` (gate CM-CODEGRAPH-SAFE-INDEX-PATH) fails on the repository it protects.
Fix: the marker with a real reason. Proof: G9 PASS; guard PASS `files=1598 offenders=0`.
Paired mutation: new **G10** copies that file into a fixture tree (exempt -> PASS), then strips only the marker
(-> FAIL, named at the same line) — the exemption is load-bearing and the rule still catches the pattern.

### D3 (fixed) — a SKIP the runner reads as a FAIL
`scripts/gates/covenant_propagation_superspec_exclusion_test.sh` exited 77 with the explanation and
`reason=topology_unsupported` on **one line that does not start with `SKIP reason=`**. The runner accepts a SKIP
only when the last non-empty line is `SKIP reason=<code>`; every other 77 is a FAIL — a deterministic false FAIL
on any clean host without those submodule checkouts.
Fix: explanation on its own line, then `SKIP reason=topology_unsupported`.
Un-skip proof: with both carrier submodules checked out the unit **runs and passes 3/3**, including its
§11.4.201(7)(b) control needle — so the SKIP was never a disablement.
Paired mutation: restore the one-line emission with the carriers absent -> rc 77, last line is not `SKIP reason=`
-> FAIL again (false FAIL reproduced and caught), then restored.

### D4 (fixed, doc-sync) — CHANGELOG twins stale (§11.4.60); Twins badge RED -> Readiness BLOCKED
`Twins 6/7 current RED` because `CHANGELOG.html`/`.pdf` were committed **before** `CHANGELOG.md`. Regenerated
(`scripts/testing/sync_governance_twins.sh`), which also explains why `scripts/badges/test_static_badges.sh`'s
real-README e2e fails.
Note (not hidden): a regeneration also rewrites 5 other PDFs byte-for-byte because the PDF export embeds a
varying document id — those were reverted rather than committed as noise.

### D5 (not fixed — operator/other agent) — 4 orphan documents (§11.4.212)
`scripts/gates/cm_doc_reachability.sh` on the real tree: `FAIL — 4 orphan document(s) out of 1085`.
`docs/scripts/cm_wizard_ui_block_consistent.md`, `docs/scripts/gen_logo_ascii.md`,
`docs/scripts/sync_wizard_ui_block.sh.md`, `docs/scripts/wizard_ui.md`. All four are CON-651 companion docs, and
the live checkout currently has an in-flight **rename** of one of them (`docs/scripts/sync_wizard_ui_block.sh.md
-> sync_wizard_ui_block.md`), so fixing the links now would collide with that work. This is also why
`scripts/gates/cm_doc_reachability_mutation_test.sh` **G0 FAILs** ("real repository returned rc=1, expected 0") —
the gate is correct, the repository is not clean.

### D6 (not fixed — needs an owner decision) — README badge row is stale and claims readiness it does not have
`compute_badges.sh --check` -> MISMATCH. README says `gates-208/208`, `mutation__tests-214`,
`twins-7/7_current-green`, `readiness-ready-green`; computed is `209/209`, `215`, `6/7 RED`, `blocked RED`.
So the README advertises **ready** while the machine says **blocked** (§11.4.259 machine-derived badges,
§11.4.6). Not regenerated here: the truthful row flips Readiness to `blocked`, which is a readiness claim for the
repository owner, not a side effect of a suite-classification change.

### D7 (not fixed — suite mechanics) — units that are long by design never finished inside the sweep's budget
`scripts/fastcycle/tests/run_all.sh`, `tests/extensions/run_all.sh`,
`scripts/gates/cm_killpg_pgid_guard_scope_selftest.sh` exceed 10 min each on this host. Not classified.

### KNOWN, not failures
`tests/gates/test_gate_env_census_jq_regions.sh` (rc 3, 5 KNOWN-FAIL cases K1-K5 -> CON-047) and
`tests/gates/test_gate_env_census_closure.sh` are rows in `config/full_suite_known_failures.tsv`; the real runner
counts them PASS-FULL-WITH-KNOWN. A triage harness that ignores that table reports them as FAIL — mine did, and
they are excluded here.

## 2. Classes, counts

| class | units |
|---|---|
| (a) real defect in code under test | 3 fixed (D1, D2, D3) + 2 open (D5, D6) |
| (b) missing prerequisite -> SKIP-with-reason | 1 fixed (D3: `topology_unsupported`) |
| (c) non-determinism / host noise | 2 harness artefacts disproven (fc_timer x8); PDF export non-determinism reported (D4 note) |
| (d) broken test | 2 (G9's missing marker = D2; the SKIP shape = D3) |
| KNOWN rows (not failures) | 2 |
| long-by-design, not finished | 3 (D7) |

Closed reason codes used: **`topology_unsupported`** only.

## 3. What this does not claim

The default-tier sweep on this host runs one unit every ~4 s of wall clock per worker and several units take
5-10 minutes, so full coverage of 250 default entries did not complete inside this session. Every verdict that
is reported above was reproduced individually with the exact-spawn harness (§11.4.199); the remainder is
**not classified**, not "green". Running the real runner is the only way to close that gap, and that needs the
manifest gate cleared (section 0) — 6 rows owned by CON-651 and one operator acceptance.
