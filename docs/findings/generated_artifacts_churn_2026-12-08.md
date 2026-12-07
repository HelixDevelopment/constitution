# Generated-artefact churn — causal chains and the single-writer gate

**Revision:** 1
**Last modified:** 2026-12-08T00:00:00Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Scope** | efficiency audit v77 acceptance condition 3 — "no generated artefact is committed outside the sync wrapper" |
| **Status** | active |
| **Anchor** | `docs/findings/efficiency_audit_v77.md` §2, §5 condition 3 |
| **Landing** | `CM-GENERATED-ARTIFACTS-SINGLE-WRITER` + `config/generated_artifacts.tsv` + the doc-sync wrapper's doc-link stage |

## 1. What was claimed, and what the tree actually shows

The audit built its table from **commit counts**:

| Claimed class | Commits in 20 h (audit) |
| --- | --- |
| `docs/custody.db` | 14 |
| `config/constitution_rules_sweep.tsv` | 13 |
| `config/full_suite_manifest.tsv` | 10 |
| `README.md` | 10 |
| `scripts/gates/gate_mutation_class_coverage.tsv` | 9 |

"Commit count" is not "generated". The audit's own §2 header says *six of the eight are build
derivatives*, and it labelled all five of the above `generated`. Measured 2026-12-08, only **two** of
those five are produced by a writer anywhere in the tree, one is a **hybrid**, and two have **no
writer at all**. That distinction decides what can be fixed and what would be a false refusal.

## 2. The causal chain, per file

### 2.1 `docs/custody.db` — GENERATED (real)

* **Written by:** `scripts/custody/record_custody_pairs.sh` (records a guard + its RED/GREEN evidence),
  `scripts/custody/custody_sweep.py` (sweep), `scripts/custody/apply_custody_schema.sh` (schema).
* **Committed by:** whatever commit happens to be in flight when the recorder runs — there is no
  commit wrapper in this repository (§3 of the audit's own table is about that).
* **Content:** the §11.4.115(F) machine-written verdict store — one `guard_registry` row plus a RED
  and a GREEN verdict per guarded item, plus rows naming the evidence files.
* **Verdict: genuinely generated.** Its cause is a gate/custody/pin change **or a recorded custody
  pair**, and the gate now enforces exactly that.

### 2.2 `config/full_suite_manifest.tsv` — GENERATED (real)

* **Written by:** `bash scripts/run_full_suite.sh --generate-manifest --write` (its own header says so).
* **Committed by:** the commit that added/removed/reclassified a test entry point — or, measured, a
  curated row edit with nothing else in the commit (`a1aaee5e`: one tier flipped `default` → `heavy`).
* **Cause:** a census change **anywhere in the tree** (`tests/`, `docs/qa/`, `scripts/`) or a runner
  change. Measured false refusal closed while building the gate: `0d4a2834` removed a row legitimately
  because `tests/test_run_full_suite.sh` and `tests/testing/test_compute_badges.sh` changed — a source
  set restricted to `scripts/` would have called that uncaused.
* **Verdict: genuinely generated, already has an EQUALITY gate** (`CM-FULL-SUITE-MANIFEST-COMPLETE`
  re-verifies HEAD's manifest against HEAD's census). Churn here is **caused** churn.

### 2.3 `README.md` — HYBRID (prose + two generated sections)

* **Written by:** hand edits (prose) **plus** `scripts/testing/update_readme_badges.sh` (the badge row)
  and `scripts/testing/update_readme_doc_links.sh` (the §11.4.57 table).
* **Committed by:** every doc commit.
* **The real defect found:** the badge row was already a stage of the doc-sync wrapper
  (`scripts/testing/sync_issues_docs.sh`), but the **doc-link table was not** — measured: `0`
  invocations from the wrapper, `1` from `scripts/release/release_all.sh`. So one of README's two
  generated sections had a writer path **outside** the sync wrapper, which is precisely condition 3.
  §11.4.57 says the generator "is invoked from `sync_issues_docs.sh` AND
  `sync_integration_status.sh`"; the first half was simply absent.
* **Verdict: hybrid — cannot be gated by a same-commit-cause rule** (that would fire on every prose
  edit). Its generated sections are covered by the EQUALITY gates
  `CM-README-BADGES-MATCH-COMPUTED` and `CM-README-DOC-LINK-FRESHNESS`.

### 2.4 `config/constitution_rules_sweep.tsv` — NOT GENERATED (audit mis-classified)

* **Writers found:** **none.** Zero write sites in the tree (measured: no `>`/`>>`/`tee`/`write`
  reference to this path in any `.sh` or `.py`).
* **Readers:** `scripts/verify-all-constitution-rules.sh` (the sweep), `scripts/lib/constitution_rule_audits.sh`,
  `scripts/gates/cm_gate_reconciled_not_fake_passed.sh`.
* **Its own header:** *"The set is DATA, checked in, reviewed like code, and read by the sweep at run
  time."*
* **Its diffs are pure additions as gates land:** `+25 -0` (a0e008e0), `+15 -0` (b7e162fc), `+14 -0`
  (07757f3f), `+21 -0` (11ac58ef), `+36 -0` (e8fcfe7a) … `git log --numstat`.
* **Verdict: hand-declared registry.** Declaring it a derivative would demand a regeneration marker
  for a hand review that legitimately happened — a §11.4.201(1) false refusal. It is **not** declared.

### 2.5 `scripts/gates/gate_mutation_class_coverage.tsv` — NOT GENERATED (audit mis-classified)

* **Writer found:** **none.** It is **read and validated** by `scripts/gates/cm_gate_mutation_class.sh`
  (`COVERAGE_ROW_MALFORMED`, `COVERAGE_CLASS_INVALID`, `COVERAGE_DUPLICATE_ROW`,
  `COVERAGE_EVIDENCE_MISSING`, `COVERAGE_ROW_GATE_MISSING`). No code appends to it.
* **Its header:** *"the DECLARED coverage set"*, columns `<gate>\t<class>\t<evidence>` — the evidence
  column is a human-read citation, which a generator cannot invent.
* **Its diffs:** additions as gates land (`+166 -2`, `+63 -0`, `+48 -0`, …).
* **Verdict: hand-declared registry.** Not declared.

## 3. The gap the audit missed: the export twins

While establishing the causal chains, a churn class **not in the audit's table** measured larger than
any of the five:

* 28 tracked `<X>.html` / `<X>.pdf` twins of tracked `<X>.md` documents exist.
* **9 of the last 12 commits that touched `AGENTS.html` did not touch `AGENTS.md`.** The twin lagged
  its own source by two days; the wave commit `2a9eb47e` records the repair in its own message:
  *"Twins last generated at 8c65c8c5 (12-05 22:34); the 5 governance sources were committed AFTER that
  (12-06/12-07), diff of 41 insertions was missing. 12 twins regenerated."*
* The same commit string in the badge row is `Twins 2/7 current` in README at the time of this
  measurement, computed `5/7`.

That is the textbook shape: a derivative riding a commit that is not its cause.

## 4. The fix: one writer path per generated artefact

| Artefact | Sole writer path | Change made |
| --- | --- | --- |
| `README.md` badge row | `scripts/testing/sync_issues_docs.sh` stage 1 | already a stage; unchanged |
| `README.md` doc-link table | `scripts/testing/sync_issues_docs.sh` **stage 4** | **ADDED** — §11.4.57's generator was never invoked from the wrapper |
| `docs/Issues.md` / `docs/Fixed.md` | wrapper stage 2 (`workable-items sync db-to-md`) | unchanged |
| `docs/*_Summary.md` | wrapper stage 3 (`generate_summaries.sh`) | unchanged |
| every `.html` / `.pdf` twin | wrapper stage 5 (`export_docs_formats.sh`) | unchanged |
| `config/full_suite_manifest.tsv` | `run_full_suite.sh --generate-manifest --write` | unchanged; already the only writer |
| `docs/custody.db` | `record_custody_pairs.sh` / `custody_sweep.py` / `apply_custody_schema.sh` | unchanged; already the only writers |

**Ordering is load-bearing and the first draft got it wrong.** The doc-link stage was first placed
immediately after the badge stage, i.e. *before* the summaries. The summaries stage **bumps** the
`**Revision:**` headers it rewrites (`Issues_Summary.md: update (Revision 1 -> 2)`), and the doc-link
table reads those headers — so running before it leaves the table **one revision stale on every single
run**, a permanent self-inflicted staleness that `CM-README-DOC-LINK-FRESHNESS` would then fail
forever. The stage therefore sits at 4, after the summaries and before the formats export, so the
exported README twins carry the final table. The stage numbers moved `0..3` → `1..5` with it; the only
quoted historical literal deliberately not rewritten is the `stage 3/3 formats: SKIPPED` line in
`docs/notes/export-toolchain.md`, which is a captured fault report of what the tool printed at the
time (§11.4.6 — captured evidence is not retro-edited).

## 5. The gate: `CM-GENERATED-ARTIFACTS-SINGLE-WRITER`

`scripts/gates/cm_generated_artifacts_single_writer.sh` (+ classifier
`scripts/gates/lib/generated_artifact_causality.py`, registry `config/generated_artifacts.tsv`, paired
mutation test, both guides under `docs/scripts/`).

### 5.1 The rule

> In every judged commit, a declared derivative — or an export twin `<X>.html` / `<X>.pdf` of a
> tracked `<X>.md` — that CHANGED must have at least one of its **declared sources** also changed in
> that same commit, **or** the commit must carry `Regenerate: <path> — <reason>`.
> Anything else is an UNCAUSED derivative change and FAILs.

### 5.2 Why the decidable form, and not the audit's frequency variant

The audit offered the alternative *"FAIL if a generated artefact appears in more than N distinct
commits within a window without a corresponding source change"*. Rejected, with the reason:

| Variant | Parameter count | Determinism | Can it separate churn from a busy week? |
| --- | --- | --- | --- |
| more-than-N-in-a-window | 2 invented (`N`, window) | **no** — the same commit is clean on Monday, dirty on Wednesday | no |
| same-commit cause | **0** | yes — a pure function of the git object graph plus the commit message | yes, and it names the commit and the fix |

Frequency is a *consequence* of the cause rule: a derivative re-committed 14 times a day means a
source changed 14 times a day, so the lever that reduces the derivative's churn is batching the
**source** changes. The gate still reports churn per artefact under `--report`, so the audit's metric
survives as a measurement without becoming an arbitrary gate.

### 5.3 Why it cannot false-positive

A derivative's bytes are a function of its declared sources, so a change with no source change has no
possible cause. The two legitimate shapes are both covered: a source change in the same commit
(CAUSED), or a reasoned `Regenerate:` line (MARKED, counted and printed; a marker with no reason is
refused). Two false refusals were found and closed while building it, and both are recorded in the
registry as permanent regression cases — `272d119c` (a custody pair recorded with no gate change) and
`0d4a2834` (a manifest row removed because a `tests/` census file changed). A control needle runs the
**same classifier** over two throwaway repositories — an uncaused twin, an uncaused derivative, a
caused change (must stay clean) and a reasoned marker (must stay clean and be MARKED) — before any
verdict is issued; a miss on any member ends the gate BLIND, never PASS.

## 6. Measured result

```
$ scripts/gates/cm_generated_artifacts_single_writer.sh --root .
CM-GENERATED-ARTIFACTS-SINGLE-WRITER: NEEDLE NC1=detected NC2=detected NC3=clean NC4=clean+marked
GENERATED-ARTIFACTS: VERDICT: PASS — 1 commit(s) judged, 28 export twin(s), 2 declared derivative(s), 0 recorded regeneration(s), 0 uncaused change
✅ CM-GENERATED-ARTIFACTS-SINGLE-WRITER: PASS (root=… range=HEAD)
```

The clean tree passes at `HEAD`. Run over 60 commits of history the gate **FAILs with 27 findings** —
which is the proof it is not decoration:

* 26 × an export twin committed after its `.md` (the lag class above);
* 1 × a curated `config/full_suite_manifest.tsv` row edit with no recorded reason (`a1aaee5e`).

Churn report over the same range (the audit's metric, measured by the gate itself):

```
REPORT judged_commits=60 tracked_files=13862 twins=28 declared=2 marked=0
REPORT churn artefact=docs/custody.db commits=11
REPORT churn artefact=config/full_suite_manifest.tsv commits=9
REPORT churn artefact=README.pdf commits=8      README.html commits=7
REPORT churn artefact=docs/CONTINUATION.html commits=3   docs/CONTINUATION.pdf commits=3
REPORT churn artefact=docs/Issues*.html/.pdf commits=2 each    … 14 more twins × 1
```

Paired mutation test: `fixtures=10 mutants_killed=7 mutants_survived=0`, `META: PASS`. The seven
mutants disable the cause test, the twin class, the marker-reason requirement, the empty-source
refusal, the twins-row refusal, the stale-declaration refusal, and the `/`-terminated source form (the
last one is the opposite polarity — it makes the gate refuse a legitimate change).

## 7. Honest remaining debt (§11.4.6)

1. **This repository has no commit wrapper.** `config/doc_sync_commit.tsv` declares
   `scripts/commit_all.sh` and `scripts/commit_docs.sh`; neither exists (measured 2026-12-07, and
   again now). The gate makes a derivative's cause *visible and enforced at the seam it can reach*
   (a commit range), and the doc-sync wrapper is the sole **writer** path — but nothing yet refuses
   the commit itself. `CM-COMMIT-DOCS-EXISTS` carries that debt in its baseline. A pre-commit
   invocation of this gate is the natural next step and is not claimed here.
2. **Churn is not eliminated, it is explained and attributed.** `docs/custody.db` changing 11 times in
   60 commits is *caused* churn: the gate corpus changed 11 times. The lever is batching source
   changes, and the gate now prints the number so the batching can be measured.
3. **Causality is not equality.** The gate proves a derivative changed beside its cause; it does not
   prove the bytes were regenerated from that cause. `CM-FULL-SUITE-MANIFEST-COMPLETE`,
   `CM-README-BADGES-MATCH-COMPUTED`, `CM-README-DOC-LINK-FRESHNESS` and the export-parity family own
   the equality half. For `docs/custody.db` the equality half is `CM-STATUS-CUSTODY-SWEEP`.
4. **`config/constitution_rules_sweep.tsv` and `scripts/gates/gate_mutation_class_coverage.tsv` are
   not fixed, because they are not broken.** They are hand-declared registries. Their "churn" is
   row additions as gates land, which is the intended lifecycle. Renaming them "generated" would have
   produced a gate that refuses correct review work.
