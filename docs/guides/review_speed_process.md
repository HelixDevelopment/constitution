# Review Speed Process Guide — faster reviews and delivery, hard surfaces unchanged

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-24 |
| Last modified | 2026-12-28T22:30:00Z |
| Status | active |
| Status summary | Task-oriented guide for the review and delivery rules of §11.4.276(J): what each rule says, how to follow it, what is decided, what is only a design note, what is owed. |
| Authority | Constitution §11.4.276(J) (amendment of 2026-12-24) — the canonical text wins where this guide and the constitution disagree. |
| Scope | Universal (§11.4.17) — used by reference from every project that vendors the constitution; numbers are consumer DATA (§11.4.35). |
| Issues | none |
| Issues summary | — |
| Fixed | initial creation |
| Fixed summary | — |
| Continuation | — |

## Table of contents

- [Why these rules](#why-these-rules)
- [What does not change](#what-does-not-change)
- [Decided rules (operator decisions 2026-12-24)](#decided-rules-operator-decisions-2026-12-24)
- [Twins at the tag](#twins-at-the-tag)
- [Process rules](#process-rules)
- [Design notes only](#design-notes-only)
- [Owed work items](#owed-work-items)
- [Checklist for an author](#checklist-for-an-author)
- [Honest limits](#honest-limits)

## Why these rules

A read-only analysis of this repository on 2026-12-24 (window: pull requests 64 to 83, 112 review reports) found:

- About 85 percent of code-review rounds after protocol v2 ended NO-GO. Most were, by a keyword heuristic (UNCONFIRMED), critical or important source-defects rather than trivia, so the rules below cannot remove them.
- About 59 percent of the calendar time between rounds was spent in waits longer than 8 hours; known candidate causes are quota kills, overnight and landing holds, but the cause per gap is UNCONFIRMED. The median round itself took about 2.3 hours.
- Two oversized pull requests carried about two thirds of the inserted lines of the window and the longest spans.
- Restarts with a fresh budget did not reduce the number of blockers per round (3.31 before, 3.28 after, UNCONFIRMED heuristic).

All figures are from script-parsed free text (about plus or minus 15 percent) and are marked UNCONFIRMED in the analysis. The combined estimate is 2 to 2.5 times faster, not 10 times (UNCONFIRMED). No source found a literal 10 times for a whole pipeline.

## What does not change

Data safety, security, host safety, gate verdicts, the proof of the batch, §11.4.239 critical-invariant surfaces, the §11.4.134 bar for everything that is not a (J.1) follow-up, the §11.4.209 review substrate, §11.4.262 machine evidence, every release seam (§11.4.40, §11.4.185, §11.4.236), the force-push ban and fast-forward-only landing. These are the surfaces of §11.4.276(H.9).

## Decided rules (operator decisions 2026-12-24)

### Test-safety-net findings become follow-ups (P3, §11.4.276(J.1))

In round 2 or later, a finding of severity `important` is a tracked follow-up, not a blocker, when all of these hold:

1. Its layer is `test-instrumentation` (a surviving mutant, a missing guard, a weak assertion).
2. It concerns only the test safety net: no shipped behaviour is wrong.
3. It is on none of: data safety, security, host safety, gate verdicts, proof of the batch (or another (H.9) surface).
4. It is not a regression introduced by the fix diff.

Then record it with an item id, a named owner and a deadline and give the verdict `GO-with-follow-ups`. Never call it a clean GO. The follow-up has its own loop to a clean GO and still counts at the release seam.

What it does not cover: an `important` finding whose layer is `source-defect` or `process-doc` still blocks. A test gap that would let a gate pass falsely is a `source-defect` (§11.4.235(D)) and blocks.

### Hard stop after 3 rounds (P4, §11.4.276(J.2))

If round 3 ends without GO or `GO-with-follow-ups`, the item stops. There is no automatic fresh budget (this reverses the 2026-12-18 default).

1. Land the slices that hold their own GO (per-slice verdicts, §11.4.235(D); landing per §11.4.288 and §11.4.297).
2. Move the rest of the scope into a new, strictly smaller item. Record `split_from` the stopped item. Start it with a design-note review (no code). It inherits the consumed round count (a split does not reset it); a further budget needs a recorded operator decision. This is the conductor's conservative reading, open for operator confirmation.
3. A slice on an (H.9) surface lands only with its own clean GO.
4. A second cap, a second replacement, or up to 5 rounds for a critical item need a recorded operator decision naming the item.

## Twins at the tag

Speed plan WP-S5. HTML and PDF twins of Markdown documents are a release product, not a per-PR product.

- The shared switch `formats_export` (`config/formats_export.conf`, shipped `false`) decides whether anything renders or is demanded. With it off, `CM-README-EXPORT-SYNC` returns SKIP (exit 3) citing the switch; it no longer fails a pull request for a README twin that is older than `README.md`. With the switch on (`DOCS_EXPORT=1` for one run, or `enabled=1` in `docs/context/doc_export.policy`) a stale or absent twin is still a FAIL. A switch that cannot be read is BLIND (exit 2), never a guess.
- `scripts/release/release_all.sh` turns the switch on for its own two export steps only (`DOCS_EXPORT=1` on the governance-twins and html + pdf steps), so the tag renders what the pull requests did not. Nothing persistent changes.
- Reviewers do not ask an author to re-render twins in a pull request.
- Tracked twins are neither deleted nor untracked (operator decision D6; removal is a §11.4.122 question). **Between tags the tracked twins are therefore stale by design**; the structural `twins` row of `config/generated_artifacts.tsv` still flags a twin that moved without its Markdown or exporter.
- Not done here: a release-time assertion that every twin equals a fresh render, and ignoring twins in version control. Both need an operator decision.

## Process rules

| Rule | What to do |
| --- | --- |
| P1 round 0 | Run the pre-review check (trailers: `Roadmap-Item:` directly above `Co-Authored-By:`, blank line before; revision headers; counts; README reachability; changelog row). Put the class inventory (`CLASS`, `MEMBERS`, `CLOSED`, control-needled) and the author-run mutant survivors in the brief. Do not dispatch a review while it fails. |
| P2 one exhaustive round | Round 1 enumerates everything against the fixed rubric. Reviewer mutants are patch files; the fixer kills all before round 2; round 2 replays the same files and hunts no new ones. Delta rounds go to the same reviewer instance where it can be continued; otherwise a fresh reviewer gets `findings.json` and the mutant files. Independence and the §11.4.209 substrate are unchanged. |
| P5 split pull requests | Pilot target (consumer DATA, not operator-mandated) of at most 15 files and 1000 inserted lines per pull request; a review slice stays at about 400 changed lines (§11.4.276(H.1)); generated and fixture files in their own pull request. A target, not a gate: state in the body why a larger one cannot be split. |
| P6 landing | Land at once when the exact head has its GO, self-review and reviewer read-back (§11.4.297(C)). Do not batch landings behind a hold without a recorded decision. |
| P9 dispatch | Bind through the alias orchestrator and rebind before a known limit (§11.4.196); commit work in progress to the vehicle branch at an interval; dispatch the next review automatically when the fix commit lands; log dispatch and verdict timestamps per round. |

## Design notes only

- **Fragment files (P6).** Per-item fragments for the full-suite manifest, changelog, sweep and deferral rows, concatenated by a generator with a check mode, would reduce serial landing on shared files (`config/full_suite_manifest.tsv` changed in 9 of 17 merges). They change what the manifest gate reads, so they are an own reviewed item and are not implemented.
- **Sweep verdict cache (P7).** One verdict set per main commit. Key: sha256 of gate script, declared input tree hashes, tool versions, allow-listed environment, mutant-set id. Any mismatch or undeclared input is BLIND, never a hit. A golden-bad needle runs every time, a sampled forced re-run is recorded, records are tamper-evident (§11.4.268). The §11.4.40 retest is excluded: reusing its unit verdicts needs a separate operator decision.

## Owed work items

Placeholders, to be filed (not yet in `docs/Issues.md`); none is shipped and no gate name is minted by this change (§11.4.227(A)):

| Item | Content |
| --- | --- |
| `CON-PENDING-SPEED-PRECHECK-SEAM` | The round-0 script and the dispatch-seam refusal (P1). |
| `CON-PENDING-SPEED-FRAGMENT-FILES` | The fragment generator and its check mode (P6). |
| `CON-PENDING-SPEED-VERDICT-CACHE` | The sweep verdict cache (P7). |
| `CON-PENDING-SPEED-QUOTA-DISPATCH` | Quota-aware dispatch wiring and round timestamps (P9). |
| `CON-PENDING-SPEED-J12-GATES` | Checks that a (J.1) follow-up carries id, owner and deadline and a stopped item carries `split_from`; the contracts of `CM-REVIEW-ROUND-BUDGET` and `CM-REVIEW-FOLLOW-UPS-REGISTERED` are read to include them. |

## Checklist for an author

- [ ] Round 0 check passes; class inventory and mutant survivors are in the brief.
- [ ] Scope manifest names every (H.9) surface the item touches.
- [ ] The pull request is within the size target or says why not.
- [ ] After a verdict `GO-with-follow-ups`: every follow-up has id, owner, deadline.
- [ ] After round 3 without GO: land GO'd slices, open the smaller item with `split_from`.

## Honest limits

- The analysis window is pull requests 64 to 83 only; later ones were not measured.
- Time between reports includes author time and nights; per-gap causes are UNCONFIRMED.
- The rules are PILOT rules (§11.4.276(H.8)); their value is judged on the per-round log, not assumed.
- This guide describes rules; it does not prove any item correct.
