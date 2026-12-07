# cm_generated_artifacts_single_writer.sh

**Revision:** 1
**Last modified:** 2026-12-07T14:34:44Z

| Field | Value |
| --- | --- |
| Path | `scripts/gates/cm_generated_artifacts_single_writer.sh` |
| Gate id | `CM-GENERATED-ARTIFACTS-SINGLE-WRITER` |
| Created | 2026-12-08 |
| Status | active |
| Paired mutation test | `scripts/gates/cm_generated_artifacts_single_writer_mutation_test.sh` |
| Classifier | `scripts/gates/lib/generated_artifact_causality.py` |
| Registry (consumer DATA) | `config/generated_artifacts.tsv` |
| Source finding | `docs/findings/efficiency_audit_v77.md` acceptance condition 3 |

## Overview

Six of the eight most-churned committed files in this repository are build derivatives: the same
build output born, changed and re-committed 9–14 separate times inside 20 hours
(`docs/findings/efficiency_audit_v77.md` §2). The audit's acceptance condition 3 is "no generated
artefact is committed outside the sync wrapper".

This gate is the **decidable form** of that condition. It does not try to stop derivatives from
changing — a derivative must change whenever its source does, and refusing that would refuse
correctness. It requires that a derivative changes **only with its cause**:

> In every judged commit, a declared derivative — or an export twin `<X>.html` / `<X>.pdf` of a
> tracked `<X>.md` — that CHANGED must have at least one of its **declared sources** also changed in
> that same commit, **or** the commit must carry `Regenerate: <path> — <reason>`. Anything else is an
> UNCAUSED derivative change and FAILs.

## Why this check and not "more than N commits in a window"

The audit proposed, as the simpler alternative, "FAIL if a generated artefact appears in more than N
distinct commits within a window without a corresponding source change". That variant has **two
invented parameters** and an unstable verdict:

| Problem | Consequence |
| --- | --- |
| Any `N` is arbitrary | The audit's own numbers (9, 10, 13, 14) do not separate churn from a legitimately busy week. A gate whose threshold nobody can derive is a gate that gets tuned to pass. |
| A wall-clock window | The same commit is clean on Monday and dirty on Wednesday. A verdict that depends on **when the gate ran** violates §11.4.50 (N iterations, identical inputs, identical verdict). |

The cause rule has **zero invented parameters** and is a pure function of the git object graph plus
the commit message. Frequency becomes a *consequence* of it rather than a second rule: a derivative
re-committed 14 times a day means a source changed 14 times a day, so the lever that actually reduces
the derivative's churn is batching the **source** changes. The gate still prints the per-artefact
churn count under `--report`, so the audit's metric stays available as a measurement without being
turned into an arbitrary gate.

### Why it cannot false-positive

A derivative's bytes are a function of its declared sources. A change with no source change therefore
has no possible cause. Both legitimate shapes are covered:

* **CAUSED** — a declared source changed in the same commit → PASS. This is what a correct sync does.
* **MARKED** — an out-of-tree or review-act cause (a device that came back, a reviewer re-accepting a
  pin, a curated row edit) → `Regenerate: <path> — <reason>` → PASS, and the marker is **counted and
  printed**. A marker with **no reason** is refused: an unexplained regeneration is not a recorded one.

Two false refusals were found and closed while building this gate, and both are now recorded in the
registry as permanent regression cases:

| Measured case | Why it would have been a false refusal | Closure |
| --- | --- | --- |
| `272d119c` committed `docs/custody.db` beside `docs/qa/custody/CON-487/{red,green}.txt` and no gate at all | recording a custody pair is a legitimate cause that does not touch the gate corpus | `docs/qa/custody/` and `config/custody.conf` added to the custody store's source set |
| `0d4a2834` removed a `config/full_suite_manifest.tsv` row because `tests/test_run_full_suite.sh` and `tests/testing/test_compute_badges.sh` changed | the §11.4.40 census spans the whole tree, not just `scripts/` | `tests/` and `docs/qa/` added to the manifest's source set |

## Prerequisites

* `bash`, `git`, `python3`.
* A readable registry at `config/generated_artifacts.tsv` (or `--config`).
* The inspected directory must be the top of a git work tree.

## Usage examples

```bash
# judge the commit that is about to become the delivered tip (the default: HEAD only)
scripts/gates/cm_generated_artifacts_single_writer.sh --root .

# audit a stretch of history and get the churn measurement with it
scripts/gates/cm_generated_artifacts_single_writer.sh --root . --range "HEAD~60..HEAD" --report

# judge one commit
scripts/gates/cm_generated_artifacts_single_writer.sh --root . --range v73.7
```

Output shapes:

```
GENERATED-ARTIFACTS: NEEDLE NC1=detected NC2=detected NC3=clean NC4=clean+marked
GENERATED-ARTIFACTS: MARKED commit=abc1234 artefact=data.tsv reason='reviewer re-accepted the pin'
GENERATED-ARTIFACTS: REPORT judged_commits=60 tracked_files=13862 twins=28 declared=2 marked=0
GENERATED-ARTIFACTS: REPORT churn artefact=docs/custody.db commits=11
GENERATED-ARTIFACTS: FINDING UNCAUSED commit=deadbee artefact=AGENTS.html kind='export twin of AGENTS.md' subject='re-export twins'
GENERATED-ARTIFACTS:   expected cause (none changed in that commit): AGENTS.md, scripts/testing/export_docs_formats.sh, ...
GENERATED-ARTIFACTS:   sanctioned writer: bash scripts/testing/export_docs_formats.sh
GENERATED-ARTIFACTS:   fix: regenerate it in the SAME commit as its source, or add `Regenerate: AGENTS.html — <reason>` (audited exception)
GENERATED-ARTIFACTS: VERDICT: FAIL
```

## Verdicts

| Exit | Verdict | Meaning |
| --- | --- | --- |
| 0 | PASS | every judged derivative change was caused in its own commit (or Marked) |
| 1 | FAIL | at least one UNCAUSED derivative change; each is printed with its expected causes, the sanctioned writer and the fix |
| 2 | BLIND | the instrument cannot be trusted: the classifier's own control needle did not reproduce its four expected verdicts, the registry is missing/malformed/declares an untracked artefact, export twins exist but no `twins` row is declared, or the range does not resolve |
| 3 | SKIP | the tree has neither an export twin nor a declared derivative (§11.4.96 latent binding) — never a silent PASS |
| 64 | usage error | bad arguments |

A zero finding from a BLIND instrument is never reported as PASS (§11.4.201(6)).

## Edge cases

* **Merge commits are not judged.** A merge does not author a derivative change; the branch's own
  commits do, and they are judged individually (`git rev-list --no-merges`).
* **Renames are not followed.** `--no-renames` keeps the changed-path list literal; a rename shows as
  delete + add, and both names are judged against the source sets.
* **Root commits** are diffed against the empty tree, so a first commit carrying a twin and its `.md`
  together is CAUSED.
* **A curated edit of a generated file** (a reviewer flipping one manifest row) has no source to
  declare. It FAILs until it carries a `Regenerate:` line — by design: the review act must leave an
  audit trail. Measured case `a1aaee5e` (a tier changed with nothing else in the commit).
* **A repair of a lagged twin** (regenerating an export whose `.md` has not changed since the stale
  export was committed) also has no source change in that commit and likewise needs the marker,
  naming the repair.
* **`README.md` is not declared.** It is a hybrid: hand-written prose plus two generated sections. A
  same-commit-cause rule would fire on every prose edit, so its generated sections are covered
  instead by the EQUALITY gates `CM-README-BADGES-MATCH-COMPUTED` and `CM-README-DOC-LINK-FRESHNESS`,
  which catch the real failure (a stale section) without punishing prose.
* **A tree with an unreadable registry is BLIND, not PASS.** Nothing about the gate's own inputs is
  guessed.

## Internal behaviour

1. Clear the caller's repository-locating git variables (an ambient `GIT_DIR` would aim both the
   needle and the judgement at the wrong repository).
2. Resolve the classifier path through `cm_gate_env_set` (a verdict-affecting override is honoured
   only under `HELIX_TEST_MODE=1` and only under the temp root).
3. Run the control needle: build two throwaway git repositories and classify four commits — an
   uncaused twin change (must be caught), an uncaused declared-derivative change (must be caught), a
   caused change (must be clean, the §11.4.201(1) golden-FALSE) and an uncaused change carrying a
   reasoned `Regenerate:` line (must be clean and MARKED). A miss on any member ends the gate BLIND.
4. Run the same classifier over the real range and map its exit code to the verdict.

The classifier itself (`scripts/gates/lib/generated_artifact_causality.py`) parses the registry,
discovers the export-twin class from the judged tree (never from a hand list, §11.4.251), resolves
the commits, diffs each against its first parent, and decides caused/marked/uncaused per artefact.

## Related scripts

* `scripts/gates/lib/generated_artifact_causality.py` — the classifier this gate and its needle share.
* `scripts/gates/cm_generated_artifacts_single_writer_mutation_test.sh` — the §1.1 paired mutation test.
* `scripts/testing/sync_issues_docs.sh` — the doc-sync wrapper; it is the sole writer path for
  `README.md`'s two generated sections and for the tracker/summary/export set.
* `scripts/run_full_suite.sh --generate-manifest --write` — the sole writer of
  `config/full_suite_manifest.tsv`.
* `scripts/custody/record_custody_pairs.sh`, `scripts/custody/custody_sweep.py` — writers of
  `docs/custody.db`.
* `scripts/gates/cm_readme_badges_match_computed.sh`, `scripts/gates/cm_readme_doc_link_freshness.sh` —
  the EQUALITY half for `README.md`'s generated sections.
* `scripts/gates/cm_full_suite_manifest_complete.sh` — the EQUALITY half for the full-suite manifest.

## Honest boundary (§11.4.6)

It proves a derivative's change is accompanied by a declared cause, or by a recorded regeneration
line. It does **not** prove the derivative was truly regenerated from that cause — a hand edit landing
beside a genuine source change passes here, and the EQUALITY gates named above own that. It says
nothing about undeclared files that are not export twins. It judges committed history only, so
uncommitted and staged work is not seen (commit, then judge). It is not a security boundary and it
does not prevent a dependency or a generator from changing behaviour.

## Last verified

2026-12-08 — gate PASS on this tree at `HEAD`; FAIL on `HEAD~60..HEAD` with 27 findings (26 export
twins committed after their `.md`, 1 curated manifest row with no recorded reason); paired mutation
test PASS (9 fixtures, 7/7 mutants killed).
