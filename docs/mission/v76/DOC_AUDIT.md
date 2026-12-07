# Documentation completeness and sync audit — v76

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T11:32:00Z |

Scope: measure documentation completeness and sync for this repository against the
constitutional document mandates. **No document was modified by this audit** — every row
is a measurement plus the action it would need. All measurements were taken
2026-12-07 between 11:20Z and 11:30Z on `main` at `611e878e5402` + working-tree changes.

Honest boundary (§11.4.6): the orphan counts in §1 are a **moving target**. `docs/mission/v76/`
is being written concurrently by parallel workers, so the in-scope document count grew
2292 → 2293 → 2296 → 2298 across four successive runs while these measurements were taken.
Every count below names the instant it was taken. A single number without its timestamp
would be a §11.4.273 FALSE-NULL.

---

## §1 Orphan reachability (§11.4.212) — FAIL

**Instrument** (durable, not hand-rolled — §11.4.273):

```
python3 scripts/testing/doc_reachability_report.py --report --json
bash scripts/gates/cm_readme_doc_entrypoint_complete.sh
```

| Measurement | Value | Command |
| --- | --- | --- |
| Entry document | `README.md` | `doc_reachability_report.py --summary` |
| Scope globs | `*.md`, `docs/**/*.md` | same |
| Documents in scope | 2298 @ 11:29:04Z (2292 @ 11:20Z) | same |
| Documents reached | 2275 @ 11:29:04Z | same |
| **Orphans** | **23 @ 11:29:04Z** | same |
| Edges resolved | 5091 | same |
| Deepest hop needed | 3 (walk runs to fixpoint) | same |
| Gate verdict | **FAIL — 24 orphans vs ratchet baseline 18** (6 NEW) | `cm_readme_doc_entrypoint_complete.sh` |
| Ratchet baseline | 18 (tightened 207 → 18 on 2026-12-07) | `scripts/gates/cm_readme_doc_entrypoint_complete_baseline.txt` |

The two instruments disagree by one document because they ran seconds apart during
concurrent writes; the gate scope additionally covers files the report's glob walk had not
yet seen. **Both agree the gate FAILs.**

### Orphan list (union across the runs; `v76/*` rows are transient — being written now)

| Orphan document | Directory class | Action needed |
| --- | --- | --- |
| `docs/CLAIM_REALITY_LEDGER.md` | **mandated doc** | **HIGHEST PRIORITY** — §11.4.266's claim-vs-reality ledger exists but no path from `README.md` reaches it. A mandated ledger that cannot be found is not discharging §11.4.266. Link from README's doc-link section. |
| `docs/findings/covenant_propagation_divergence_2026-12-03.md` | findings | Link from a `docs/findings/README.md` index. |
| `docs/findings/github_release_blocker.md` | findings | same |
| `docs/findings/gitverse_415_root_cause.md` | findings | same |
| `docs/findings/phantom_clause_citations_2026-12-03.md` | findings | same |
| `docs/findings/phantom_clause_citations_analysis.md` | findings | same |
| `docs/findings/wave_gate_audit_2026-12-03.md` | findings | same |
| `docs/mission/v74/P4_custody_blockers_round2.md` | mission archive | Link from a `docs/mission/` index. |
| `docs/mission/v75/MISSION.md` | mission archive | same |
| `docs/mission/v75/PHASE2_FINDINGS.md` | mission archive | same |
| `docs/mission/v76/PROMPT_RECOVERY.md` | mission (live) | **transient** — being written by a parallel worker; re-measure before acting. |
| `docs/mission/v76/SPECKIT_STATE.md` | mission (live) | transient |
| `docs/mission/v76/TEST_TYPE_AUDIT.md` | mission (live) | transient |
| `docs/mission/v76/UNFINISHED_CODE.md` | mission (live) | transient |
| `docs/mission/v76/RISK_AUDIT.md` | mission (live) | transient |
| `docs/mission/v76/WORK_INVENTORY.md` | mission (live) | transient |
| `docs/mission/v76/DOC_AUDIT.md` | mission (live) | **this document** — will be an orphan until linked. |
| `docs/prompts/setup/followups/README.md` | prompts | Link the followups directory from a reachable index. |
| `docs/qa/custody/CON-env-reads-blind-backlog/root_cause.md` | qa/custody | Link from `docs/qa/` index; **also missing its §11.4.44 header** (§3). |
| `docs/qa/custody/CUSTODY_4ITEM_HANDOFF.md` | qa/custody | Link from `docs/qa/` index. |
| `docs/qa/custody/CUSTODY_runtime_batch_CON436.md` | qa/custody | same |
| `docs/research/P2_astgrep_rule_scope.md` | research | Link from `docs/research/` index. |
| `docs/research/lens_known_false_positives.md` | research | same |
| `docs/research/pi_tui_slowdown_root_cause.md` | research | same |
| `docs/research/root_cause_mistake_pattern.md` | research | same |
| `docs/research/tui_glitch_root_cause.md` | research | same |
| `docs/scripts/apply_pi_render_budget.md` | scripts companion | `gen_scripts_docs_index.py` index is incomplete for these two. |
| `docs/scripts/tune_pi_render_budget.md` | scripts companion | same |

**Note on the remedy.** The house convention that clears a whole directory in one link is
that a link to a **directory** resolves to that directory's `README.md`. The single highest-yield
action is therefore: add a `docs/findings/README.md`, a `docs/mission/README.md` and top up
`docs/scripts/README.md` — then link the three directories from `README.md`.

---

## §2 Mandated documents — existence

Every document the constitution requires of this repository was located. **Nothing is missing.**
Check command for the whole table:

```
for f in <paths>; do [ -f "$f" ] && echo "EXISTS $f" || echo "MISSING $f"; done
```

| Document | required_by | exists | revision_header | html/pdf_ok | action_needed |
| --- | --- | --- | --- | --- | --- |
| `docs/Issues.md` | §11.4.15, §11.4.12 | yes | **yes** (table form, `Revision 1`) | yes, both +24s | none |
| `docs/Issues_Summary.md` | §11.4.12, §11.4.53, §11.4.54 | yes | **yes** (bold form, `1`) | yes, both +36s | none |
| `docs/Fixed.md` | §11.4.19, §11.4.33 | yes | **yes** (table, `1`) | yes, both +43s | content `Last modified` 2026-12-03T22:26:54Z vs Summary 2026-12-07T11:15:49Z — Summary newer than its source; confirm `sync_issues_docs.sh` ran after the last Fixed edit. |
| `docs/Fixed_Summary.md` | §11.4.53 | yes | **yes** (bold, `1`) | yes, both +46s | same as above |
| `docs/CONTINUATION.md` | §12.10 | yes | **yes** (table, `Revision 17`) | yes, both +34447s | none |
| `README.md` | §11.4.57, §11.4.59, §11.4.212 | yes | **yes** (table at line 78, `Revision 25`; badge row at line 3 satisfies §11.4.259 "top") | yes, both +59s | not an orphan; keep linked |
| `docs/PRODUCTION_READINESS.md` | §11.4.260 | yes | **yes** (table, `2`) | **no html, no pdf** | §11.4.60's eight classes exclude this doc, so no gate demands a render — but §11.4.260 makes it the SoT for the §11.4.259 readiness gauge; a render is desirable, not mandated. |
| `docs/CLAIM_REALITY_LEDGER.md` | §11.4.266 | yes | **yes** (table, `1`) | no html, no pdf | **ORPHAN** (§1). Render desirable, not mandated. |
| `docs/security/SLSA_LEVEL.md` | §11.4.246 | yes | **yes** (table, `1`) | no html, no pdf | none (render not mandated) |
| `docs/services/CAPABILITY_MATRIX.md` | §11.4.254 | yes | **yes** (table, `1`) | no html, no pdf | none (render not mandated) |
| `docs/BADGES.md` | §11.4.259 | yes | **yes** (table, `1`) | no html, no pdf | none |
| `docs/codegraph/Status.md` | §11.4.45, §11.4.56 | yes | **yes** (table, `5`) | yes, both +178654s | none |
| `docs/codegraph/Status_Summary.md` | §11.4.56 | yes | **yes** (table, `2`) | yes, both +43955s | none |
| `docs/requests/history.md` | §11.4.208, §11.4.210 | yes | (present with siblings `constitution_requests.md`, `discovery_channel.jsonl`) | n/a | none |
| `docs/extensions/EXTENSIONS_CATALOG.md` | §11.4.228 | yes | present | n/a | none |
| `docs/owed_gate_implementations.md` | §11.4.227(A) | yes | present (195.2K) | n/a | none |
| `docs/diagrams/{ARCHITECTURE,DATAFLOW,STATEMACHINE,SEQUENCE}_MANIFEST.tsv` | §11.4.258 | yes (4 + general `MANIFEST.tsv`) | n/a | n/a | none — all four diagram classes declared |

### §11.4.45 / §11.4.56 — Status document fleet: 1 pair, and three uncovered integration domains

```
find docs -name 'Status.md'          # → docs/codegraph/Status.md
find docs -name 'Status_Summary.md'  # → docs/codegraph/Status_Summary.md
bash scripts/gates/cm_af_integration_status_docs.sh   # PASS — status_docs=1, checks=3, fail=0
```

| Integration domain | arbiter doc count | Status.md | Status_Summary.md | action_needed |
| --- | --- | --- | --- | --- |
| `docs/codegraph/` | 6 | yes | yes | none — gate PASS |
| `docs/jev/` | 12 | **no** | **no** | candidate §11.4.45 gap — the decision layer is a non-trivial domain integration |
| `docs/label-sync/` | 7 | **no** | **no** | candidate §11.4.45 gap |
| `docs/extensions/` | 1 | **no** | **no** | borderline (single catalog doc) |

Judgement, stated as judgement (§11.4.6): §11.4.45 requires a `Status.md` per **non-trivial
domain integration**, which is a consumer-declared set. This repository has declared one
(`codegraph`). Whether `jev` and `label-sync` qualify is an operator/owner decision, not an
audit finding — recorded here rather than silently decided.

---

## §3 Revision headers (§11.4.44) and export sync (§11.4.60 / §11.4.65)

| Check | Verdict | Command |
| --- | --- | --- |
| §11.4.44 revision headers | **FAIL — 1 missing** of 2153 in scope (2120 compliant: 2103 ok, 1 annotated, 16 date-only; 32 exempt-no-H1, 0 stale-exempt, 0 unreadable) | `bash scripts/gates/cm_doc_revision_header_present.sh` |
| §11.4.60 composite sync (8 classes) | **PASS** — 9 checks; 6 fixed classes present / 0 absent; Status fleet 2 files; every `.html`/`.pdf` no older than its `.md` | `bash scripts/gates/cm_docs_composite_sync.sh` |
| §11.4.65 universal markdown export sync | **PASS** — 6 in-scope documents, 2289 Markdown files swept, 0 violations; control needle C0 confirms the comparator sees a backdated and an absent render | `bash scripts/gates/cm_universal_markdown_export_sync.sh` |
| Governance twins (§11.4.60 class extension) | **FAIL — 10 stale renders across 5 of 7 documents** | `bash scripts/testing/sync_governance_twins.sh --check` |

### The one missing revision header

| Document | required_by | exists | revision_header | html/pdf_ok | action_needed |
| --- | --- | --- | --- | --- | --- |
| `docs/qa/custody/CON-env-reads-blind-backlog/root_cause.md` | §11.4.44 | yes | **NO** — no `**Revision:**` + `**Last modified:**` pair under the H1 | no html, no pdf | Add the header via `python3 scripts/testing/doc_header_scaffold.py --apply` (or `scripts/testing/doc_revision_bump.sh`). **Also an orphan** (§1) — fix both in one pass. |

### The 10 stale governance twins

```
sync_governance_twins: Constitution.html is older than Constitution.md
sync_governance_twins: Constitution.pdf is older than Constitution.md
sync_governance_twins: CLAUDE.html / CLAUDE.pdf older than CLAUDE.md
sync_governance_twins: AGENTS.html / AGENTS.pdf older than AGENTS.md
sync_governance_twins: QWEN.html / QWEN.pdf older than QWEN.md
sync_governance_twins: GEMINI.html / GEMINI.pdf older than GEMINI.md
```

Measured render lag (mtime delta of sibling minus `.md`): `AGENTS` −52457s, `CLAUDE` −52475s
(≈14.6h stale). The repository's own `README.md` badge row already states
`twins-2/7_current-red`, so this is a **known, self-reported** red — but it is a real §11.4.60-class
sync failure and it is the largest export gap in the tree.

**Action needed:** `bash scripts/render/render-governance-twins.sh` (the renderer the README
itself names) to regenerate the five pairs; then re-run `sync_governance_twins.sh --check`;
then update the badge via `scripts/testing/update_readme_badges.sh`.

### Renders that are absent rather than stale

Present but not rendered: `docs/manuals` (35 md → 0 html/0 pdf), `docs/guides` (55 → 0/0),
`docs/faq` (38 → 0/0), `docs/tutorials` (8 → 0/0), `docs/diagrams` (16 → 0/0). Whole tree:
`2289 md / 7 html / 7 pdf`. **Not a gate failure** — §11.4.60's eight classes do not include
these, and `cm_universal_markdown_export_sync.sh` compares only *existing* renders (its C4
parity sweep reports "no existing render is older than its source"), so an absent render is
not counted as a violation. Recorded so the absence is a stated fact rather than an
inference (§11.4.273 — never read a quiet zero as a clean result without checking what the
instrument measures).

---

## §4 Materials — diagrams, SQL, templates, and link integrity

### Diagrams (§11.4.258, four canonical classes)

| Class | Manifest | Declared entries | Every referenced file exists | Verdict |
| --- | --- | --- | --- | --- |
| Architecture | `docs/diagrams/ARCHITECTURE_MANIFEST.tsv` | `architecture.md` | yes | covered |
| Data flow | `docs/diagrams/DATAFLOW_MANIFEST.tsv` | 7 components → `data_flow.md` | yes | covered |
| State machine | `docs/diagrams/STATEMACHINE_MANIFEST.tsv` | workable-item, long-op, release → `lifecycles.md` | yes | covered |
| Sequence | `docs/diagrams/SEQUENCE_MANIFEST.tsv` | agent-selection, tracker-outbound | yes | covered |
| General | `docs/diagrams/MANIFEST.tsv` | 15 diagrams | yes | 16 `.md` in `docs/diagrams/`, 49 files carry ` ```mermaid ` blocks |

Check command (all five manifests, resolved against the filesystem):

```
python3 - <<'PY'   # every TAB field ending .md/.tsv in every docs/diagrams/*.tsv
...  # → printed: MISSING refs in diagram manifests: none
PY
```

**No Mermaid/PlantUML/drawio diagram is referenced but missing.** There are 0 PlantUML/drawio
sources — every diagram is Mermaid inside Markdown, which is open-format and diffable per
§11.4.220. No action needed.

### SQL definitions

```
grep -rhoE '`[^`]*\.sql`' docs --include=*.md | sort -u      # 18 distinct references
find . -name '*.sql' -not -path './.git/*'                   # all present
```

Every referenced SQL definition resolves, with one deliberate exception:

| Reference | Present | Note |
| --- | --- | --- |
| `scripts/workable-items/schema.sql`, `.../cmd/workable-items/schema_embed.sql` | yes | workable-items store |
| `scripts/custody/custody_schema.sql` | yes | status custody |
| `submodules/anti_bluff/seams/status_custody/{custody_schema,custody_triggers}.sql` | yes | §11.4.268/§11.4.146 chain |
| `docs/research/quality/solutions/poc/sol01_status_custody/*.sql` | yes | SOL-01 POC |
| `docs/research/improvements/constitution-production-readiness/schemas/programme.sql` | yes | research schema |
| `custody_schema_FABRICATED_NEEDLE.sql` | **intentionally absent** | a §11.4.273 control needle named in prose (`docs/mission/v74/P5_docs_sync_r2.md:159`) — absence is the assertion. Not a defect. |

### Templates

`templates/` carries 6 files, all present and referenced:
`docs_chain/issues-sync.yaml`, `helix-deps.yaml.template`, `Constitution.project.md.template`,
`CLAUDE.project.md.template`, `AGENTS.project.md.template`, `workable-items-sync.yaml.template`.
**No referenced template is missing.**

### Link integrity (referenced-but-missing documents)

Whole-tree sweep: 2290 Markdown files, **121 broken relative links**, concentrated in two places:

| Location | Broken | Class | Action needed |
| --- | --- | --- | --- |
| `docs/research/extensions/speckit_superpowers/request_with_materials.md` | 38 | **not broken links** — `[start_span](start_span)`-shaped annotation syntax, a false positive of a naive link scan (§11.4.273 carrier class: the token MENTIONS a span, it is not a link). | none — instrument limitation, not a defect |
| `docs/scripts/**` companion docs | ~75 across ~40 files | real: generated companions reference each other and their source scripts by short name (`codegraph_runner_patches.md`, `codegraph_lumen_overview.md`, `multitrack_config.sh`, `index_watch.md`, `../owed_report.md`, …) that the generator did not emit | regenerate/patch the companion index with `python3 scripts/testing/gen_scripts_docs_index.py` and emit the missing companion pages, or fix the generator's cross-reference emission |
| `docs/guides/extensions_guide.md` | 2 | `../plugins/pi-constitution/README.md`, `.../GOVERNANCE.md` — plugin docs not written | either write the two plugin docs or drop the links (§11.4.197 tracked item) |

**Every one of the 12 documents in §2 has 0 broken links** (verified individually — the
link corpus for the mandated doc set is clean).

---

## §5 Summary — actions, priority ordered

| # | Action | Anchor | Severity |
| --- | --- | --- | --- |
| 1 | Add a §11.4.44 header to `docs/qa/custody/CON-env-reads-blind-backlog/root_cause.md` and link it | §11.4.44 + §11.4.212 | **gate-blocking** (header gate FAILs today) |
| 2 | Link `docs/CLAIM_REALITY_LEDGER.md` from `README.md` | §11.4.212 + §11.4.266 | **mandated doc unreachable** |
| 3 | Regenerate the five stale governance twin pairs and refresh the badge | §11.4.60 class / §11.4.59 | largest export gap; already red in README |
| 4 | Create `docs/findings/README.md`, `docs/mission/README.md`; top up `docs/scripts/README.md`; link all three from `README.md` | §11.4.212 | clears ~20 of the 23 orphans mechanically |
| 5 | Fix the `docs/scripts/**` companion cross-reference generator (75 broken links) | §11.4.18 / §11.4.197 | doc-integrity debt |
| 6 | Decide (owner) whether `docs/jev/` and `docs/label-sync/` need `Status.md` + `Status_Summary.md` pairs | §11.4.45 / §11.4.56 | needs a decision, not an edit |
| 7 | Re-measure §1 after `docs/mission/v76/` writes settle | §11.4.273 | the count is a moving target today |

### Deliberately not done

No file was modified. `docs/mission/v76/` is under active concurrent write by other workers;
editing docs mid-write would race them, and the task explicitly said not to modify docs yet.

### Out of scope, reported not fixed

`scripts/full_suite/_apply_rotation_patch.py` and `scripts/full_suite/run_full_suite.py` are
flagged by the session's automated code-lens (an empty-except / production-assert /
sleep-in-test cluster and an unclosed blocker). They are **code, not documentation**, sit
outside this audit's scope, and are under concurrent edit by the track that owns
`scripts/full_suite/`. Fixing them here would both widen scope and risk a write conflict, so
they are recorded as a residual risk for that track to resolve.
