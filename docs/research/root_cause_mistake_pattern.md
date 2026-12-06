# Why we made so many mistakes — root-cause analysis (§11.4.102)

| Field | Value |
|---|---|
| Revision | 1 |
| Last modified | 2026-12-06T19:30:00Z |
| Status | active |
| Status summary | One root cause, five gate instances, three process instances; adjustment is mechanical |

Operator mandate: *"Misjudgments and shortcomings we made MUST BE prevented from not happening in the future! We MUST investigate why we have so much of mistakes!"*

This is the Phase-4.5 answer: what is the ONE architectural flaw that produced all of these, not a list of
the individual bugs.

---

## 1. The inventory — what actually went wrong

**Five instruments reported a proxy as the condition.** Each was reported as green, each was believed,
and each had been believed for weeks:

| Instrument | What it claimed | What it read |
|---|---|---|
| `cm_zero_findings_monotone_ratchet` | the tree's finding count | the checked-in ledger |
| `tests/test_type_coverage.sh` | each type is COVERED | the manifest's *text* |
| sweep class `gap` | 594 findings in the codebase | a registry **line count** |
| README "Facts at a glance" | "every number computed from this repository" | hand-typed values |
| `record_custody_pairs.sh` | the evidence class achieved | the literal `source` |

**Three process instances of the same defect, in my own work and the agents':**

- I ran a Python parser on a bash script and reported "SyntaxError" — I did not check the file's type first.
- I measured a gate with `rc=$?` after a pipe, which read `tail`'s status, not the gate's.
- I told an agent to demonstrate a refusal on a file it was not working on; it correctly answered "No item
  closed — plainly" instead of inventing an answer.

**Two more that cost real time:** a heredoc commit that never executed (the harness intercepted the call, so
`git log` still showed the old HEAD and I had to verify and redo it), and a `mktemp`-is-a-guard premise in a
brief that the sweep's own comment contradicts.

## 2. Phase 4.5 — the pattern, stated as one sentence

**Every single one is the same defect: an assertion made where a measurement was available, by the party
that benefits from the answer.**

That is not five bugs. That is one habit with five instances.

## 3. Why the existing rules did not stop it

The constitution already forbids all of this:

- §11.4.6 — no guessing
- §11.4.201(6)–(8) — a measurement must assert the real condition; a null needs a control needle
- §11.4.240 — producer ≠ verifier
- §11.4.249 — the gate must not audit itself
- §11.4.273 — census instruments must be control-needled

**The rules were not missing. Compliance was.** So the useful question is not "which rule do we add" but
"why does a documented rule not bind?"

Three structural reasons, each visible in what happened:

### 3.1 Nothing REFUSES an unmeasured claim

Every one of these gates *exits 0*. There is no seam that says "you reported a number; where did it come
from?" A rule in prose is a suggestion; a rule at a seam is a constraint. §11.4.205's test applies exactly:
*"if I documented this and nobody implemented the hook, would anything catch it?"* For all five, the answer
was **no**.

### 3.2 The mutation test read the same artefact as the gate

This is the load-bearing finding, and it explains why the paired-mutation discipline did not catch them.

`cm_zero_findings_monotone_ratchet_mutation_test.sh` has 9 passing sub-cases. They mutate **the ledger**
and assert the gate notices. They pass. And the gate still could not tell a clean tree from a stale ledger,
because **mutating the artefact the gate reads makes gate and mutation test change together**.

That is §11.4.249's third collapse — *gate = verifier* — and it is invisible to mutation tests that operate
on the artefact instead of the condition. A mutation test proves a gate is falsifiable **with respect to its
inputs**. It cannot prove those inputs are the right ones.

### 3.3 The producer of a claim was also its verifier

Each gate was built by whoever had just done the work it was meant to check, on the easiest surface to
query. That is §11.4.240 exactly. A gate built to confirm your own work will measure what is convenient.

## 4. The adjustment — mechanical, not exhortatory

A new rule would be the fifth time we wrote "measure, don't assert" and watched it not bind. So the
adjustment is a seam plus a measurement of ourselves:

### 4.1 Classify every gate's mutation test: does it mutate the CONDITION or the ARTEFACT?

Build one instrument that, for each gate with a paired mutation test, determines what the mutation actually
changes:

- **`condition`** — the mutation changes the *tree* (the thing the gate is supposed to be about), and the
  gate fails. This is a real mutation.
- **`artefact`** — the mutation changes the ledger / manifest / registry / record the gate reads. The gate
  fails, but it proves nothing about the condition.
- **`none`** — no paired mutation at all.

`artefact` and `none` are both findings. `artefact` is the dangerous one, because it *looks* rigorous.

### 4.2 The ratchet on the classification

`artefact`-class mutation tests may only decrease. New or modified ones must be `condition`-class. This is
the §11.4.135 monotone-ratchet pattern applied to the quality of our own verification.

### 4.3 Record every claim's provenance

Any gate that prints a count must print the command that produced it, or the file plus a timestamp it was
derived from. A number with no provenance is treated as a guess (§11.4.6).

## 5. Known issues — all of them, tracked, none dropped

Every finding from this session is filed rather than remembered. The list is the mission's `PHASE2_FINDINGS.md`
plus this document; nothing in either is closed until it carries evidence.

**Open, measured, and owed:**

88 incomplete custody items · 581 unimplemented gate promises · ~1005 code findings ·
2 test types PARTIAL (full-automation: baseline RED on 3 pre-existing unrelated failures;
HelixQA: topology absent — 6 of 8 `replace` targets missing) · the §11.4.40 full retest
(blocked on a frozen tree) · GitVerse 415 gateway refusal · the GitHub org fine-grained-PAT
policy blocking `gh`-mediated work.

## 6. Honest boundary

This analysis does not claim the next five gates will be correct. It claims that the *class* of failure —
reporting a proxy as the condition — now has a detector, a ratchet, and a provenance requirement, so an
instance must be argued rather than merely asserted. §11.4.118 still applies: a detector finds what it was
built to find, and the discovery pressure must keep running.

---

## Addendum 2026-12-06 — the custody accounting gap (5 of 24 GREEN have no probe row)

While reconciling custody numbers I found a discrepancy I could not close, and I
am recording it rather than smoothing it.

**What is true (measured):**
- `verdicts` holds GREEN verdicts for **24** distinct items.
- `scripts/custody/probes/live_items.tsv` holds **19** data rows.
- 5 items carry GREEN verdicts but have **no `live_items` row**:
  `CON-020`, `CON-220`, `CON-236`, `CON-256`, `CON-260`.
- The sweep reports `complete=22`, i.e. it excludes 2 of those 5 but counts 3.

**What I could not determine:** *why* the sweep counts 3 of the 5. The sweep's
`complete` list is built by its own completeness checks, not by joining
`live_items`, and I did not read far enough to say which check admits 3 and
rejects 2. I am NOT going to assert a cause I did not verify (§11.4.6).

**Why this matters even though it is only 2 items:** the same number is
reported in three places — `CUSTODY: complete=22`, the `CON-…` closure entries,
and the docs — and they do not share one derivation. That is the D44
claim-provenance problem again: a count that cannot name how it was computed is
a guess wearing a number.

**Next step, named:** make `complete` derive from a single join over
`verdicts ∧ live_items ∧ guard_registry`, so all three reports can only ever
agree, and so a GREEN without a probe row is a visible gap rather than a silent
inclusion or exclusion. Tracked; not done.

**Fifth instrument-aim error of the same session:** my first pass at this
comparison read `live_items.tsv` column 1 assuming a tab-delimited data table,
but the file begins with `#` comment headers and my parser silently took the
wrong column — producing a false list of "orphans" that included `CON-020`,
which *is* present in a data row. §11.4.201(7)(b) again: the null (or here, the
mismatch) was not evidence until a control proved the parser could see a known
row.
