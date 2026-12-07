# generated_artifact_causality.py

**Revision:** 1
**Last modified:** 2026-12-07T14:34:44Z

| Field | Value |
| --- | --- |
| Path | `scripts/gates/lib/generated_artifact_causality.py` |
| Used by | `scripts/gates/cm_generated_artifacts_single_writer.sh` (the judgement and its control needle) |
| Created | 2026-12-08 |
| Status | active |
| Registry (consumer DATA) | `config/generated_artifacts.tsv` |

## Overview

The single derivative-causality classifier behind `CM-GENERATED-ARTIFACTS-SINGLE-WRITER`.

For a range of commits it decides, per commit, whether every change to a **derivative** was
**caused** in that same commit:

* a derivative is either a row of the registry (`config/generated_artifacts.tsv`) or an **export
  twin** — a tracked `<X>.html` / `<X>.pdf` whose sibling `<X>.md` is also tracked;
* a change is CAUSED when at least one of the derivative's declared sources changed in the same
  commit, or when the commit message carries `Regenerate: <path> — <reason>`;
* anything else is an UNCAUSED change.

It lives in `scripts/gates/lib/` rather than inside the gate because the gate's own control needle
must run **this** classifier over throwaway repositories (§11.4.227 one mechanism; §1.1 the mutation
must be able to change this classifier's verdict, not a second copy's).

## Prerequisites

* `python3` 3.9+ (uses `from __future__ import annotations`).
* `git` on `PATH`.
* Read access to the registry and to the inspected repository.

## Usage examples

```bash
# judge HEAD only (same default as the gate)
python3 scripts/gates/lib/generated_artifact_causality.py --root .

# judge a range and print the churn metric
python3 scripts/gates/lib/generated_artifact_causality.py --root . --range "HEAD~60..HEAD" --report

# judge with an explicit registry (this is how the mutation test points it at fixtures)
python3 scripts/gates/lib/generated_artifact_causality.py --root /tmp/fix --config /tmp/fix/config.tsv
```

Exit codes are the verdict: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP. Output lines are prefixed
`GENERATED-ARTIFACTS: ` so a caller can parse `VERDICT:`, `FINDING`, `MARKED` and `REPORT` lines
without a second format.

## Edge cases

* **Registry malformed** (fewer than 3 TAB fields, no artefact, no writer, a duplicate of the same key,
  a `twins` row twice) → BLIND, never a guess.
* **A declared artefact with an empty source list** → BLIND. An artefact nothing could ever cause
  would fail on every real regeneration, which is a §11.4.201(1) false refusal — refusing the
  declaration is the honest answer.
* **Export twins tracked but no `twins` registry row** → BLIND. The exporter sources are then
  undeclared, so a legitimate exporter change would be misreported as uncaused.
* **A declared artefact that is not tracked at the judged revision** → BLIND. A declaration naming
  nothing cannot be judged and must not be reported clean.
* **No twins and no declared derivatives** → SKIP (exit 3), the §11.4.96 latent-binding case.
* **Merge commits** are skipped (`git rev-list --no-merges`): a merge does not author a derivative
  change, the contributing commits do.
* **Renames** are not followed (`--no-renames`): a rename appears as delete + add and both names are
  judged against the source sets.
* **Root commits** diff against the empty tree, so a first commit carrying a twin and its `.md`
  together is caused.
* **A `Regenerate:` line with no reason** is recorded as a bare marker: it buys nothing, and the gate
  prints a NOTE explaining why the FAIL stands.

## Internal behaviour

1. Clear the caller's repository-locating git variables (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`,
   …) so an ambient value cannot aim the git read commands at another repository.
2. Parse the registry into declared derivatives plus, optionally, the `twins` exporter source list.
3. Resolve the judged commits and the end revision.
4. List the end revision's tree once (`git ls-tree -r`) and discover the export-twin class from it.
5. Per commit: `git diff-tree --no-renames` against the first parent, read the message, parse the
   `Regenerate:` lines, then decide caused / marked / uncaused for each changed derivative.
6. Print `MARKED`, `REPORT`, `FINDING` lines and one `VERDICT:` line; exit with the verdict code.

Nothing is written to the inspected repository — only read-only git commands run.

## Related scripts

* `scripts/gates/cm_generated_artifacts_single_writer.sh` — the seam that runs this classifier, pairs
  it with a control needle, and maps its exit code to the gate verdict.
* `scripts/gates/cm_generated_artifacts_single_writer_mutation_test.sh` — injects defects into a copy
  of this file and requires each to change a verdict.
* `config/generated_artifacts.tsv` — the registry this file reads.

## Honest boundary (§11.4.6)

It proves a derivative's change is accompanied by a declared cause, or by a recorded regeneration
line. It does **not** prove the derivative was truly regenerated from that cause (§11.4.6): a hand
edit landing beside a genuine source change passes here, and the EQUALITY gates own that. It says
nothing about undeclared files that are not export twins, and it judges committed history only.

## Last verified

2026-12-08 — PASS on this tree at `HEAD`; FAIL on `HEAD~60..HEAD` with 27 findings; 7/7 classifier
mutants killed by the paired mutation test.
