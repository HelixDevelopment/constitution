# P5 — Documentation and Materials Sync (final, machine evidence)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T09:50:00Z |
| Status | active |

## Table of contents

- [0. Verdict vocabulary (§11.4.201, unchanged from the opening audit)](#0-verdict-vocabulary-114201-unchanged-from-the-opening-audit)
- [1. Twins status (§11.4.59 / §11.4.60) — `PASS`](#1-twins-status-11459-11460-pass)
- [2. README export status (§11.4.59) — `PASS`](#2-readme-export-status-11459-pass)
- [3. README doc-link rows + badge drift (§11.4.57 / §11.4.259)](#3-readme-doc-link-rows-badge-drift-11457-114259)
- [4. Diagram materials (§11.4.258) — `PASS`](#4-diagram-materials-114258-pass)
  - [4.1 Spot-check of referenced code paths (5 diagrams, not 3 — the extra two are the largest)](#41-spot-check-of-referenced-code-paths-5-diagrams-not-3-the-extra-two-are-the-largest)
- [5. SQL definitions and their doc coverage (§11.4.18) — 5 of 6 own-tree covered, **1 OUT OF SYNC**](#5-sql-definitions-and-their-doc-coverage-11418-5-of-6-own-tree-covered-1-out-of-sync)
- [6. Templates](#6-templates)
  - [6.1 `.specify/templates/` — 5 files](#61-specifytemplates-5-files)
  - [6.2 `templates/` — 5 templates + `docs_chain/`, **no index**](#62-templates-5-templates-docs_chain-no-index)
- [7. Carried-forward material debt re-measured in this window](#7-carried-forward-material-debt-re-measured-in-this-window)
- [8. OUT-OF-SYNC ledger — 7 found in this window, 6 open at close](#8-out-of-sync-ledger-7-found-in-this-window-6-open-at-close)
- [9. What this run did NOT touch (scope, §11.4.293)](#9-what-this-run-did-not-touch-scope-114293)
- [10. Reproduce every number in this record](#10-reproduce-every-number-in-this-record)

Mission phase: **P5 DOCS** (`MISSION.md`). This is the CLOSING record of the P5 sync
run: it re-runs every sync producer and every material check, reports the measured
delta against `P5_doc_materials_audit.md` (the opening audit), and lists every
artefact that is still OUT OF SYNC with the exact fix required.

Anchors in scope: §11.4.44 / §11.4.45 / §11.4.53 / §11.4.56 / §11.4.57 / §11.4.59 /
§11.4.60 / §11.4.212 / §11.4.257 / §11.4.258 / §11.4.18 / §11.4.201 / §11.4.262.

## 0. Verdict vocabulary (§11.4.201, unchanged from the opening audit)

| Verdict | Meaning |
| --- | --- |
| `PASS` | the producer/gate RAN in this window and succeeded on a non-empty, control-proven scope |
| `FAIL` | it RAN and failed; the artefacts are named |
| `PASS-VACUOUS` | it exited 0 **asserting nothing** (declared scope = 0). An empty corpus is not a clean corpus |
| `NOT-RUN` | no seam exists (deferred gate) or it was not executed. Never recorded as PASS |

Measurement window: `2026-12-06T09:30Z`–`09:53Z`. Host: this clone,
`/home/milosvasic/Projects/constitution`, HEAD `ed64d47d` at close.

**Concurrency disclosure (§11.4.6).** Other tracks committed into this clone while
this run was in flight (`412ca933`, `8a34f1e3`, `564aeb5d`, `122074e1`, `481f95f0`,
`ed64d47d`, plus `7bb772f0`). Two measurements therefore moved *between* two of my
own readings, and one ledger item closed itself; each is reported with its timestamp
and cause, never smoothed over.

## 1. Twins status (§11.4.59 / §11.4.60) — `PASS`

`bash scripts/testing/sync_governance_twins.sh` (write mode) regenerated all six
governance documents' twins in this window:

| Document | `.html` | `.pdf` |
| --- | --- | --- |
| `Constitution` | 2 660 389 B | 2 893 307 B |
| `CLAUDE` | 772 619 B | 872 988 B |
| `AGENTS` | 846 110 B | 955 932 B |
| `QWEN` | 766 061 B | 865 314 B |
| `GEMINI` | 768 358 B | 870 414 B |
| `CHANGELOG` | 672 798 B | 790 203 B |

- `--check` after the write: **`governance twins current (6 document(s))`, exit 0** → **6 current / 0 stale**.
- Badge-basis measurement (the badge judges **commit** time, the script judges
  **mtime** — two different questions, both reported): across the 7 root documents
  the badge probes (`Constitution CLAUDE AGENTS QWEN GEMINI README CHANGELOG`),
  **1 was stale at the start of this window and 0 are stale at close**.
  The stale one was **`README`**: commit `412ca933` rewrote `README.md` (ct
  `1796549881`) after its last `.html` (ct `1796549584`). Re-running
  `sync_readme_export.sh` after that commit restored it. The Twins badge moved
  `6/7 current` RED → matching the computed row (§3).
- Staleness of the six governance twins **before** my write is **not measured**
  (the write happened first); I do not claim they were stale, only that they are
  current now.
- Immediately after the write, only the 6 `.pdf` files differed in `git status` — the
  `.html` twins came out **byte-identical** to the committed ones, so the
  markdown→HTML pipeline is deterministic and the PDF non-determinism is the
  renderer's timestamp. Those 6 PDFs were **swept into commit `122074e1` by a
  concurrent track at `10:52:46` (`1796550766`)**, so at close the worktree has **0**
  outstanding twin changes (`git diff HEAD` over the six is empty).

## 2. README export status (§11.4.59) — `PASS`

`bash scripts/testing/sync_readme_export.sh` ran twice (once before, once after the
doc-link write of §3 — the order matters, see the finding below):

| File | mtime (epoch) |
| --- | --- |
| `README.md` | `1796550541` |
| `README.html` | `1796550574` |
| `README.pdf` | `1796550574` |

Both siblings are **newer than** the source → **fresh**, `CM-README-EXPORT-SYNC`
satisfied. **Ordering rule this run had to respect:** `update_readme_doc_links.sh`
rewrites `README.md`, so the export must be re-run *after* it; running the export
first leaves the pair stale by exactly that edit.

## 3. README doc-link rows + badge drift (§11.4.57 / §11.4.259)

`bash scripts/testing/update_readme_doc_links.sh` → **`wrote 7 row(s)`**, exit 0.

`bash scripts/badges/compute_badges.sh --check`, first reading (`09:39Z`): **`BADGES: MISMATCH`**

| Badge | computed | README (stale) |
| --- | --- | --- |
| Gates | `231/231_paired` | `228/228_paired` |
| Mutation | `240` | `236` |
| Submodules | `27/27_linked` … then `29/29_linked` | `27/27_linked` |
| Twins | `6/7_current` | `6/7_current` |
| Readiness | `blocked` | `blocked` |

`compute_badges.sh --check`, second reading (`09:49Z`): **`README badge row matches the computed row`** → **0 badge drift**.

**How it closed, stated honestly:** the badge row in `README.md` was **not** edited
by me (out of my write scope). A concurrent track landed the recomputed row in the
same window, and my twin/export regeneration removed the Twins staleness that the
badge was reporting. So: drift was real at `09:39Z`, is closed at `09:49Z`, and the
closing agent was not this run.

## 4. Diagram materials (§11.4.258) — `PASS`

| Measure | Value |
| --- | --- |
| Diagram index directory | `docs/diagrams/` (17 files: `MANIFEST.tsv`, `README.md` index, 15 diagram docs) |
| Declared in `MANIFEST.tsv` | **15** |
| Diagram docs carrying ≥1 ` ```mermaid ` block | **15 of 15** |
| Index links from `docs/diagrams/README.md` | **15** (every declared diagram is one click from the index) |
| `.mmd` files, this tree (excluding `submodules/`) | **0** — Mermaid is inline in the `.md`, not sidecar files |
| `.mmd` files, whole tree | **23**, all under submodules: `claude_toolkit` 10, `helixqa` 5, `challenges` 4, `containers` 4, `llmctl` 4 |
| `.svg` files, whole tree | **136**; **1** in this tree (`docs/qa/jev_s3s4_20261112/round14/start_intent.svg`), 135 under `submodules/open_design` |
| `.puml` / `.d2` / `.dot` | 0 / 0 / 1 |
| `docs/diagrams/lifecycles.md` | 39.4 KB state-machine + sequence material |
| `CM-DIAGRAM-EMBEDDED-NOT-ORPHAN` (gate) | **PASS** (exit 0, `declared=15 fail=0`) |

### 4.1 Spot-check of referenced code paths (5 diagrams, not 3 — the extra two are the largest)

Method: extract every `(scripts|docs|specs|tests|.specify|config|groups)/….(sh|py|go|md|tsv|yaml|json|sql)`
token from the diagram body, `sort -u`, then `[ -e "$path" ]` per token.

| Diagram | refs | unresolved | verdict |
| --- | --- | --- | --- |
| `architecture.md` | 5 | 0 | clean |
| `data_flow.md` | 51 | 2 | clean — both are **documented negative claims** |
| `lifecycles.md` | 26 | 1 | clean — **documented negative claim** |
| `release_pipeline.md` | 8 | 2 | clean — by design |
| `tracker_mirror_sequence.md` | 9 | 0 | clean |
| **total** | **99** | **5** | **0 real drift** |

The five unresolved tokens, each verified as intentional rather than stale:

1. `scripts/hooks/agent_registry_writer.sh` (`lifecycles.md:23`, `:347`) — the
   diagram's own text says the negative claim "was re-run and is **still true**:
   `find . -name agent_registry_writer*` returns nothing". `find` confirms: no such
   file. The diagram documents a **gap** (§11.4.232(D)), it does not cite a file.
2. `config/workable-items-sync.yaml` (`data_flow.md:238`) — the shipped artefact is
   `templates/workable-items-sync.yaml.template`; the config is consumer-created
   and default-OFF. Correct as written.
3. `docs/issues/ATM-NNN/Reopens.md` (`data_flow.md:497`) — a path **pattern**
   (`ATM-NNN` is the §11.4.54 placeholder), and the same line states `docs/issues/`
   does not exist in this repository.
4. `docs/changelogs/TAG.md` (`release_pipeline.md:68`) — a path **pattern** for
   `<TAG>.md` release entries.
5. `docs/qa/release-evidence/retest-latest.json` (`release_pipeline.md:219`) — a
   **runtime-produced** evidence file, never committed. Its schema directory now
   exists and documents exactly this: `docs/qa/release-evidence/README.md:24`
   describes the file and `:53` explains why only `*.TEMPLATE` are tracked.

## 5. SQL definitions and their doc coverage (§11.4.18) — 5 of 6 own-tree covered, **1 OUT OF SYNC**

`.sql` files: **18 total**; **6 in this tree**; 12 in submodules
(`helixqa` 8, `repo-qa` 2, `anti_bluff` 2).

| Own-tree SQL | docs referencing it (excluding `docs/mission/`, so the audit cannot cite itself) | verdict |
| --- | --- | --- |
| `scripts/workable-items/schema.sql` | **29** | covered |
| `scripts/workable-items/cmd/workable-items/schema_embed.sql` | **6** | covered |
| `scripts/custody/custody_schema.sql` | **6** | covered |
| `docs/research/quality/solutions/poc/sol01_status_custody/custody_triggers.sql` | **4** | covered |
| `docs/research/quality/solutions/poc/sol01_status_custody/custody_schema.sql` | (same family as above, counted under `custody_schema.sql`) | covered |
| `docs/research/improvements/constitution-production-readiness/schemas/programme.sql` | **0** | **OUT OF SYNC** |

`programme.sql` is named only inside `docs/mission/v74/P4_*.md` / `P5_doc_materials_audit.md`
— i.e. only audit prose, which no reader looking for the schema would consult. It is
carried unchanged from the opening audit (item §3.5 there, still open).

## 6. Templates

### 6.1 `.specify/templates/` — 5 files

| Template | doc references |
| --- | --- |
| `spec-template.md` | 1 |
| `plan-template.md` | 1 |
| `tasks-template.md` | 1 |
| `checklist-template.md` | **0** |
| `constitution-template.md` | **0** |

### 6.2 `templates/` — 5 templates + `docs_chain/`, **no index**

| Template | doc references | note |
| --- | --- | --- |
| `helix-deps.yaml.template` | 3 | documented |
| `workable-items-sync.yaml.template` | 9 | documented |
| `AGENTS.project.md.template` | 1 | **self-reference only** (this audit family) → substantively 0 |
| `CLAUDE.project.md.template` | 1 | **self-reference only** → substantively 0 |
| `Constitution.project.md.template` | 1 | **self-reference only** → substantively 0 |
| `docs_chain/` | — | directory, has its own content |

`templates/` still has **no `README.md`** index (unchanged from the opening audit).

## 7. Carried-forward material debt re-measured in this window

| Obligation | State at close | Basis |
| --- | --- | --- |
| §11.4.44 revision headers | **PASS** — `total=1869 compliant=1837 missing=0` | `doc_header_scaffold.py --check` (the opening audit's 5 unheaded documents are **fixed**) |
| §11.4.257 manuals/guides/FAQ manifests | **PASS-VACUOUS ×3** — `docs/manuals/MANIFEST.tsv`, `docs/guides/MANIFEST.tsv`, `docs/faq/MANIFEST.tsv` all **ABSENT**; only the diagram manifest exists | their gates exit 0 with `declared=0` while 35 manuals / 51 guides / 38 FAQs exist |
| §11.4.18 script-docs ratchet | **FAIL** — `current=21 baseline=19 delta=2 failures=4`; `missing_guide=2>0`, `dir:custody=1>0`, `dir:gates=6>5`, `missing_insource=19` at ceiling (headroom 0) | `cm_script_docs_ratchet.sh` |
| §11.4.258 diagram class coverage (architecture / data-flow / state-machine / sequence) | **NOT-RUN** — the four class gates are deferrals (`OWED-GATE-001/018/051/049`) | unchanged |
| §11.4.56 `Status_Summary` parity legs | **NOT-RUN** — `OWED-GATE-192` | unchanged |

The two `missing_guide` candidates, found by an independent scan with the gate's own
fence family (`[ -e docs/scripts/<name>.md ]`):

- `scripts/custody/record_custody_pairs.sh` → needs `docs/scripts/record_custody_pairs.md`
  (this file is **modified but uncommitted** in the worktree — the debt is in-flight
  work, not committed work, and it is what moved `dir:custody` from 0 to 1)
- `scripts/gates/cm_status_custody_sweep_mutation_test.sh` → needs
  `docs/scripts/cm_status_custody_sweep_mutation_test.md` (what moved `dir:gates` from 5 to 6)

## 8. OUT-OF-SYNC ledger — 7 found in this window, 6 open at close

| # | Artefact | What is out of sync | Exact fix |
| --- | --- | --- | --- |
| 1 | `docs/research/improvements/constitution-production-readiness/schemas/programme.sql` | 0 substantive doc references (audit prose only) | add a schema section to that programme's `README.md` (or a `docs/guides/` schema doc) describing its tables, and link it from `README.md`'s doc index |
| 2 | `templates/` | no `README.md` index for the 5 templates + `docs_chain/` | create `templates/README.md`: one row per template, purpose, placeholder list, who consumes it |
| 3 | `templates/AGENTS.project.md.template`, `CLAUDE.project.md.template`, `Constitution.project.md.template` | 0 substantive references (only self-references from this audit family) | cite all three from `templates/README.md` and from `docs/guides/` install/onboarding guide; if `AGENTS.project.md.template` has no consumer beyond `tests/layout/test_templates_layout.sh`, settle it by §11.4.124 investigate-before-remove |
| 4 | `.specify/templates/checklist-template.md`, `constitution-template.md` | 0 doc references | cite both from the speckit lifecycle material (`docs/mission/v74/P3_speckit_lifecycle.md` or a `docs/guides/` speckit guide) |
| 5 | `docs/manuals/MANIFEST.tsv`, `docs/guides/MANIFEST.tsv`, `docs/faq/MANIFEST.tsv` | all three ABSENT → `CM-USER-MANUAL-PER-COMPONENT`, `CM-GUIDE-PER-USER-WORKFLOW`, `CM-FAQ-FROM-REAL-QUESTIONS` are **PASS-VACUOUS** while 35/51/38 documents exist unread by any gate | generate the three manifests (both gates read `docs/<class>/MANIFEST.tsv`; there is **no `--write` mode** — they must be authored as DATA, one `id<TAB>path` row per document, then the gates assert for real) |
| 6 | §11.4.18 script guides | `missing_guide=2>0` (`record_custody_pairs.sh`, `cm_status_custody_sweep_mutation_test.sh`); `TOTAL 21 > 19` | write `docs/scripts/record_custody_pairs.md` and `docs/scripts/cm_status_custody_sweep_mutation_test.md` (≥ the gate's `MIN_GUIDE_LINES` non-blank lines + an H1) so the debt goes back DOWN; raising `docs/findings/script_docs_ratchet.tsv` is only legal in an explicit commit that states why |
| 7 | 6 regenerated twin PDFs | **was** out of sync during this window: `git status` showed `M AGENTS.pdf CHANGELOG.pdf CLAUDE.pdf Constitution.pdf GEMINI.pdf QWEN.pdf`, i.e. the sync was done on disk but not committed | **CLOSED EXTERNALLY at `10:52:46`** — commit `122074e1` swept the six in; `git diff HEAD` over them is now empty. No action left; recorded so the window's state is not lost |

**Out-of-sync count at close: 6** (items 1–6, each a documentation/material gap).
**7 were found during the window** — item 7 was a commit action on files that were
already correct, and a concurrent track closed it. The sync mechanisms themselves
have **0 drift at close**: twins current (6/6), README export fresh, doc-link rows
written (7), badges matching, diagram gate PASS, revision headers PASS.

## 9. What this run did NOT touch (scope, §11.4.293)

Per the task order I fixed nothing outside `docs/`; the only files this run wrote are
`README.md` (via the mandated `update_readme_doc_links.sh`, 7 rows), `README.html`,
`README.pdf` and the six governance `.html`/`.pdf` twins (via the two mandated sync
producers), this record, and one row in `docs/mission/README.md` that indexes it —
without that row the new record is an orphan and `CM-DOC-REACHABILITY` (§11.4.212)
would fail on it. Items 1–6 of §8 each need an edit outside `docs/` or a new
`docs/` document and are therefore **reported, not applied**. No gate ceiling was
raised, no manifest was hand-written, no script guide was stubbed.

## 10. Reproduce every number in this record

```bash
bash scripts/testing/sync_governance_twins.sh --check          # twins current (6 document(s))
bash scripts/testing/sync_readme_export.sh                     # then stat README.md/htm/pdf
bash scripts/testing/update_readme_doc_links.sh                # wrote 7 row(s)
bash scripts/badges/compute_badges.sh --check                  # row matches computed row
bash scripts/gates/cm_diagram_embedded_not_orphan.sh           # PASS, declared=15 fail=0
bash scripts/gates/cm_script_docs_ratchet.sh                   # FAIL 21 > 19 (item 6)
python3 scripts/testing/doc_header_scaffold.py --check --root . # PASS missing=0
ls docs/manuals/MANIFEST.tsv docs/guides/MANIFEST.tsv docs/faq/MANIFEST.tsv  # all ABSENT (item 5)
```
