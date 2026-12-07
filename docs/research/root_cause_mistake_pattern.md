# Why we made so many mistakes — root-cause analysis (§11.4.102)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Last modified | 2026-12-06T19:55:32Z |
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
| --- | --- | --- |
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
  *[WRONG — kept as recorded; corrected under Resolution below: all 5 are counted,
  and the 2 uncounted GREEN items (`CON-425`, `CON-497`) are not done-claiming
  items.]*

**What I could not determine (SUPERSEDED — see the Resolution below; the measurement above that says "excludes 2 of those 5 but counts 3" is WRONG):** *why* the
sweep counts 3 of the 5. The sweep's
`complete` list is built by its own completeness checks, not by joining
`live_items`, and I did not read far enough to say which check admits 3 and
rejects 2. I am NOT going to assert a cause I did not verify (§11.4.6).

**Why the unresolved version mattered:** the same number was believed to be
reported in three places — `CUSTODY: complete=22`, the `CON-…` closure entries,
and the docs — as if each were derived independently. That is the D44
claim-provenance problem again: a count that cannot name how it was computed is
a guess wearing a number.

---

### Resolution 2026-12-06 (measured against the code, not inferred)

**The gap is an accounting error in this addendum, not a defect in the sweep.**
Reading `scripts/custody/custody_sweep.py` and re-measuring the store, all three
numbers are correct and describe **three different populations**. None of them
ever disagreed.

**The exact completeness predicate** (`custody_sweep.py`, 2118 lines):

1. `1709` — `done_items = [i for i in items if i["status"] in done_ready]`.
   `done_ready_statuses` (`config/custody.conf:54`) is
   `Fixed (→ Fixed.md), Implemented (→ Fixed.md), Completed (→ Fixed.md),
   Ready for testing, In testing`. An item in any other status is **never
   evaluated** — it cannot be `complete`, and it cannot be `incomplete` either.
2. `chain_status` (`1568`) decides the item, one guard at a time:
   - `1585` no `guard_registry` row keyed to the exact item id → `L2-NO-GUARD`, false;
   - `1590` row present but resolves to no guard → false;
   - `1610`–`1629` the guard file must exist and be executable (`L3`);
   - `1630` `pair_gaps` (`1419`) must be empty: a RED(exit≠0)+GREEN(exit=0)
     pair in `v_custody_verdict_pair`, GREEN exit exactly `0` (`1554`),
     `green_iterations` ≥ the floor (`1497`), evidence class ≥ the per-type
     §11.4.226 floor (`1509`/`1516`), evidence files present, non-degenerate and
     bound to the pair (`1533`–`1539`), provenance and target identity recorded
     (`1471`/`1482`);
   - `1632`–`1633` **at least one** guard holding the whole chain → `True`.
3. `1758` / `1779` append to `complete`; `1760` / `1773` / `1781` to `incomplete`.

The whole chain is read by **one** join, `read_chain` (`762`–`781`):
`guard_registry g LEFT JOIN v_custody_verdict_pair p ON p.guard_id = g.guard_id`
plus `read_verdict_item_ids` (`783`). `live_items.tsv` is **not part of it**:
grep for `live_items` in `custody_sweep.py` returns **0** hits (same instrument
returns 7 for `guard_registry` — a same-class control needle, §11.4.201(7)(b)).

**Which of the 5 are admitted — ALL FIVE.** Measured by importing the module and
calling `chain_status` per item: `CON-020`, `CON-220`, `CON-236`, `CON-256`,
`CON-260` are all in `complete`, and the sweep prints them as
`CUSTODY-INFO[SHRINKABLE]: … is now resolved`. The 22 is *not* "24 minus 2 of
those 5".

**The two GREEN items that are not in `complete` are `CON-425` and `CON-497`,
and neither is a done-claiming item:** both hold status `In progress`, which is
absent from `done_ready_statuses`, so line `1709` filters them out before any
chain is examined. Their chains are in fact sound (adding them to `done_items`
returns `complete=True`). **Both have a `live_items` row.** So the correlation
the addendum assumed is inverted: every probe-row-less GREEN item is counted,
and the two uncounted ones have probe rows.

**`19` is not a completeness counter.** `live_items.tsv` is the per-item DATA for
one probe, `scripts/custody/probes/live_artifact_probe.sh`; 19 rows = 19 items
served by that shared probe (all 19 are a subset of the 24 GREEN ids, measured).
`CON-020` is excluded from that table **by design and by written instruction in
the table itself** (`live_items.tsv`, header: "CON-020 (label-sync pre-trap
window) is NOT here: it has its own target and probe from the earlier batch, and
this table must not fork them"). An item with a bespoke probe never gets a row.

**And the docs do not derive independently:** `docs/CONTINUATION.md:42` and
`docs/scripts/custody_sweep.md:260` quote the sweep's own `CUSTODY:` line
verbatim. There is one derivation, not three.

**The named next step is therefore WITHDRAWN, not deferred.** Joining
`live_items` into `complete` would be a regression: it would mark `CON-020` —
which holds a valid live pair recorded through its own target — `incomplete`,
exactly the §11.4.201(1) false-positive refusal. It would also extend the
evaluated population to non-done items. A GREEN without a probe row is not a
gap in `complete`; it is either a bespoke probe or a non-done item, and both are
now enumerated above. Nothing about `complete` is owed.

**What the sweep does not say, and could:** nothing in its output cross-reports
the three populations, so the cross-read that produced this addendum stays
available to the next reader. An accounting line (GREEN item count, the GREEN
ids not in `done_ready`, the probe-row count) would be a *report*, additive to
the `CUSTODY:` line and never an input to `complete`. Not done here; it is an
improvement, not a defect.

**The instrument error named below is real but the conclusion drawn from it was
wrong.** The wrong-column parse happened; the corrected parse still yields
`CON-020` as probe-row-less (measured: `green - probe` equals exactly the five
ids, `probe - green` is empty, positive control `CON-041` found, negative
control `CON-999` not found). The lesson stands and is now demonstrated twice in
one addendum: a null is not evidence until a control proves the instrument can
see, **and neither is an asymmetry the instrument never measured — the 24, the
22 and the 19 were never the same population, and "2 missing" was arithmetic on
a question nobody had asked the code.**

**Fifth instrument-aim error of the same session:** my first pass at this
comparison read `live_items.tsv` column 1 assuming a tab-delimited data table,
but the file begins with `#` comment headers and my parser silently took the
wrong column — producing a false list of "orphans". §11.4.201(7)(b) again: the
null was not evidence until a control proved the parser could see a known row.

---

## Addendum 2026-12-06 (2) — an agent broke the findings sweep and everything downstream trusted the wreckage

**What happened.** An agent rewrote the `danger_zone` detector in
`scripts/audit/zero_findings_sweep.sh`. The rewrite left the file in a state
where:
- `bash -n` passed (syntactically valid),
- the live sweep exited 2 with **0 findings** and a runtime error
  `line 1602: /home/milosvasic/Projects/constitution: Is a directory`, and
- after a partial restore, the sweep ran but its **own `--selftest` FAILED**:
  `negative_control expected 0 findings, got 9`.

Every number in this session — `CODE_TOTAL`, `gap`, `weak_spot`, `danger_zone`,
the ratchet, the release readout — is computed by that one script. A broken
sweep does not fail loudly; it reports a **smaller number**, which reads as
progress. A sweep returning 0 findings is the most dangerous possible output,
because it looks like success.

**Why nothing caught it.** The script ships a `--selftest` with golden-good,
golden-bad and a negative control. It is correct and it works. But **no seam ran
it**: not the pre-commit path, not the rules sweep, not the ratchet gate. A
selftest that only runs when a human remembers is the §11.4.205 "a hook nobody
wired" defect in its purest form — the check existed and was true, and it
protected nothing.

**The root cause, stated plainly:** the instrument that measures the project was
editable by the same process it measures, with no integrity gate on the edit.
That is the §11.4.240 producer=verifier collapse at the measurement layer: the
party changing the detector is the party whose numbers the detector reports.

**The fix direction (named, not claimed):** an agent editing
`zero_findings_sweep.sh` must not be able to land the change unless
`--selftest` passes, checked by a SEAM (pre-commit or the rules sweep), not by
discipline. Until that seam exists, the practical rule for this session is:
**after any change to the sweep, run `--selftest` before believing a single
number it prints.** I did not add the seam in this pass; it is tracked.

**The recovery, for the record:** `git show HEAD:scripts/audit/zero_findings_sweep.sh`
was verified sound (syntax 0, selftest 0) while the working tree was not. The
working tree was restored to HEAD and re-verified: syntax OK, selftest 0, live
run 0 with 1247 rows. The agent's fuller rewrite was preserved at `stash@{0}`
for review rather than discarded — it contains real insight (measured carrier
counts for the `rm` sites) even though its edit broke the detector.

---

## Addendum 2026-12-06 (3) — fifth instrument-aim error: I judged 533 gates against a file that was not there

While asking "are the 525 `OWED-GATE` deferrals real or placeholder?", I ran:

```
grep -q "$g" constitution/Constitution.md
```

and got **0 of 533**. I was one step from concluding the entire gate backlog was
fabricated placeholder rows.

The Constitution is at **`Constitution.md` at the repo root** — there is no
`constitution/Constitution.md` in this repository (that path is how CONSUMER
projects vendor it). `grep` on a non-existent file returns 1, so my loop counted
"not found" 533 times and printed a perfectly clean, perfectly wrong zero.

With the correct path: **522 of 533 names ARE in the Constitution.** The backlog
is real, distinct, anchored gates — not placeholders.

This is the fifth instance of one pattern in this session:

| # | Measured | Should have measured |
| --- | --- | --- |
| 1 | the text `set -u` | the file's role |
| 2 | the word `placeholder` | a real marker |
| 3 | the parent shell's CPU | the leaf PID |
| 4 | `bash file.py` | `python3 file.py` |
| 5 | `constitution/Constitution.md` | `Constitution.md` |

**The specific sub-lesson here is new and worth stating:** `grep` on a missing
file is indistinguishable from `grep` finding nothing. A search that cannot fail
loudly will always report a clean result. The control needle that would have
caught it is trivial — grep for a string I KNOW is in the Constitution, through
the same path, and require a hit. I did that for the gate names and not for the
file. §11.4.201(7)(b), again, and this time the missing control was one line.

---

## Addendum 2026-12-06 (4) — I made the exact error the triage had just described

The gate triage reported that **18 deferral rows are PARSE ARTEFACTS** — names
like `CM-AF-UI-DRIVEN` that are PREFIXES of real gates (`…-VIDEO-COVERAGE`).
Its point was that these artifacts shadow their legitimate siblings.

I then retired the artifact rows with:

```
grep -vFf /tmp/retire_names.txt gate_ledger_deferrals.tsv
```

`grep -F` is a fixed-string match but it is still a **SUBSTRING** match, and
`-v` removes any line CONTAINING the pattern. So retiring the prefix artifact
`CM-AF-UI-DRIVEN` also removed `CM-AF-UI-DRIVEN-VIDEO-COVERAGE`, and the same
for every other prefix pair. **32 rows disappeared where I intended 24**, and
the legitimate gates `CM-CODE-INDEX-BENCH`, `CM-CODE-REVIEW-GATE-BEFORE-BUILD`
and several others were silently deleted from the backlog.

I caught it because I checked the arithmetic (526 − 24 ≠ 494) instead of
accepting the number that came out. Restored from backup and redid it with
**exact field-1 equality**:

```
awk -F'\t' 'NR==FNR{skip[$1]=1; next} {if ($1 in skip) next; print}'
```

526 − 24 = 502, and every legitimate sibling verified present.

**What makes this the most instructive error of the session:** it is the SAME
class the triage had described ten minutes earlier, and I read the triage before
making it. Knowing a failure mode does not immunise you against it — only a
mechanical check does. The check that caught it was trivial: subtract and
compare. Retiring debt silently *reduces* a number, and a falling number is the
one nobody questions.

Rule: **never bulk-delete by pattern from a list of identifiers.** Identifiers
have prefixes of each other by construction. Match the whole field, and verify
the arithmetic of what you removed against what you intended to remove.
