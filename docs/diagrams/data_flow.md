# Data flow

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-09T12:00:00Z |
| Status | active, PART-DERIVED |
| Status summary | The five data flows this repository actually has: the rule path, the work-item path, the evidence path, the release path, the sync paths. Every arrow traced to a file that was opened; unverified stages are named as gaps, not drawn. One section — [the work-item path, measured](#derived-section-the-work-item-path-measured) — is DERIVED from the live store by a recorded command; every other arrow is HAND-MAINTAINED and carries a cadence check. |
| Authority | Documentation only; no new anchor. §11.4.258 (architecture / data-flow / state-machine / sequence diagrams) governs. |
| Scope | This repository (the constitution hub itself): `Constitution.md`, `progressive/`, `constitution_index.yaml`, `scripts/gates/`, `scripts/badges/`, `docs/`, `scripts/release/`, `scripts/sync/`. |
| Issues | none |

## Table of contents

- [0. Overview — how the five flows relate](#0-overview-how-the-five-flows-relate)
- [1. The rule path — `Constitution.md` to the README badge row](#1-the-rule-path-constitutionmd-to-the-readme-badge-row)
- [2. The work-item path — a report to rendered documents](#2-the-work-item-path-a-report-to-rendered-documents)
- [3. The evidence path — a verdict to an admissible closure](#3-the-evidence-path-a-verdict-to-an-admissible-closure)
- [4. The release path — source to tag to published release](#4-the-release-path-source-to-tag-to-published-release)
- [5. The sync paths — who pushes to whom, and what runs after a pull](#5-the-sync-paths-who-pushes-to-whom-and-what-runs-after-a-pull)
- [Derived section — the work-item path, measured](#derived-section-the-work-item-path-measured)
- [What is deliberately not drawn](#what-is-deliberately-not-drawn)
- [Rendering verification](#rendering-verification)
- [Related diagrams](#related-diagrams)


This is not a web application, so "data flow" here means something narrower and checkable:
**how a governance rule becomes enforceable state**, and **how work items, evidence, releases and
mirrors move between systems**. Each section names the flow's single source of truth and the
failure mode when a stage is skipped, then lists the real file paths involved.

Renderer note: the blocks below are standard Mermaid (`flowchart`), the toolchain the repository's
other Mermaid-carrying Markdown files already use — no new diagram toolchain is introduced. See
[Rendering verification](#rendering-verification) at the end for what was actually executed.

---

## 0. Overview — how the five flows relate

```mermaid
flowchart TB
    subgraph RULE["1. Rule path"]
        CANON["Constitution.md"]
        IDX["constitution_index.yaml"]
        CAT["progressive/catalog.json"]
        GATES["scripts/gates/cm_*.sh"]
        BADGES["scripts/badges/compute_badges.sh"]
        README["README.md badge row"]
        CANON --> IDX
        CANON --> CAT
        IDX --> GATES
        CAT --> GATES
        IDX --> BADGES
        CAT --> BADGES
        CANON --> BADGES
        GATES -->|"count and pairing only"| BADGES
        BADGES --> README
    end
    subgraph ITEM["2. Work-item path"]
        REPORT["report / idea"]
        DB["docs/workable_items.db"]
        TRACKERS["docs/Issues.md + docs/Fixed.md"]
        SUMMARIES["docs/Issues_Summary.md + docs/Fixed_Summary.md"]
        SIBLINGS["docs/*.html + docs/*.pdf"]
        REPORT --> DB
        DB --> TRACKERS
        TRACKERS --> SUMMARIES
        TRACKERS --> SIBLINGS
        SUMMARIES --> SIBLINGS
    end
    subgraph EVIDENCE["3. Evidence path"]
        QA["docs/qa/ artefact"]
        TSV["states TSV row"]
        QA --> TSV
        TSV --> DB
    end
    subgraph RELEASE["4. Release path"]
        SRC["source tree"]
        REL["scripts/release/release_all.sh 1/8 to 8/8"]
        LOG["docs/changelogs/&lt;tag&gt;.md"]
        QA_REL["docs/qa/releases/&lt;tag&gt;.md"]
        SRC --> REL
        REL --> LOG
        REL --> QA_REL
    end
    subgraph SYNC["5. Sync paths"]
        PUSH["scripts/sync/push_all_upstreams.sh"]
        HOOK["scripts/post_update_hook.sh"]
        UPSTREAMS["every declared upstream"]
        PUSH --> UPSTREAMS
    end
    DB --> TRACKERS
    EVIDENCE --> ITEM
    ITEM -->|"an open defect becomes a report"| REPORT
    README --> SRC
    REL --> PUSH
    HOOK -->|"writes into the consumer"| REPORT
    QA_REL --> QA
```

**Source of truth:** per flow, not one global one — `Constitution.md` for the rule path,
`docs/workable_items.db` for the work-item and evidence paths, the git tree plus the tag namespace
for the release path, and each repository's own declared upstream set (`git remote get-url --all
--push` union every enabled `upstreams/*.sh` recipe) for the sync paths.

**Failure mode when a stage is skipped.** The five flows are the only bridges between artefacts that
are otherwise independently generated. `Constitution.md` is repeated by nothing: the index, the
catalog, the rules and the gate corpus each carry their *own* copy of a rule's text or hash, so a rule
edited without regenerating them leaves the corpus self-contradictory; `docs/workable_items.db` is the
only place an item exists, so a tracker edited by hand is deleted evidence on the next
`sync db-to-md`; a closure without a resolved evidence path is a claim with no proof behind it; a
release cut without the validation phase ships whatever the tree happened to contain; and a merge that
reaches no upstream does not exist for anyone who clones it. Each of those is a §11.4 bluff at a
different layer, which is why each gets its own diagram below.

---

## 1. The rule path — `Constitution.md` to the README badge row

```mermaid
flowchart TD
    CANON["Constitution.md<br/>anchor block §11.4.NNN"]

    CANON -->|"progressive/generate_split.py"| CAT["progressive/catalog.json<br/>source_sha256 + anchor_count"]
    CANON -->|"progressive/generate_split.py"| RULEDIR["progressive/rules/11.4.NNN.md<br/>312 files"]
    CANON -->|"progressive/generate_split.py"| MANIFEST["progressive/rules_manifest.json<br/>per-rule sha256 + line range"]

    CANON -->|"scripts/anchors/constitution_generate.py"| IDX["constitution_index.yaml<br/>generated_from.source_sha256<br/>312 anchors, 12 groups"]
    CANON -->|"scripts/anchors/constitution_generate.py"| GROUPS["groups/*.md<br/>12 files"]

    IDX --> GATES["scripts/gates/cm_*.sh<br/>206 gates"]
    CAT --> GATES
    RULEDIR --> GATES
    MANIFEST -->|"verify and validate only"| DRIFT["scripts/gates/cm_constitution_index_fresh.sh<br/>CM-CONSTITUTION-INDEX-FRESH"]
    IDX --> DRIFT
    GROUPS --> DRIFT

    GATES --> VERDICT["gate verdict<br/>0 PASS / 1 FAIL / 2 BLIND / 3 SKIP"]
    VERDICT --> HOOKSTEP["scripts/post_update_hook.sh STEP 5b<br/>13 named gates"]
    HOOKSTEP --> HOOKOUT["hook ERRORS / WARNINGS / SKIP"]

    CANON -->|"sha256sum = CANON_SHA"| BADGES["scripts/badges/compute_badges.sh"]
    IDX -->|"INDEX_SHA"| BADGES
    CAT -->|"CATALOG_SHA"| BADGES
    GATES -->|"count of gates and of _mutation_test.sh siblings"| BADGES
    VERDICT -.->|"NO PATH TODAY: verdicts are not an input"| BADGES
    BADGES -->|"--print / --check"| README["README.md badge row, line 3"]
```

**Source of truth:** `Constitution.md`. Everything else in this flow is a derived projection and is
required to be byte-reproducible from it — `progressive/generate_split.py`'s docstring states the
contract in its own words ("PURE FUNCTION of `Constitution.md` … Running twice yields identical
bytes") and `constitution_index.yaml` carries `generated_from.source_sha256` plus the commit it was
generated from.

**Failure mode when a stage is skipped.** The three artefacts each hold a hash of the *same* source,
and those hashes are the only thing that can detect a partial regeneration. `compute_badges.sh`
compares `sha256sum Constitution.md` against `INDEX_SHA` (read from `constitution_index.yaml`'s
`source_sha256`) and against `CATALOG_SHA` (read from `progressive/catalog.json`'s `source_sha256`);
a mismatch turns the **Anchors** and **Progressive** badges red. Skipping the generators therefore
does not silently ship a stale index — it ships a red badge row, and `compute_badges.sh --check`
exits 1, which `release_all.sh` phase 4/8 treats as a hard refusal to tag.

**The honest gap in this flow, drawn as a dotted edge.** The badge row is derived from *inventory*
(how many gate files exist, how many have a `_mutation_test.sh` sibling, which hashes match) and not
from *verdicts*. A gate that exists, is paired, and has never been executed still contributes to a
green **Gates** badge. Gate verdicts reach the operator by two other routes only: the hook's STEP 5b
summary and exit status, and whatever the gate itself wrote into `docs/qa/`. No code path feeds a
verdict into the row; that is the §11.4.135 verdict-coverage concern, not a diagram omission.

**Files involved.** `Constitution.md`; `progressive/generate_split.py`; `progressive/catalog.json`;
`progressive/rules_manifest.json`; `progressive/rules/*.md`; `scripts/anchors/constitution_generate.py`;
`scripts/anchors/anchor_lib.py`; `constitution_index.yaml`; `groups/*.md` (the directory is `groups/`
at this checkout's root; the index's own `path:` field records the submodule-relative
`constitution/groups/<name>.md`, which is the path a *consumer* sees — the canonical invocation here
is `python3 scripts/anchors/constitution_generate.py generate --source <Constitution.md> --groups-dir
<root>/groups --index-out <root>/constitution_index.yaml`, as `cm_constitution_index_fresh.sh` runs it);
`scripts/gates/*.sh`; `scripts/gates/covenant_propagation_anchors.tsv` (the data pack the 112
`CM-COVENANT-114-NNN-PROPAGATION` wrappers are generated from); `scripts/gates/cm_constitution_index_fresh.sh`;
`scripts/gates/gate_constitution_generate_no_drift.sh` (delegates to the previous one);
`scripts/post_update_hook.sh` (STEP 5b); `scripts/badges/compute_badges.sh`; `docs/BADGES.md`
(the declared badge-to-source provenance table); `README.md`.

**Why 112 of the 206 gates look identical.** The `CM-COVENANT-114-NNN-PROPAGATION` family asserts the
same property (the anchor's block present exactly once per governance carrier, byte-identical across
carriers) for 112 different anchor numbers. The check lives once in
`scripts/gates/lib/covenant_propagation_engine.sh`, the numbers live in the data pack, and each
`cm_covenant_114_NNN_propagation.sh` is a generated wrapper — the §11.4.251 no-near-identical-fork
rule applied to the gate corpus itself.

---

## 2. The work-item path — a report to rendered documents

```mermaid
flowchart TD
    subgraph INTAKE["Intake"]
        DIR["reporting directives<br/>ISSUE: / BUG: / TASK:<br/>actions/registry.yaml rows"]
        ENG["scripts/reporting/report_item.sh"]
        DIR --> ENG
        ENG --> MATCH{"Bug type?"}
        MATCH -->|"yes"| IM["workable-items intake-match --apply<br/>SAME_DEFECT reopens, DISTINCT mints"]
        MATCH -->|"no (Feature / Task)"| ADD["workable-items add"]
        IM -.->|"matcher unavailable"| ADD
    end

    ADD --> DB["docs/workable_items.db<br/>SQLite single source of truth"]
    IM --> DB

    DB -->|"workable-items sync db-to-md"| TRK["docs/Issues.md<br/>docs/Fixed.md"]
    TRK -->|"scripts/testing/generate_summaries.sh"| SUM["docs/Issues_Summary.md<br/>docs/Fixed_Summary.md"]
    TRK --> EXP["scripts/testing/export_docs_formats.sh"]
    SUM --> EXP
    EXP --> SIB["docs/*.html + docs/*.pdf"]

    DB -->|"workable-items validate"| CUST["closed-set and invariant verdict"]
    DB -->|"workable-items diff --issues / --fixed"| DIV["DB vs Markdown divergence"]

    ENG -->|"step 3: push each tracker leg"| MIRROR["external tracker<br/>scripts/issue_sync.sh / issues_sync_pipeline.sh"]
    ENG --> EVID["qa-results/reporting/ID_TS/result.json"]

    ORCH["scripts/testing/sync_issues_docs.sh<br/>the one doc-sync entry point"]
    ORCH -.->|"stage 1"| TRK
    ORCH -.->|"stage 2"| SUM
    ORCH -.->|"stage 3, gated"| EXP
```

**Source of truth:** `docs/workable_items.db` — a SQLite database, explicitly not the Markdown. Every
renderer in this flow reads the DB and writes a document; nothing reads a document back into the DB
except the deliberate `sync md-to-db` import path. `scripts/testing/sync_issues_docs.sh` states the
same thing in its own header ("Inputs: `docs/workable_items.db` (the only source of truth)").

**Failure mode when a stage is skipped.** The failure that motivated the sync entry point is recorded
in that script's own header: the committed summaries had drifted to 581 open / 12 closed against a
database holding 569 / 24, because no single command enforced stage order. A hand-edited
`docs/Issues.md` is worse than stale — the next `sync db-to-md` overwrites it, so the edit is deleted
with no trace. And a summary regenerated *before* the trackers, or an export pass run *before* the
last `.md` writer, publishes a document set that disagrees with itself; `--check` exists precisely to
make that state exit non-zero rather than look green.

**Stage order is load-bearing, and it is enforced in two places.** `sync_issues_docs.sh` runs
trackers → summaries → formats and stops the run on any stage's failure (`--check` implies
`--skip-trackers` because a check must not mutate). `release_all.sh` phase 3/8 re-derives the same
order and adds the reason in a comment: every step that mutates a §11.4.60 document must run before
the export pass, and the badge writer must run *after* it, because the Twins badge counts fresh
siblings — measured, the row once said `twins-0/7_current` against a README claiming 1/7, and the
tagger refused the tag.

**The external mirror leg is not active in this repository.** `§11.4.300`'s mirror engine exists
(`scripts/issues_sync_pipeline.sh`, `scripts/verify_issues_sync.sh`, and the `scripts/issue_sync/`
package) but it is default-OFF and turns on only through a tracked `config/workable-items-sync.yaml`.
No such file exists here (verified: `ls config/` has no `*sync*` entry), so the leg is drawn as a
mechanism with no current writer. `report_item.sh`'s step 3 still runs and still records an honest
SKIP for each leg with no credentials.

**Files involved.** `actions/registry.yaml` (the `BUG` / `TASK` / `ISSUE` directive rows);
`scripts/reporting/report_item.sh`; `scripts/reporting/reporting.example.yaml`;
`scripts/workable-items/cmd/workable-items/` (`add`, `intake-match`, `sync`, `validate`, `diff`,
`export`, `close`); `scripts/workable-items/schema.sql`; `docs/workable_items.db`;
`scripts/testing/sync_issues_docs.sh`; `scripts/testing/generate_summaries.sh`;
`scripts/testing/export_docs_formats.sh`; `scripts/formats_export_lib.sh`;
`docs/context/doc_export.policy` (this repository's `enabled=1` opt-in to the export switch);
`config/formats_export.conf` (the constitution-wide default, `formats_export=false`);
`scripts/issue_sync.sh`; `scripts/issues_sync_pipeline.sh`; `scripts/verify_issues_sync.sh`;
`docs/scripts/sync_issues_docs.md`.

---

## 3. The evidence path — a verdict to an admissible closure

```mermaid
flowchart TD
    RUN["test / challenge / gate run"] --> QA["docs/qa/ captured artefact<br/>or qa-results/reporting/ID_TS/result.json"]
    QA --> TSVFILE["states TSV<br/>atm_id, reproduction_*, investigation_*"]
    TSVFILE -->|"workable-items states import --tsv --by"| PRE{"every row checked first"}

    PRE -->|"closed set violated, evidence does not resolve,<br/>malformed record, closure invariant"| REFUSED["refused<br/>one bad row writes nothing"]
    PRE -->|"all rows valid"| DBSTATE["docs/workable_items.db<br/>reproduction_state + investigation_state"]

    FREEZE["workable-items states freeze --by<br/>arms C2 and C3 once, exempts already-closed items"] -.-> PRE

    DBSTATE --> CLOSE["workable-items close --status --evidence"]
    CLOSE --> GUARD{"checkEvidencePath<br/>os.Stat: non-empty file or non-empty directory"}
    GUARD -->|"missing, empty, or not a file/directory"| REFUSE2["refused at record time<br/>raw value and resolved path printed"]
    GUARD -->|"resolves and is non-empty"| FIXED["docs/Fixed.md<br/>atomic Issues to Fixed closure"]

    SEAM["workable-items closure-check --config<br/>CR-001 CR-002 CR-004 CR-005"] -.->|"read-only dry run"| CLOSE
    CLOSE -->|"Sync db-to-md renders it"| FIXED
```

**Source of truth:** the captured artefact on disk. The tracker does not hold evidence; it holds a
*path* to evidence, and the path is the thing that is checked. `checkEvidencePath` in
`scripts/workable-items/cmd/workable-items/evidence.go` resolves it through the same
`resolveInvocationRelative` anchoring the validator uses and requires a **non-empty** regular file or
a **non-empty** directory, so `docs/qa/<run-id>/` (the shape §11.4.83 mandates) is accepted and a
0-byte file is not.

**Failure mode when a stage is skipped.** Two distinct failures, and the code names both:

- *A closure with no evidence behind it.* If the guard is removed, `close` accepts the claim and the
  item moves to `docs/Fixed.md`; the proof it cites then cannot be produced on demand. The file's own
  §1.1 paired-mutation sentinel makes this testable: replacing the function body with `return nil`
  makes every refusal case in `close_evidence_recordtime_test.go` fail, which is how the guard is
  known not to be a tautology.
- *A reproduction record that overstates itself.* The closure gate (§11.4.294(D)) refuses to close an
  item `Fixed` / `Implemented` / `Completed` while its record is labelled `UNREPRODUCED` — such an item
  may sit at PROVISIONAL-DONE (`Ready for testing` / `In testing`) but never at a VERIFIED closure. C1
  is always armed; C2 (a `Bug` closed must carry a reproduction record) and C3 (`Obsolete` must carry
  one of the four results) arm once `states freeze` has run, which also writes exemptions for items
  already closed so only later closures are judged.

**The honest boundary of this flow, stated by the engine itself.**
`scripts/workable-items/README.md` records it plainly: the engine checks that an evidence path
*exists* when a state is written or validated; it does **not** record or re-verify a sha256 of the
evidence file, and it does **not** demote a state whose evidence later disappears — `validate` reports
the unresolved path and nothing is demoted automatically. So the arrows above prove *admissibility at
the moment of recording*, not *durability*. A closure whose evidence is deleted the next day passes
this flow and fails the next `validate`.

**Files involved.** `docs/qa/` (296 indexed documents plus per-run directories);
`docs/qa/README.md` (the hand-maintained index — no generator for it was found under `scripts/`, so
treat it as hand-maintained: `UNCONFIRMED` whether anything regenerates it);
`docs/qa/releases/*.md`; `scripts/workable-items/cmd/workable-items/evidence.go`;
`scripts/workable-items/cmd/workable-items/closure_seam.go`;
`scripts/workable-items/cmd/workable-items/states.go`;
`scripts/workable-items/cmd/workable-items/close_evidence_recordtime_test.go`;
`scripts/workable-items/schema.sql` (`reproduction_state` / `investigation_state` CHECK constraints);
`scripts/workable-items/README.md`; `scripts/hooks/guard-evidence-store-write.sh` (best-effort
producer→store write prevention, layered under reader-side detection — its own header states that one
level of indirection defeats it, which is why the guarantee lives in the reader).

---

## 4. The release path — source to tag to published release

```mermaid
flowchart TD
    SRC["source tree"] --> P1["1/8 PREFLIGHT<br/>identity, tag, config, token state per target,<br/>required tools git curl python3"]
    P1 --> CONF{"interactive confirmation<br/>unless --yes"}
    CONF -->|"declined"| ABORT["exit 1, nothing done"]
    CONF -->|"granted, or --yes"| P2["2/8 COMMIT pending work"]
    P2 --> P3["3/8 PREPARE"]
    P3 --> P3A["changelog_edit.py promote"]
    P3A --> P3B["doc_revision_bump.sh over docs/scripts/*.md"]
    P3B --> P3C["sync_issues_docs.sh --skip-formats"]
    P3C --> P3D["update_readme_doc_links.sh"]
    P3D --> P3E["run_full_suite.sh --generate-manifest --write"]
    P3E --> P3F["export_docs_formats.sh (one pass, after every .md writer)"]
    P3F --> P3G["release_changelog.py --rev HEAD --out-dir docs/changelogs"]
    P3G --> P3H["update_readme_badges.sh (LAST: summarises the whole tree)"]
    P3H --> P4["4/8 VALIDATE"]
    P4 --> P4A["compute_badges.sh --check"]
    P4 --> P4B["run_full_suite.sh --verify-manifest"]
    P4 --> P4C["run_full_suite.sh --include-heavy<br/>only with --with-retest"]
    P4A --> VCHK{"any validation failure?"}
    P4B --> VCHK
    P4C --> VCHK
    VCHK -->|"yes"| REFUSETAG["die 1: refusing to tag"]
    VCHK -->|"no"| CLS{"release class is FULL<br/>(--production)?"}
    CLS -->|"yes"| EVG{"both evidence halves VALID for this tree?<br/>§11.4.40 retest record · §11.4.185 manual-QA record<br/>each naming a commit still carried, neither stale"}
    CLS -->|"no: prerelease, the default"| P5
    EVG -->|"no"| REFUSEFULL["die 1: FULL release refused —<br/>evidence absent or stale"]
    EVG -->|"yes"| P5["5/8 COMMIT + PUSH prepared release<br/>push_all_upstreams.sh --apply"]
    P5 --> P6["6/8 TAG<br/>tag_and_release.sh --tag --sha --remotes"]
    P6 --> P7["7/8 PUBLISH platform releases<br/>every release object is READ BACK"]
    P7 --> RB{"read-back verdict per target"}
    RB -->|"PASS"| RBOK["counted verified"]
    RB -->|"FAIL"| RBAD["counted failed"]
    RB -->|"UNCONFIRMED"| RBU["named NOT PROVEN PUBLISHED,<br/>exit 0, never folded into PASS"]
    P7 --> P8["8/8 HANDOVER<br/>changelog_edit.py handover, open next cycle"]
    P7 --> REP["docs/qa/releases/&lt;tag&gt;.md<br/>evidence report"]
    P8 --> REP
    P8 --> NEXT["next cycle heading in CHANGELOG.md"]
```

**Source of truth:** the git tree plus the tag namespace. `config/release.conf` supplies the data —
`TAG_PREFIX=helixconstitution-v`, `CHANGELOG=CHANGELOG.md`, `PUSH_REMOTES` (eight named remotes) and
eight `TARGET=` lines naming platform, API base, `owner/repo` and the credential variable. Tokens are
read by variable name only and never printed.

**Failure mode when a stage is skipped.** Phase 4/8 is the first thing between "the tree happens to be
green" and "a tag exists". `validate_fail=1` calls `die 1 "validation failed — refusing to tag"`, so
a release cannot be cut with a mismatched badge row or a suite manifest that does not cover every test
file. Phase 4 also carries the **FULL-versus-PROVISIONAL evidence gate**: if the class is `release`
(`--production`), the engine refuses the FULL label unless this tree carries both a §11.4.40 retest record
and a human §11.4.185 manual-QA record, each naming a commit still carried and neither stale with respect
to non-generated changes (`release_all.sh:367-416`, called at `:1469`). Absence blocks exactly as a FAIL
does. Phase 5/8 is the other guard: if the push to every upstream fails, the run `die`s rather than
tagging, because (its own words) "a release whose commits are not on every upstream is not released,
§11.4.299". And phase 3/8's ordering comment records a measured consequence of getting the order
wrong: badges written before the export pass published `twins-0/7_current` and the tagger refused the
tag.

**What the release path does not do.** It does not publish silently, and it does not report a publish it
could not confirm. A configured platform whose token is absent is printed as `SKIP` in preflight and again
in the per-target result lines; a platform whose create was accepted but whose release object could not be
**read back** is `UNCONFIRMED` — named individually as `NOT PROVEN PUBLISHED`, exit 0, and never folded
into the verified count (`release_all.sh:1649-1655`). The final summary distinguishes `RELEASE COMPLETE`,
`NOTHING PUBLISHED` (tag exists on every upstream, zero platform releases), and `RELEASE PARTIAL` (exit 1).
`docs/qa/releases/<tag>.md` is written *before* the handover commit precisely so the evidence for a release
is committed rather than left as a dirty tree — the script says that ordering was chosen after a regression
test, not by inspection.

**Files involved.** `scripts/release/release_all.sh` (with `scripts/release.sh` as the per-project
symlink shim); `scripts/release/release_changelog.py`; `scripts/release/changelog_edit.py`;
`scripts/release/tag_and_release.sh`; `scripts/release/land_vehicle.sh`;
`scripts/release/pr_landing_check.sh`; `scripts/sync/push_all_upstreams.sh`;
`scripts/testing/sync_issues_docs.sh`; `scripts/testing/export_docs_formats.sh`;
`scripts/doc_revision_bump.sh`; `scripts/testing/update_readme_doc_links.sh`;
`scripts/testing/update_readme_badges.sh`; `scripts/badges/compute_badges.sh`;
`scripts/run_full_suite.sh`; `config/release.conf`; `CHANGELOG.md`; `docs/changelogs/*.md`;
`docs/qa/releases/*.md`.

---

## 5. The sync paths — who pushes to whom, and what runs after a pull

```mermaid
flowchart TB
    subgraph UPSTREAM["Multi-upstream push, §11.4.299"]
        RECIPE["upstreams/*.sh recipes<br/>each exports UPSTREAMABLE_REPOSITORY"]
        INSTALL["install_upstreams.sh"]
        REMOTES["git remotes, one per provider"]
        RECIPE --> INSTALL
        INSTALL --> REMOTES
        MERGED["merged sha on main"] --> PARITY["scripts/sync/verify_upstream_parity.sh<br/>git ls-remote each upstream, read-only"]
        REMOTES --> PARITY
        PARITY -->|"BEHIND"| PUSH["scripts/sync/push_all_upstreams.sh --apply<br/>SHA:refs/heads/BRANCH, never forced"]
        PUSH --> PARITY2["verify_upstream_parity.sh<br/>read-back"]
        PARITY -->|"CURRENT or AHEAD"| DONE["landing complete"]
        PARITY2 --> DONE
    end

    subgraph PULLHOOK["Constitution pull hook"]
        GITHOOK["scripts/hooks/post-merge<br/>scripts/hooks/constitution-submodule-post-checkout"]
        GITHOOK -->|"old and new gitlink ids"| HOOK["scripts/post_update_hook.sh"]
        HOOK --> S1["STEP 1 diff ORIG_HEAD..HEAD"]
        S1 --> S2["STEP 2 register skills"]
        S2 --> S4["STEP 4 install git hooks"]
        S4 --> S5B["STEP 5b hub-structure gates<br/>0 PASS, 1 FAIL, 3 SKIP, else BLIND"]
        S5B --> S5C["STEP 5c upstream sync check, read-only"]
        S5C --> S5D["STEP 5d DeepWiki badge sync"]
        S5D --> S6["STEP 6 summary, exit status"]
    end

    subgraph DEEPWIKI["DeepWiki badge sync"]
        DW["scripts/deepwiki/deepwiki.sh sync --root"]
        DWP["scripts/deepwiki/deepwiki.py"]
        DW --> DWP
        DWP -->|"VERIFIED positive only"| BADGELINE["one README badge line in the consumer"]
        DWP -->|"SKIP, CANNOT-DETERMINE, DEFERRED"| NOWRITE["no write, exit 0, verdict printed"]
    end

    S5D --> DW
    S5C --> PARITY
```

**Source of truth.** For the push lane: each repository's own declarations — the union of every push
URL of every remote (`git remote get-url --all --push`, *not* first-URL-only) and every
`UPSTREAMABLE_REPOSITORY` exported by an *enabled* `upstreams/*.sh` recipe (`*.sh.disabled` does not
count). For the pull lane: the constitution commit that was just checked out, identified by the
gitlink pair the parent's git hook hands over as `CONSTITUTION_UPDATE_OLD_REF` /
`CONSTITUTION_UPDATE_NEW_REF` (both must be real commit ids in the submodule, or the hook falls back
to `ORIG_HEAD` / `HEAD~1` and says so). For the DeepWiki lane: the index itself, probed live.

**Failure mode when a stage is skipped.**

- *A merge that reaches only one host.* `verify_upstream_parity.sh` is the whole defence, and it is
  read-only by construction (`git ls-remote`, `git rev-parse`, `git merge-base --is-ancestor`,
  `git remote`, `git config` — nothing else). Its verdict vocabulary is closed: CURRENT / AHEAD /
  BEHIND / DIVERGED / DIFFERS / UNREACHABLE / NO-BRANCH / EXEMPT, exit 0 only when every upstream is
  CURRENT, AHEAD or EXEMPT, and **exit 2 is never a pass** (an unreachable upstream cannot be reported
  as in sync). Skip it and "merged" reads as "delivered" while a clone of any other upstream has none
  of the work.
- *A push that fails and is not reported.* `push_all_upstreams.sh` pushes the refspec
  `SHA:refs/heads/BRANCH` with no `+` and no `--force`; git itself refuses a non-fast-forward and the
  refusal is printed as `BLOCKED`, with a `BLOCKED` result forcing exit 1 even over a 2.
- *A hook that never runs after a pull.* The hook is invoked by the parent repository's git hooks, not
  by the constitution. If those hooks are absent (or `git config constitution.autoPropagate false` /
  `CONSTITUTION_AUTO_PROPAGATE=off` is set), the newly pulled constitution simply sits there: no skill
  registration, no gate run, no badge sync. Nothing in the constitution can detect its own
  non-invocation — this is precisely the "a gate nobody invokes is configured, not in use" trap the
  hook's STEP 5b comment cites (§11.4.196(F)).
- *A hook that fails the pull.* Steps 2–5b are isolated via `run_step`: a failing step is recorded as an
  ERROR and the next step still runs, so the hook's exit code reports the failure without abandoning
  the remaining propagation. STEP 5d is stricter still — it always returns 0, because an unreachable
  third party must never break a consumer's pull (a false refusal is as wrong as a missed defect).

**The DeepWiki lane is deliberately inert by default.** `DEEPWIKI_BADGE_SYNC` defaults to `offline`
(no network, no write); `dry-run` probes without writing; `apply` writes the badge line only after a
VERIFIED positive; `off` skips the engine entirely. An unknown value is treated as `offline`, never as
`apply`. The engine exits 0 on every verdict so a third-party outage cannot fail a build, and the hook
re-reads the `DEEPWIKI_SYNC verdict=` line to report which verdict it got.

**Files involved.** `install_upstreams.sh`; `upstreams/*.sh` (`github.sh`, `gitlab.sh`,
`m3w.sh`, `gitflic.sh`, `gitverse.sh`, `vasic_digital_github.sh`, `vasic_digital_gitlab.sh`; no Codeberg recipe for this repository since
2026-12-09, see [forges and mirrors](../forges_and_mirrors.md));
`scripts/sync/verify_upstream_parity.sh`; `scripts/sync/push_all_upstreams.sh`;
`scripts/sync/sync_all_upstreams.sh`; `scripts/sync/verify_constitution_latest.sh`;
`scripts/hooks/post-merge`; `scripts/hooks/constitution-submodule-post-checkout`;
`scripts/post_update_hook.sh`; `scripts/deepwiki/deepwiki.sh`; `scripts/deepwiki/deepwiki.py`;
`scripts/deepwiki/deepwiki_badge.conf.example`; `config/static_badges.list` (where the resulting "Ask DeepWiki"
link badge is declared as a static badge).

---

## Derived section — the work-item path, measured

Every arrow in §2 was traced by hand to a file that was opened. This section exists because a traced
arrow and a live data flow are two different claims: the arrows say *where data can go*; these
counts say *where it actually went*. Unlike the rest of this document, the table below is **DERIVED**
— regenerate it with the commands shown and it either matches or the flow has changed.

```bash
cd "$(git rev-parse --show-toplevel)"
sqlite3 docs/workable_items.db "select 'schema_version', value from meta where key='schema_version';"
sqlite3 docs/workable_items.db "select 'items', count(*) from items;"
sqlite3 docs/workable_items.db "select 'doc_segments', count(*) from doc_segments;"
sqlite3 docs/workable_items.db "select 'item_history', count(*) from item_history;"
for f in docs/Issues.md docs/Fixed.md docs/Issues_Summary.md docs/Fixed_Summary.md; do
  printf '%s\t%s headings\n' "$f" "$(grep -c '^## ' "$f")"
done
```

Measured 2026-12-07:

| Stage of the §2 flow | Live figure | Meaning |
| --- | --- | --- |
| `docs/workable_items.db` `meta.schema_version` | 8 | matches the engine's current schema (`CM-WORKABLE-ITEMS-DB-PRESENT` check C6) |
| `items` rows | 639 | the store the renderers read |
| `doc_segments` rows | 641 | per-item document segments, slightly ahead of `items` because raw segments exist |
| `item_history` rows | 1261 | every status move is recorded, so a rendered status has a history row behind it |
| `docs/Issues.md` H2 headings | 546 | the open tracker as rendered |
| `docs/Fixed.md` H2 headings | 92 | the closed archive as rendered |

The two heading counts exceed the item counts on purpose and must not be read as a discrepancy: a
tracker file also carries carrier sections (governance prose, per-anchor blocks) that are `## `
headings but not items. `items` is the exact figure; the heading counts are a shape indicator.

What this section is for, and what it is not:

- **For:** a stage that stops writing is visible as a count that stops moving. If `items` grows while
  `Issues.md` headings do not, the `sync db-to-md` arrow in §2 is broken, and this table says so
  without anyone re-reading the flow.
- **Not for:** proving the arrows are the *only* paths. A count cannot show that no other writer
  exists; only reading the writers can, which is what §2's per-arrow file references are for.
- **Known asymmetry:** `doc_segments` (641) exceeds `items` (639). That is expected — the segment
  table carries `kind='raw'` rows for document text that is not an item (headings and prose between
  items). A `doc_segments` count *equal* to `items` would be the surprising observation.

**The DDL under this flow was reconciled on 2026-12-07.** §2 lists `scripts/workable-items/schema.sql`
as one of the files involved. That file was a stale reference copy — a database materialised from it
did not reproduce the live schema — and it is now a generated mirror of the authoritative embedded
DDL, with the divergence and the measurement recorded in its own header. Anything reading §2's last
paragraph as "`schema.sql` is the schema" should read that header instead.

---

## What is deliberately not drawn

Accuracy over completeness, per §11.4.258 and §11.4.6:

- **`docs/issues/ATM-NNN/Reopens.md` per-item history (§11.4.55).** `docs/issues/` does **not
exist** in this checkout (verified: `ls docs/issues` fails), so there is no producer→consumer arrow to
  draw. Not drawn rather than drawn as intent.
- **Verdicts feeding the badge row.** No such path exists (the dotted edge in §1). The badge row is
  inventory-derived; verdict coverage is a separate, deferred concern.
- **`docs/qa/README.md` generation.** The index exists and lists 296 documents; no generator for it was
  found under `scripts/`, so its regeneration mechanism is `UNCONFIRMED`. It is described as
  hand-maintained, not as generated.
- **A CI entry point.** No `.github/workflows/` or `.gitlab-ci.yml` exists in this repository, so the
  gate corpus is not run by a CI file *here*; it is run by consumers' pre-build sweeps, by the hook's
  STEP 5b subset, and by `scripts/run_full_suite.sh` executing the gates' own tests and mutation tests.
  No CI arrow is drawn for that reason.
- **The Jev decision layer, CodeGraph/Lumen indexes, and the multitrack ruler.** All real, all in
  `scripts/`, all outside the five flows this document scopes.

---

## Rendering verification

- The Mermaid blocks were rendered with **`mmdc` (mermaid-cli)** on this host, one file per block, so
  the syntax is proven to parse and produce an SVG rather than asserted to.
- Not verified: how GitHub, GitLab or the repository's own Pandoc-based renderer
  (`scripts/render/render-governance-twins.sh`, gated by the formats-export switch) display these
  blocks. `UNCONFIRMED` for those targets — only `mmdc` was executed.

Method, in full: extract each fenced `mermaid` block to its own `.mmd` file, render it, and require a
non-empty SVG. Before rendering, each block was also checked to contain exactly one diagram-type
keyword on its first line, so a block that accidentally holds two diagrams cannot pass.

```text
blocks extracted: 6
b1: 58 lines, opener='flowchart TB'   -> RENDER OK (49 KB svg)
b2: 27 lines, opener='flowchart TD'   -> RENDER OK (38 KB svg)
b3: 30 lines, opener='flowchart TD'   -> RENDER OK (38 KB svg)
b4: 17 lines, opener='flowchart TD'   -> RENDER OK (28 KB svg)
b5: 29 lines, opener='flowchart TD'   -> RENDER OK (50 KB svg)
b6: 37 lines, opener='flowchart TB'   -> RENDER OK (43 KB svg)
```

---

## Related diagrams

[architecture](architecture.md) · [installer flow](installer_flow.md) · [update flow](update_flow.md) ·
[trust model](trust_model.md) · [mode detection](mode_detection.md) ·
[agent selection sequence](agent_selection_sequence.md) · [layout before/after](layout_before_after.md) ·
[prompt rotation state](prompt_rotation_state.md) · [safety and backup](safety_backup_model.md) ·
[extension lifecycle](extension_lifecycle.md) · [decision flow](decision_flow.md)
