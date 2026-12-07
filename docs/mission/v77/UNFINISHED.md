# v77 Phase 1 — Unfinished-code discovery (exhaustive scan)

**Revision:** 1
**Last modified:** 2026-12-07T00:00:00Z

| Field | Value |
| --- | --- |
| Scope | Whole canon repository (tracked tree; `submodules/` excluded as read-only dependencies) |
| Method | Read-only static scan + per-row manual verification; nothing executed except `git ls-files`, `grep`, `python3` over tracked files |
| Machine companion | [`UNFINISHED.tsv`](UNFINISHED.tsv) — one row per finding, `path / line / class / evidence / called_by / doc_claims / severity` |
| Prior pass | [`../v76/UNFINISHED_CODE.md`](../v76/UNFINISHED_CODE.md) — 55 marker rows, 19 genuine. This pass does not re-count markers; it classifies them and adds five further classes. |

## Table of contents

- [1. What "unfinished" means here, and what the prior scan missed](#1-what-unfinished-means-here-and-what-the-prior-scan-missed)
- [2. Genuine findings — actionable list](#2-genuine-findings--actionable-list)
- [3. Explicitly NOT findings (separated so the list above stays actionable)](#3-explicitly-not-findings-separated-so-the-list-above-stays-actionable)
- [4. Counts](#4-counts)
- [5. Coverage and honest limits](#5-coverage-and-honest-limits)
- [6. Proposed workable items](#6-proposed-workable-items)

## 1. What "unfinished" means here, and what the prior scan missed

The prior pass searched for markers (`TODO` / `FIXME` / `placeholder` / `stub`) and found 55 rows, 19 genuine. That is **one fifth** of the unfinished-code surface. Re-running that search reproduces it exactly, and it also reproduces its dominant false-positive: the largest marker files are this project's **own detectors and ledgers**, whose subject matter *is* the marker vocabulary. `scripts/audit/zero_findings_sweep.sh` (35 hits) defines a finding class called `todo_fixme_placeholder`; `scripts/hooks/credential_scan_lib.sh` (36) names a "placeholder-value allowlist" carrier-strip; `scripts/release/land_vehicle.sh` (23) is built around `--placeholder-re`. A marker search over this repo therefore measures, in the main, **how well the repo detects markers**.

This pass added five classes the marker search cannot see:

1. **Artifacts that are referenced but do not exist** — a gate, runner or manifest names a path the repository does not contain.
2. **Code that exists but nothing calls** — including code whose own header says it is not wired.
3. **Stubs that report success** — functions whose body prints what a working function would print.
4. **Branches/flags that terminate in `not implemented`** — reachable surface that refuses on purpose.
5. **In-source disclosures** — this repo's culture is to write the gap into the code. Those comments are the best unfinished-code index the repo has, and no marker search finds them (`CT-5 ... wholly unimplemented`, `NOT built`, `NOT wired into`).

## 2. Genuine findings — actionable list

### 2.1 Stubs that report success (highest severity: the docs describe them as working)

| # | path:line | What it claims | What it does | Callers | Tests |
| --- | --- | --- | --- | --- | --- |
| 1 | `scripts/token_efficiency/context_compactor.sh:42` | `cc_prune_stale_results` — "Mark old results as prunable … list of prunable result indices" | prints `Prune results before turn N`; returns nothing, prunes nothing | **0** | **0** |
| 2 | `scripts/token_efficiency/context_compactor.sh:55` | `cc_summarize_old_thinking` — "Compress old thinking blocks to key-decisions-only" | one `echo`; no compression, no return value | **0** | **0** |
| 3 | `scripts/token_efficiency/context_compactor.sh:62` | `cc_preserve_governance` — an invariant "enforced" by a function | body is `:` — cannot pass, cannot fail, cannot be observed | **0** | **0** |
| 4 | `scripts/token_efficiency/context_compactor.sh:29,71` | `cc_should_compact` / `cc_get_context_stats` read a live context | read `CC_CURRENT_TURN` / `CC_TOOL_RESULTS`, environment variables **no script in the repo sets** | **0** | **0** |

Evidence that the file is dead and untested: `grep -rn "cc_should_compact\|cc_prune_stale_results\|cc_summarize_old_thinking\|cc_preserve_governance\|cc_get_context_stats"` over `*.sh *.py *.go *.yaml *.yml *.json` returns **only the file itself**; `grep -rn context_compactor tests/` returns nothing.

**Doc conflict (worth noting, because it is the honest half of the story):** `docs/scripts/context_compactor.md` (the §11.4.18 companion) still leads with *"§11.4.141 M7 implementation. Prunes stale tool-results and old thinking from long sessions"* and tabulates `cc_prune_stale_results` as "Mark old results as prunable". `docs/manuals/token_efficiency_manual.md` has since been corrected — line 242 says *"describing the `cc_*` group as if it pruned a context would be a bluff; what exists is a threshold predicate over caller-supplied"* — so the manual and the companion guide now contradict each other. The manual is right.

### 2.2 Referenced but missing on disk

Fourteen paths. Split by whether anything **runs** them or merely **names** them in a comment — the distinction decides severity.

| # | path | How it is reached | Severity |
| --- | --- | --- | --- |
| 5 | `scripts/commit_all.sh` | comment-only: `cm_hooks_never_block_push.sh:83` (absent ⇒ skip), `doc_integrity_gate.sh:7`, `credential_scan_lib.sh` | medium — §2/§11.4.22 name it; `cm_commit_docs_exists.sh:32` already records *"this repo is one: measured 2026-12-07, no lightweight doc-sync wrapper exists"* |
| 6 | `scripts/commit-push-all.sh` | **gate contract**: `cm_dedicated_hook_validation_script.sh:83` `REL` knob, `:100-104` (FAIL when hooks are wired and the script is absent, SKIP otherwise) | medium — the §11.4.234(A) named binding does not exist in the canon |
| 7 | `scripts/commit_docs.sh` | ratchet: `cm_commit_docs_exists.sh` + its baseline | medium |
| 8 | `scripts/push-all.sh` | comment-only: `cm_hooks_never_block_push.sh:29,83` | low |
| 9 | `scripts/testing/generate_fixed_summary.sh` | **functional fallback**: `cm_fixed_column_alignment.sh:106` candidate list (a substitute, `generate_summaries.sh`, exists) | medium — §11.4.53 calls this exact path "canonical" |
| 10 | `scripts/testing/sync_all_markdown_exports.sh` | **guarded seam**: `CM-DOC-INTEGRITY-VALIDATION.gate.sh:60-67` → `say_pend` forever | medium — invariant (iii) can never turn green |
| 11 | `scripts/hooks/agent_registry_writer.sh` | comment-only: `heartbeat.sh:16,45,92,103`, `completion_probe.sh:18,30`, `sc006_exercise.sh:19` | medium |
| 12 | `scripts/lib/host_session_safety.sh` | **functional resolution chain**: `multitrack_host_budget.sh:35,65,70,100,108,125`; guarded skip in `test_host_limits_red.sh:47` | medium |
| 13 | `scripts/hooks/review_dispatch_guard.sh` | comment-only: `precheck_pack_build.sh:37,88`, `precheck_pack_build_run.py:52` | medium |
| 14 | `scripts/testing/meta_test_false_positive_proof.sh` | comment-only: `catchset_compare.py:68,90,301`; `test_metatest_per_mutant_red.sh:43` already notes the tests never invoke it | medium |
| 15 | `scripts/codegraph_sync.sh` | comment-only: `cm_codegraph_single_writer.sh:13` | low |
| 15b | `docs/scripts/mechanical_tools.md`, `docs/scripts/catalog_engine_parse_gate.md`, `docs/scripts/codegraph_sync.md`, `docs/scripts/run_all_toon_tests.md` | 4 §11.4.18 companions that document a script existing nowhere (verified by a whole-tree that-name search; the other 10 apparent orphans resolve under the `docs/scripts/<dir-leaf>_<name>.md` convention) | low |

The companion-guide directory has its own small orphan set, verified by a whole-tree that-name search: of 1,560 `docs/scripts/*.md` companions, **4 name a script that exists nowhere** — `mechanical_tools`, `catalog_engine_parse_gate`, `codegraph_sync` (row 15 above) and `run_all_toon_tests`. The other 10 unmatched names resolve once the `docs/scripts/<dir-leaf>_<name>.md` naming convention is applied (`lib_control_needle` → `scripts/gates/lib/control_needle.sh`, `deepwiki_py` → `scripts/deepwiki/deepwiki.py`, `custody_schema` → `scripts/custody/custody_schema.sql`, `protected_paths` → `scripts/lib/protected_paths.list`, and so on), so they are not orphans.

Recommendation for this class: each of these is a **one-line decision** — land the file, or delete the reference. Leaving a comment that names a file nobody can run is the §11.4.196(F) *configured ≠ in use* failure at the documentation layer.

### 2.3 Reachable surface that terminates in "not implemented"

| # | path:line | Surface | Behaviour |
| --- | --- | --- | --- |
| 16 | `scripts/forge/forge.sh:92` | `--asset` | `fg_usage_err "--asset is not implemented yet (release assets are a later phase)" not_implemented` — a routable flag that can only fail |
| 17 | `scripts/constitution_cmd/constitution_cmd.sh:275` | `extensions update` | `die "extensions update is not implemented (the extension engine has no update command; remove and add to change a version)"` |
| 18 | `scripts/jev/jev-place.sh:147` | §11.4.291(D) post-degradation recovery hold window | *"NOT built"* |
| 19 | `scripts/jev/jev-place.sh:523` | §11.4.291(A.1) waiver/attestation override | records `override_id:null`, `override_note:"no override path is built"` |
| 20 | `scripts/gates/lib/wiring_sweep_precondition.sh:18` | §11.4.233 wiring precondition sweep | *"deliberately NOT implemented here, NOT stubbed"* |
| 21 | `scripts/gates/cm_workable_items_md_db_in_sync.sh:207` | GHOST finding class | *"deliberately NOT implemented"* — a whole finding class the gate cannot emit |
| 22 | `scripts/gates/cm_unchallenged_capability_blocks_release.sh:78` | node-id parsing | *"deliberately NOT implemented"* — capability rows matched by file only |
| 23 | `scripts/fastcycle/cycle/cycle_report.py:147` | `BULK_WRITE` row classification | *"NOT implemented"* |

### 2.4 Exists but nothing wired to it

| # | path:line | Component | Evidence |
| --- | --- | --- | --- |
| 24 | `scripts/fastcycle/gates/verdict_cache.py:87` | verdict cache | own header: a check "is NOT implemented here"; `gate_runner_order.py:93`: *"cache integration (T-C01's gates/verdict_cache.py) is NOT wired into"* the runner |
| 25 | `scripts/fastcycle/review/tower_detector.sh:27` | §11.4.250 heuristic-tower detector | *"It is NOT wired into any build/review/dispatch gate by this"*; only `test_tower_detector_red.sh` calls it |
| 26 | `scripts/gates/cm_antimess_level_triggered_loop.sh:204` | §11.4.233 anti-mess loop | the gate's FAIL branch is exactly *"no in-repo pipeline seam (scripts/lib/*.sh) invokes `<runner>`"*. **Not executed in this pass** — read from the gate's own message, so current verdict is `UNCONFIRMED` |

### 2.5 Honest in-source disclosures that are already tracked

| # | path:line | Gap | Tracker |
| --- | --- | --- | --- |
| 27 | `scripts/fastcycle/verify/plan_struct_check.py:146` | CT-5 analyzer-task self-validation triple, *"wholly unimplemented across all THREE review rounds"* | ATM-1109 (in-source) — T179 correctly **not** reported done |
| 28 | `scripts/post_update_hook.sh:1072` | a decision-key layer *"not yet wired"* at that stage | none found |
| 29 | `scripts/extensions/probe_bridge_layers.sh:192` | `rpc-server.cpp present but not yet built` | none found |
| 30 | `scripts/pr/lib/provider.sh:155,313,318` | per-provider verbs that no adapter implements are REFUSED as `provider_unimplemented` (refuse-never-guess, by design) | n/a |

### 2.6 Aggregate debt (not 451 separate findings — one finding)

`scripts/gates/gate_ledger_deferrals.tsv` carries **451** non-comment rows: named `CM-*` gates with no implementation in either gate site, each registered as a tracked deferral. Verified consistent — **zero** of the 451 rows has a gate file on disk, so the ledger is not stale; the debt is real and §11.4.227(A)-tracked. This is the single largest unfinished-code class in the repository and it is the one class that is genuinely *managed*.

## 3. Explicitly NOT findings (separated so the list above stays actionable)

| Class | Files | Why it is not a finding |
| --- | --- | --- |
| **Detector vocabulary** | `scripts/audit/zero_findings_sweep.sh` (35), `scripts/hooks/credential_scan_lib.sh` (36), `scripts/gates/gate_ledger.sh` (30), `scripts/fastcycle/verify/plan_struct_check.py` (78 of 79), `scripts/release/land_vehicle.sh` (23), `scripts/hooks/guard-destructive-paths.py` (15), `cm_rule_binds_to_seam.sh` (11), `cm_live_evidence_has_real_target_fields.sh` (11), `run_full_suite.py` (13), `render_release_entry.py` (10), `fc_common.py` (8), `fc_supervisor.py` (8) | the marker string **is the detector's subject** — counting it is counting the detector's own pattern list |
| **Mutation harness / fixtures** | `tests/lib/test_tmp_sweep_guard.sh` (41), `tests/release/test_tag_and_release.sh` (37), `scripts/extensions/install_speckit_superpowers_bridge_test.sh` (30), `tests/audit/test_zero_findings_sweep.sh` (28), `scripts/gates/fixtures/…/needle_gate.sh`, `scripts/multitrack/rb05_fixtures/mock_claude.sh` | planted stubs that exist so a test can prove a gate catches them (§11.4.107(10)) |
| **Frozen evidence** | ~120 probe scripts under `docs/qa/**` and `docs/findings/evidence/**` | archived review-round evidence; never run by the suite |
| **Legitimate abstract base** | `scripts/issue_sync/adapters/base.py:320-332` — 5 × `raise NotImplementedError` | under a `--- to override ---` heading; 5 concrete adapters implement them |
| **Apparent partial adapter** | `scripts/issue_sync/adapters/gitverse.py` | `class GitVerse(Gitea)` inherits 4 of the 5 required verbs — **verified, not a defect** |
| **Guarded forwarder** | `scripts/doc_revision_bump.sh:40` (`implementation missing at %s`) | the implementation exists; the pattern is a §11.4.177 forwarder |
| **Complete manifests** | `config/full_suite_manifest.tsv` (1,419 rows, 1 unresolvable = a dangling-symlink fixture; census 1,128 entry points, **0 without a row**), `config/constitution_rules_sweep.tsv` (122 rows, **0 absent runners**) | positive controls: the two manifest classes show no drift |
| **Glob-discovered gates** | 290 script basenames with no *static* executable reference, of which the `cm_covenant_114_*_propagation.*` family (37) is reached through the covenant propagation suite's glob | static "no caller" is not dead code where discovery is by glob — this is why the class-1 list above is hand-verified rather than machine-emitted |

## 4. Counts

| Class | Rows in `UNFINISHED.tsv` | Of which genuine |
| --- | --- | --- |
| Stub / partial (`GENUINE-STUB` 3 + `GENUINE-PARTIAL` 5) | 8 | 8 |
| Missing artifact (`GENUINE-MISSING`) | 14 | 14 |
| Unimplemented branch/flag (`GENUINE-UNIMPLEMENTED`) | 9 | 9 |
| Exists, nothing wired (`GENUINE-UNWIRED`) | 3 | 3 |
| Aggregate (`GENUINE-AGGREGATE`) | 2 | 2 |
| **Genuine total** | **36** | **36** |
| Negative controls (checked, not defects) | 6 | 0 |
| Detector vocabulary | 12 | 0 |
| Mutation harness (4) + fixture (2) + frozen evidence (1) | 7 | 0 |
| **Data rows in the TSV** | **61** | **36** |

Marker occurrences found by the v76 method across `scripts/` + `tests/` (case-insensitive, whole-word, the v76 vocabulary): **1,997**, in 264 files. Genuine unfinished work among them: **one** direct hit (`plan_struct_check.py:146`, CT-5) plus the disclosures the marker vocabulary does not reach (`NOT built`, `NOT wired into`, `not implemented` — 46 hits, §2.3–§2.5). The marker method's precision on this repo is therefore **under 0.2%**, and the two largest marker files are its own detectors.

## 5. Coverage and honest limits

- **Searched:** all 13,827 tracked files; `git ls-files` was the corpus, so ignore-rules cannot hide a file from the scan.
- **Excluded from "mine":** `submodules/**` (read-only dependencies, §11.4.28) and generated `.html`/`.pdf` twins.
- **Classes 2.1–2.4 are exhaustive** for what a static scan can see; each row was opened and read.
- **Class 1 (never called) is NOT exhaustive.** 290 of 1,474 script basenames have no static executable reference. I hand-classified the high-signal residue (14 gates verified as glob-reached and therefore not dead; 3 genuinely unwired, §2.4). The remaining ~270 were **not** individually opened — most are gates reached by `cm_covenant_*` / gate-suite globs, but that is an inference from the two families I did check, not a measured fact for each name.
- **Shell function bodies:** 4,687 function definitions were parsed, 973 survived the one-line-definition filter as trivial (echo-only / `:`-only), and every one of those that also had no caller sits under `docs/qa/**` (frozen evidence, 573 rows) — **zero in `scripts/` or `tests/`**. A function whose body computes values but performs no side effect (the `context_compactor` shape) is **not** distinguishable by body analysis; it was found by reading. More of that shape may exist; this scan does not claim to have found all of it.
- **Not executed:** no gate, test or suite was run. Every "this gate FAILs" statement is read from the gate's own source, and is marked `UNCONFIRMED` where the runtime state matters.
- **`docs/qa/**`** (~120 evidence scripts) was classified as frozen evidence as a class, not per-file.

## 6. Proposed workable items

| # | Item | Covers |
| --- | --- | --- |
| W1 | Retire or repair `scripts/token_efficiency/context_compactor.sh` and reconcile its §11.4.18 companion guide with the manual (§11.4.106) | §2.1 rows 1-4 |
| W2 | Resolve the 11 referenced-but-missing paths: land each file or delete the reference, one commit per decision | §2.2 rows 5-15 |
| W3 | Give each `not implemented` surface a tracked item or a removed flag (§11.4.197) | §2.3 rows 16-23 |
| W4 | Wire or retire `verdict_cache.py` and `tower_detector.sh`; determine the real verdict of `cm_antimess_level_triggered_loop.sh` | §2.4 rows 24-26 |
| W5 | Add a §11.4.227-style **reference-integrity** gate: every repo-relative `scripts/…` path named in any tracked comment/header must exist (the class that produced rows 5-15 has no gate today) | §2.2 |
| W6 | Extend the unfinished-code census with the five classes in §1 so a future sweep reports genuine findings only | §1, §3 |
