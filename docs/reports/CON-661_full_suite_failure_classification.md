# CON-661 — full-suite failure classification (evidence report)

| Field | Value |
|---|---|
| Revision | 7 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:57:49Z |
| Status | active |

## Table of contents

- [0. The suite could not be run as a suite (§11.4.40 gate is closed)](#0-the-suite-could-not-be-run-as-a-suite-11440-gate-is-closed)
  - [Two harness artefacts were disproven before any verdict was trusted](#two-harness-artefacts-were-disproven-before-any-verdict-was-trusted)
- [1. Real defects found](#1-real-defects-found)
  - [D1 (fixed) — vue subset re-probed on every resolve; a cached-subset guarantee silently lost](#d1-fixed-vue-subset-re-probed-on-every-resolve-a-cached-subset-guarantee-silently-lost)
  - [D2 (fixed) — the codegraph guard gate was RED on the real tree](#d2-fixed-the-codegraph-guard-gate-was-red-on-the-real-tree)
  - [D3 (fixed) — a SKIP the runner reads as a FAIL](#d3-fixed-a-skip-the-runner-reads-as-a-fail)
  - [D4 (fixed, doc-sync) — CHANGELOG twins stale (§11.4.60); Twins badge RED -> Readiness BLOCKED](#d4-fixed-doc-sync-changelog-twins-stale-11460-twins-badge-red---readiness-blocked)
  - [D5 (fixed) — an UNALLOWLISTED ambient environment read in a gate closure (§11.4.201(6)-(8))](#d5-fixed-an-unallowlisted-ambient-environment-read-in-a-gate-closure-1142016-8)
  - [D6 (fixed, but see D16) — a unit that flips on host noise (§11.4.50 non-determinism)](#d6-fixed-but-see-d16-a-unit-that-flips-on-host-noise-11450-non-determinism)
  - [D7 (not fixed — pre-existing mutation survivor, needs the patch owner)](#d7-not-fixed-pre-existing-mutation-survivor-needs-the-patch-owner)
  - [D8 (fixed) — a second unit whose SKIP the runner reads as a FAIL](#d8-fixed-a-second-unit-whose-skip-the-runner-reads-as-a-fail)
  - [D9 (fixed) — a missing PREREQUISITE reported as a FAIL (installed-extension provenance)](#d9-fixed-a-missing-prerequisite-reported-as-a-fail-installed-extension-provenance)
  - [D10 (fixed) — §11.4.44 revision headers missing on 6 committed documents](#d10-fixed-11444-revision-headers-missing-on-6-committed-documents)
  - [D11 (not fixed — operator/other agent) — 4 orphan documents (§11.4.212)](#d11-not-fixed-operatorother-agent-4-orphan-documents-114212)
  - [D12 (not fixed — needs an owner decision) — README badge row is stale and claims readiness it does not have](#d12-not-fixed-needs-an-owner-decision-readme-badge-row-is-stale-and-claims-readiness-it-does-not-have)
  - [D14 (FIXED for jev; three others re-classified from measurement) — the "5 long units" were being CUT OFF, and the cut hid real failures](#d14-fixed-for-jev-three-others-re-classified-from-measurement-the-5-long-units-were-being-cut-off-and-the-cut-hid-real-failures)
  - [D13 (not fixed — cause UNCONFIRMED, needs the pi-constitution suite owner)](#d13-not-fixed-cause-unconfirmed-needs-the-pi-constitution-suite-owner)
  - [D15 (not fixed — reported, needs a design decision)](#d15-not-fixed-reported-needs-a-design-decision)
  - [D16 (not fixed — performance budgets that fail under host load, needs each owner)](#d16-not-fixed-performance-budgets-that-fail-under-host-load-needs-each-owner)
  - [D17 (NEW — found only because D14's truncation was removed) — two real, reproducible defects inside the units the sweep had reported as TIMEOUT](#d17-new-found-only-because-d14s-truncation-was-removed-two-real-reproducible-defects-inside-the-units-the-sweep-had-reported-as-timeout)
  - [D18 (NEW — suite mechanics) — a member cut at its own bound is reported FAIL by `run_all.sh`, while the runner would have given it 900 s](#d18-new-suite-mechanics-a-member-cut-at-its-own-bound-is-reported-fail-by-run_allsh-while-the-runner-would-have-given-it-900-s)
- [1a. Remediation of D12 / D15 / D16 (CON-668, 2026-12-05)](#1a-remediation-of-d12-d15-d16-con-668-2026-12-05)
- [2. Classes, counts](#2-classes-counts)
- [3. Coverage of this classification, stated honestly](#3-coverage-of-this-classification-stated-honestly)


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

| #   | problem                                                                      | owner             |
|-----|------------------------------------------------------------------------------|-------------------|
| 1   | `tests/net/stub_servers.py` excluded row needs `reason: <category>: <why>`   | next manifest run |
| 2   | `tests/wizard_ui/lib.sh` helper reason must read `helper: sourced by <path>` | CON-651           |
| 3   | `tests/wizard_ui/run_all.sh` — value outside the closed set                  | CON-651           |
| 4-7 | 4 `tests/wizard_ui/test_*.sh` not run by that `run_all.sh`                   | CON-651           |
| 8   | `tests/wizard_ui/test_mutations.sh` heavy-looking name, tier default         | CON-651           |
| 9   | `tests/jev/run_all.sh` runall-whole covers heavy members                     | tests/jev owner   |
| 10  | `docs/guides/full_suite_runner_guide.md` census block stale (`--sync-guide`) | mechanical        |
| 11  | excluded-set lock needs the operator                                         | operator          |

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

### D5 (fixed) — an UNALLOWLISTED ambient environment read in a gate closure (§11.4.201(6)-(8))
`tests/gates/test_con144_blk_read_order.sh` **C3 FAIL**: `VERDICT: FAIL CM-GATE-ENV-READS-ALLOWLISTED:
gates=209 reads=182 guarded=56 allowlisted=125 uncovered=1 -> scripts/jev/lib_decide.sh:124 JEV_MODEL (ambient)`.
Reproduced directly: `bash scripts/gates/cm_gate_env_reads_allowlisted.sh` FAILs on the real tree. `JEV_MODEL` is
the fallback model id used by `jev_decision_model_id()` and it feeds `jev_inputs_fingerprint()`, i.e. it can
change a decision-layer input from the environment. Every other `scripts/jev/lib_decide.sh` variable already has
an allowlist row of kind `product-runtime`; `JEV_MODEL` was simply forgotten. Fix: that row added in the same
style. Proof: `VERDICT: PASS ... uncovered=0 stale=0 needle=ok`, and C3 in the unit now passes.

### D6 (fixed, but see D16) — a unit that flips on host noise (§11.4.50 non-determinism)
`scripts/codegraph/tests/test_unit_safe.sh` **U23** produced **FAIL (x9) and PASS (w6) on the SAME tree**
("detached launch returns at once with a pids record"): `dt=4` against `[ dt < 4 ]` measured in WHOLE seconds
against a 4 000 ms stub — zero slack at 1 s granularity. Three successive causes, each measured, each removed:
whole-second measurement -> milliseconds; a 4 000 ms stub against a 3 000 ms bound -> a 12 000 ms stub; and then
a measured `dt_ms=3571` launch on a loaded host, which no absolute bound survives -> the bound is now **half the
stub's sleep** (6 000 ms), which is what the case actually claims (the launch did not wait for the child) and
still catches a non-detached launch, which would block the full 12 s.
CAVEAT, measured after the fix: U23 is green N=3, but the SAME unit has another load-sensitive case —
**U42** ("dbinfo never COUNTs the nodes table ... instant even over a 300M-row view") wraps its probe in
`timeout 10`, and on a host at load ~33 that timeout is consumed by interpreter startup plus the SQLite open
(`b=0(124=timeout: full COUNT)`), so the unit still fails under load for a reason that is not the behaviour it
tests. That case is D16's class, not U23's, and I did not invent a new budget for it.

### D7 (not fixed — pre-existing mutation survivor, needs the patch owner)
`scripts/codegraph/tests/test_resolve1_mutations.sh` **M4 FAIL**: mutant M4 removes the memo reset at
`initialize()` entry and requires **R3** to turn RED; R3 stays GREEN, so the mutant survives. Verified to
**pre-date CON-661**: applying M4 to the pre-fix `resolve1.py` (git show 8585e5d3^) and running `ONLY=R3` gives
`RESULT R3 PASS` — R3 is blind to the initialize() anchor it is supposed to defend (§11.4.115(F): a guard never
observed failing is unvalidated instrumentation). Fixing it needs a case that re-initializes AFTER new files are
indexed, which belongs to the patch's owner. M1-M3, M5 and the new M6 are each killed.

### D8 (fixed) — a second unit whose SKIP the runner reads as a FAIL
`scripts/multitrack/test_multitrack_sessions_balance_autoselect.sh:80` emitted
`SKIP: no outer project root: canon is not nested in a consumer reason=topology_unsupported` + `exit 77` on ONE
line — the same class as D3, confirmed by the run (rc 77, last line not `SKIP reason=` -> FAIL). Two more units
carried the same bug in a shared helper: `tests/scaling/test_parallel_scaling.sh` and
`tests/security/test_ddos_resilience.sh` both define `skip() { printf 'SKIP %s\nRESULT: SKIP\n' "$1"; exit 77; }`
— the skip line is printed, then `RESULT: SKIP` becomes the last line, so the runner read every host-noise skip as
a FAIL; and `scripts/multitrack/test_multitrack_sessions_pid_status.sh:135` had the one-line shape again.
All four fixed: detail first, then `SKIP reason=<closed code>` last, each call site given its code
(`topology_unsupported` for an absent tool/topology, `hardware_not_present` for host capacity).
Verdicts after the fix: `test_multitrack_sessions_balance_autoselect.sh` SKIP, `..._pid_status.sh` SKIP,
`test_parallel_scaling.sh` SKIP (`host_saturated`, load 44 > 2 x nproc 32 — self-clearing by design),
`test_ddos_resilience.sh` **PASS** (it ran to completion, so the helper still lets the real path run).
Note on un-skip: the scaling skip fires only on host load, so it clears itself on an idle host; this host was
loaded to ~38 by the classification sweep itself plus another agent's work, which is exactly the condition the
skip exists for. A crude scan for the shape across `git ls-files '*.sh'` returned 54 candidate sites, most of them
fixture text inside mutation tests — a LEAD, not 54 findings (§11.4.194(6)(b)); four were verified by running the
unit, the rest are untriaged.

### D9 (fixed) — a missing PREREQUISITE reported as a FAIL (installed-extension provenance)
`tests/pi-constitution/test_provenance.sh` P1 asserts the installed `~/.pi/agent/extensions/pi-constitution.ts`
is byte-identical to the source. The suite runner gives every unit an ISOLATED HOME, so nothing is installed and
the case could never pass -> `provenance FAILED` -> `tests/pi-constitution/run_all.sh` FAILED. The install is a
prerequisite, not a property of the repository (§11.4.3 / §11.4.69). Fix: the absent case is an honest `skip`
(line kept), the file ends with `SKIP reason=artifact_not_yet_built` + exit 77, and `run_all.sh` now
distinguishes a member's 77 from a failure (validating the code against the closed set) and re-emits
`SKIP reason=<first code>` after listing every skipped member with its own code — a SKIP is still not a PASS.
Proof, both directions: with the extension installed in a scratch HOME -> `rc=0`, "installed ... identical to
source", `provenance: PASS 13 FAIL 0` (un-skip); without it -> `rc=77`, `SKIP reason=artifact_not_yet_built`.

### D10 (fixed) — §11.4.44 revision headers missing on 6 committed documents
`tests/testing/doc_header_scaffold.sh` T11a FAIL: `MISSING docs/qa/jev_calibration_2026_12_05/09-contract.md`,
`.../RESULTS.md`, `docs/qa/proxy_eval_2026_12_05/INTEGRATION.md`, `.../MANIFEST.md`,
`docs/qa/toon_evaluation_2026-12-04/evidence/table_cl100k.md`, `.../table_o200k.md` (plus this report, which the
same tool then created). Fixed with the sanctioned creator (`doc_header_scaffold.py --apply`, `created=7`, gate
now `VERDICT: PASS`). Durable follow-up: the QA-pack GENERATORS must emit the header, or the next regeneration
re-introduces the debt — that part is not mine to change.

### D11 (not fixed — operator/other agent) — 4 orphan documents (§11.4.212)
`scripts/gates/cm_doc_reachability.sh` on the real tree: `FAIL — 4 orphan document(s) out of 1085`.
`docs/scripts/cm_wizard_ui_block_consistent.md`, `docs/scripts/gen_logo_ascii.md`,
`docs/scripts/sync_wizard_ui_block.sh.md`, `docs/scripts/wizard_ui.md`. All four are CON-651 companion docs, and
the live checkout currently has an in-flight **rename** of one of them (`docs/scripts/sync_wizard_ui_block.sh.md
-> sync_wizard_ui_block.md`), so fixing the links now would collide with that work. This is also why
`scripts/gates/cm_doc_reachability_mutation_test.sh` **G0 FAILs** ("real repository returned rc=1, expected 0") —
the gate is correct, the repository is not clean.

### D12 (not fixed — needs an owner decision) — README badge row is stale and claims readiness it does not have
`compute_badges.sh --check` -> MISMATCH. README says `gates-208/208`, `mutation__tests-214`,
`twins-7/7_current-green`, `readiness-ready-green`; computed is `209/209`, `215`, `6/7 RED`, `blocked RED`.
So the README advertises **ready** while the machine says **blocked** (§11.4.259 machine-derived badges,
§11.4.6). Not regenerated here: the truthful row flips Readiness to `blocked`, which is a readiness claim for the
repository owner, not a side effect of a suite-classification change.

### D14 (FIXED for jev; three others re-classified from measurement) — the "5 long units" were being CUT OFF, and the cut hid real failures

**The defect was not that the units are slow. It was that a truncated unit reports a result the sweep never obtained.**
A `TIMEOUT` row in this report names the unit and nothing else: which members had already run, which failed, and
where the budget went were all discarded with the killed process. Re-running the units under a declared cap
(2026-12-05, load 23.9 on 16 cores, §11.4.6 — every figure below is measured here, none inferred) shows that two
of the "timeouts" were in fact **FAILING units whose failures the truncation had hidden**.

First, the sweep's budget, read from the runner rather than assumed: `scripts/full_suite/run_full_suite.py:3692`
gives **900 s per unit, doubled to 1800 s only for `go-test` runners and for a path ending in `run_all.sh`**.
Second, and decisively, the runner does not run most of these as units at all: for a `runall-members` row
(`run_full_suite.py:2620-2632`) the `run_all.sh` entry is planned `run=False` and **each default member becomes its
own unit**, so the truncation only happens where a row is `runall-whole` or `runall-quick`.

| # | unit | manifest runner | what the sweep actually runs | measured | verdict |
| --- | --- | --- | --- | --- | --- |
| 1 | `scripts/fastcycle/tests/run_all.sh` | `runall-members` | 165 separate member units at 900 s; the entry itself is not run | 71 of 165 members in 5400 s (4 cut at its own 240 s per-member bound, 8 FAIL); projected full run ~3.5 h | already decomposed — no budget change needed |
| 2 | `tests/sync/run_all.sh` | `runall-members` | 9 default members as their own units | whole run cut at 1920 s inside `test_faults` (heavy tier); default members measured: integration 145 s, e2e 8 s, security 29 s, determinism 34 s, ui 19 s, `test_full_automation` **FAILED**, `test_hardening` **FAILED** | already decomposed — see D17 |
| 3 | `tests/jev/run_all.sh` | **was `runall-whole` → now `runall-members`** | was ONE unit at 1800 s for 65 members | 23 of 65 members in 1920 s (rc 124) | **FIXED** — 66 units at 900 s each |
| 4 | `tests/extensions/run_all.sh` | `runall-quick` | ONE unit at 1800 s for 18 members | **783.63 s, rc 1, completes** — and FAILS on two real defects | fits its budget; the truncation was the only defect — see D17 |
| 5 | `scripts/gates/cm_killpg_pgid_guard_scope_selftest.sh` | single file | ONE unit at 900 s | **571.49 s, rc 0, 275 `OK:` lines, `SCOPE TEST PASS`** | fits at this load with 37 % headroom; load-sensitive (D16 class) |

**The fix, per unit.** #3 is the only one whose *shape* was wrong, and the manifest gate had already named the
remedy in its own words — `tests/jev/run_all.sh: runall-whole covers heavy members [...] (use runall-quick or
runall-members)`. Its row is now `runall-members`, so the 65 default members each get their own 900 s unit and a
slow member can no longer starve the other 64; the two heavy members move to the tier they were always declared
in and still run under `--include-heavy` (§11.4.40). Nothing is skipped and no assertion is weakened: `--verify-manifest`
went from **20 problems to 19, with exactly one removed and none added** (the jev rule violation), and a direct
call to the runner's own `plan()` confirms 66 runnable units at 900 s where there was one at 1800 s.

#1, #2 and #5 need no budget change; each is either already decomposed by the runner or completes inside its
budget. What remains wrong in them is not the budget but the *reporting* (D17, D18). No timeout was raised.

### D13 (not fixed — cause UNCONFIRMED, needs the pi-constitution suite owner)
`tests/pi-constitution/run_all.sh` still fails after D9, now on the `cli` member:
`FAIL cli sandbox pi runs (expected [0] got [1])` and the same for the player repo. The unit runs a real
`pi --print` turn asking for the `pi-constitution-doctor` tool; with the runner's isolated HOME the doctor
extension is not installed, so the tool cannot be invoked. **I could not confirm the cause**: re-running the same
command by hand in an isolated HOME did not reproduce rc=1 — it timed out (`rc=124`, "This operation was
aborted"), which under `pi_ran`'s own rule is a SKIP-with-reason, not a FAIL. `pi_ran` only prints
`expected [0] got [1]`, so the real pi output is not in the log. Recorded as UNCONFIRMED rather than guessed
(§11.4.6). What is clear: the leg depends on a provider session plus an installed extension that the runner's
isolation removes, so it should be a SKIP-with-reason (`artifact_not_yet_built` / `operator_attended`), not a
FAIL.

### D15 (not fixed — reported, needs a design decision)
`tests/toon/test_*.py` (six files) require the third-party `toon_format` package; it is not installed here, so
`toon_payload` degrades to `reason="toon_unavailable"` and every encoder case FAILs —
`tests/toon/test_property.py` measured **PASS 1 FAIL 400**, `test_unit.py` **PASS 39 FAIL 54**. Whether this
should SKIP-with-reason (`hardware_not_present`, the precedent used for the absent `lumen` binary) or stay a real
failure depends on whether `toon_format` is a declared prerequisite: a blanket file-level skip would ALSO hide the
39 legitimately-passing degradation cases, so the honest fix is per-case tagging in the six files. Not done here —
a blanket `|| skip` is exactly what CON-661 forbids.

### D16 (not fixed — performance budgets that fail under host load, needs each owner)
Two units fail ONLY on a wall-clock budget while their assertions pass:
`scripts/hooks/test_guard_destructive_paths.sh` — 1 failure of its whole suite,
`FAIL [perf: 8000 chained functions] expected rc=0 within 6s, got rc=0 in 7.5s` (the guard's own verdict was
rc=0, i.e. correct, and only the budget missed); and `scripts/label-sync/render/tests/test_render.sh` —
`FAIL A4 statusline latency -- avg 107ms`; and `scripts/codegraph/tests/test_unit_safe.sh` **U42** (see the
D6 caveat). All reproduce on a host at load ~33 (another agent's work plus this
classification sweep) and neither is a behaviour defect. The fix pattern is the one applied to D6/U23 — express
the budget relative to a measured baseline, or SKIP on a measured load condition as
`tests/scaling/test_parallel_scaling.sh` does — but picking the new budget belongs to each script's owner; a
number invented here would be a guess (§11.4.6). Not fixed.

### D17 (NEW — found only because D14's truncation was removed) — two real, reproducible defects inside the units the sweep had reported as TIMEOUT

Neither was visible in the original sweep: a `TIMEOUT` row says nothing about the members that had already run.
Both reproduce **standalone and off the sweep**, so neither is load- or ordering-dependent, and both were
re-run individually to confirm it rather than read off a single harness pass (§11.4.199, §11.4.6):

- `tests/extensions/test_link_authority.sh` — **LA-T4**, 67 s standalone, rc 1:
  `the authority wrote 1 entr(ies) OUTSIDE the project through an escaping .pi/ symlink`. An installer whose
  write target is reached through a symlink that leaves the project is the §11.4.252 fail-open shape, and the
  unit's own check exists because that is exactly what it is meant to refuse. Security-relevant: needs the
  installer's owner, not a suite-mechanics fix.
- `tests/extensions/test_relinked_counter.sh` — **C1 and C3**, 15 s standalone, `PASS 13 FAIL 2`:
  `C1 the link now resolves to the canonical source (missing [-> …/plugins/pi-constitution/pi-constitution.ts])`
  and `C3 installed counts the fresh links (missing [installed=12] in: … installed=13 …)`. A relinked symlink
  points at a target it did not before, and the installed counter is off by one — an accounting defect in the
  same installer, which would make a later "is it wired?" answer wrong in the reassuring direction.

`tests/sync/run_all.sh` contributes two more of the same kind: `test_full_automation` and `test_hardening`
FAILED inside the run that the sweep cut at 1920 s, and neither was ever reported. They are *not* re-diagnosed
here (the same run was under the same load, so the honest statement is "refused, not yet root-caused"), and they
are listed so that the next full pass starts from a known set rather than rediscovering them.

### D18 (NEW — suite mechanics) — a member cut at its own bound is reported FAIL by `run_all.sh`, while the runner would have given it 900 s

`scripts/fastcycle/tests/run_all.sh` bounds each member at `FASTCYCLE_TEST_TIMEOUT` (default **240 s**, its own
header calls the value "engineering guess, not data"), and prints `TIMEOUT <name>` then counts it **FAIL**. The
full-suite runner gives that same member **900 s** as its own unit. The two budgets disagree by a factor of 3.75,
so a member that is merely slow is reported as a defect by one harness and as a pass by the other.

Measured on this host: **71 of 165** members inside 5400 s, of which **4 members were cut at the 240 s bound**
(`test_baseline_replay_r2_findings.sh`, `test_collect_baseline_red.sh`, `test_consumer_migrate_red.sh`,
`test_consumer_required_mutations.sh`) and 8 FAILed. Those 4 consume 960 s — over half of the base 900 s unit
budget — purely in bounds. This is the D16 class (a fixed wall-clock bound where the honest oracle is a measured
baseline) applied to a *per-member* bound rather than a performance assertion, and the per-file header
`# fastcycle-timeout-s: N` is already the sanctioned place to record a measured need. Not fixed here: which of
the four is genuinely long and which merely slow under load needs each file timed alone, which is the owners'
work, and inventing four numbers here would be the guess §11.4.6 forbids.

`tests/gates/test_gate_env_census_jq_regions.sh` (rc 3, 5 KNOWN-FAIL cases K1-K5 -> CON-047) and
`tests/gates/test_gate_env_census_closure.sh` are rows in `config/full_suite_known_failures.tsv`; the real runner
counts them PASS-FULL-WITH-KNOWN. A triage harness that ignores that table reports them as FAIL — mine did, and
they are excluded here.

## 1a. Remediation of D12 / D15 / D16 (CON-668, 2026-12-05)

**D12 (FIXED).** The stale badges were **Gates** (`209/209` -> `215/215 paired`) and **Mutation**
(`215` -> `221`): six gates with their paired mutation tests landed after the last regeneration. Twins and
Readiness no longer disagreed by the time of this pass (D4's regeneration had already made them true).
`compute_badges.sh --check` was **NOT blind** — measured: it returned MISMATCH/rc 1 on the stale row, and it
also catches a backdated value, a flipped colour, a removed badge, an appended badge and a stale duplicate
row (five probes, all CAUGHT). The drift persisted because nothing **ran** it: the only seam in the tree that
asserts the row is `scripts/badges/test_static_badges.sh` (manifest row, `default` tier — it failed exactly
on `FAIL real README --check exits 0`) plus the release/landing seams, and this suite could not run as a
suite (section 0). Root cause: detection pressure, not a defective check (§11.4.226(6)). Fixed with the
sanctioned writer (`scripts/testing/update_readme_badges.sh`) plus the README twins
(`export_docs_formats.sh --only-stale`, §11.4.59); the guard unit is now green (64/0) instead of red.

**D15 (FIXED in part; one design question OPEN, operator decision requested).** Measured: `toon_format`
IS installed on this host (`~/.local/lib/python3.14/site-packages`, v1.2.0); with the real `HOME` all six
suites are green (185/1601/366/33/28/5, zero skips); under the runner's isolated `HOME` four suites CRASH
and two report the numbers in this report. So the cause is the isolation removing the user site-packages,
not a missing dependency and not a conformance defect — the D9 class. Fixed the determined part: every
suite and `run_all.sh` now emit `SKIP reason=artifact_not_yet_built` + exit 77 (never a crash, never a
FAIL), and `test_mutation.py` refuses to run and never scores a skipping member as a killed mutant.
Remaining design question (per-case tagging vs whole-unit skip) is written up with a recommendation in
`docs/operator_decisions/2026-12-05_d15_toon_prerequisite_decision.md`.

**D16 (FIXED — three units, each measured first).**
| unit | measurement | honest fix |
|---|---|---|
| `scripts/hooks/test_guard_bypasses.py` (`perf:` cases) | 8000-chained-functions: CHILD CPU 4.59-4.74 s (3 % spread) vs WALL 6.82-8.20 s at load 25-30; the 6 s wall budget was therefore exceeded by scheduling delay only | `timed_check` now bounds the child CPU at the SAME per-case budget, plus a separate generous wall hang bound (`max(30 s, 6x budget)`); the verdict (rc) assertion is unchanged |
| `scripts/label-sync/render/tests/test_render.sh` A4 | statusline 32 ms CPU / 55-107 ms wall per invocation against a 4 ms CPU / 11 ms wall bare spawn | split: **A4** = child-CPU work bound (always judged, same 100 ms budget), **A4b** = wall latency at the same budget judged only on a non-saturated host, else SKIP `hardware_not_present` with the measured load/average; decision isolated in `a4_precondition.sh` and proved both ways by `prove_a4_precondition.sh` (9/9) |
| `scripts/codegraph/tests/test_unit_safe.sh` U42 | probe 0.05-0.08 s wall (0.045 s CPU), 0.06-0.21 s under the runner's `nice -n 15 ionice -c3` prefix at load 20 — the 10 s consumption this report recorded was NOT reproduced here (UNCONFIRMED) | the bound is a HANG guard, not a performance assertion, so it is now 60 s (DATA `U42_PROBE_HANG_S`); no detection power lost — python's sqlite3 caps this CTE at 1e6 rows so a COUNT costs 0.6 s and never tripped 10 s either |
No threshold was raised to "whatever the loaded host produced": every budget number is unchanged or derived
from a measurement, and the load-dependent claims are now preconditioned rather than loosened.


## 2. Classes, counts

| class                                        | units                                                                                                                                                                              |
|----------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| (a) real defect in code under test           | D1, D2 fixed (code); D5 fixed (gate allowlist); D10 fixed (doc headers); open: D7 mutation survivor, D11 orphan docs, D12 stale README badges                                      |
| (b) missing prerequisite -> SKIP-with-reason | D3 + D8 fixed (4 units, `topology_unsupported` / `hardware_not_present`); D9 fixed (`artifact_not_yet_built`); open: D15 (toon_format)                                             |
| (c) non-determinism / host noise             | 2 harness artefacts disproven (fc_timer x8, measured); D6 fixed (U23, measured 1 FAIL / 1 PASS on one tree, N=3 PASS after the fix); PDF export non-determinism reported (D4 note) |
| (d) broken test                              | D2 (missing marker), D3 + D8 (SKIP emission shape), D9 (prerequisite asserted as a failure)                                                                                        |
| UNCONFIRMED                                  | D13 (pi-constitution `cli`: real cause not reproducible)                                                                                                                           |
| (c) open — load-sensitive budgets            | D16 (2 units, timing-only failures, budgets are the owners\' call)                                                                                                                 |
| KNOWN rows (not failures)                    | 2                                                                                                                                                                                  |
| long-by-design, not finished                 | 5 (D14 — re-measured: 1 fixed, 2 already decomposed, 2 fit their budget) |

Closed reason codes used: **`topology_unsupported`** only.

## 3. Coverage of this classification, stated honestly

Units were run with the exact-spawn harness: **172 PASS, 24 FAIL, 1 SKIP, 3 skip-shape ERRORs and 19 TIMEOUTs**
over 219 unit-runs (some units were run twice: once in the 10-worker triage sweep and once again alone, which is
why `scripts/codegraph/tests/test_unit_safe.sh` has both a FAIL and a PASS record — that pair is D6). Two units
were run three times end-to-end after the D6 fix: **PASS, PASS, PASS** (N=3, §11.4.50).

Every FAIL that this report calls REAL was re-run alone through the same spawner and reproduced; every FAIL that
this report calls an artefact was reproduced under the artefact's condition and disproven without it. The 19
TIMEOUTs are units that exceed 15 minutes on this host (`scripts/fastcycle/tests/run_all.sh`,
`tests/jev/run_all.sh`, `tests/sync/run_all.sh`, `tests/extensions/run_all.sh`,
`scripts/codegraph/tests/test_codegraph_mcp_preflight.sh`, `tests/release/test_land_vehicle.sh`,
`tests/gates/test_fastcycle_real_db.sh` and siblings) — **not classified** here, not green. *Correction (D14, re-measured 2026-12-05): the runner gives a `run_all.sh` unit 1800 s, not 900 s, and for a `runall-members` row it does not run the `run_all.sh` at all — it runs each default member as its own 900 s unit. Of the units named here, `tests/extensions/run_all.sh` completes in 783.63 s and FAILS on two real defects (D17), `tests/jev/run_all.sh` was the only one whose shape was wrong and is now decomposed, and the rest are either already decomposed or fit.*

The default tier is 250 entries and several take 5-15 minutes each, so full coverage did not complete in this
session: 250 entries x a multi-minute average is a multi-hour job. Running the real runner — with its tiers,
resume and KNOWN table — is the only way to close the gap, and that needs the manifest gate cleared (section 0):
6 rows owned by CON-651 and one operator acceptance.
