# upstream_fork_transitions_check.py — the §11.4.305 rule table held to the canonical text

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T22:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why it exists](#why-it-exists)
- [The rule table](#the-rule-table)
- [The checks](#the-checks)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/upstream_fork_transitions_check.py` reads the rule table `scripts/gates/upstream_fork_transitions.tsv`
and the canonical §11.4.305 block in `Constitution.md`, keeps only the table rows whose quotation occurs in that block
("in force"), builds the fork-register state machine and the pin-level rules from those rows, and checks fixed
invariants over them: every state is reachable, every open state progresses, a RED re-run of any row refuses the
return, every clause (E) trigger escalates, every pin set has an expiry, an operator decision or a return rule.

## Why it exists

The round-1 review of the §11.4.305 structural re-scope (2026-12-08, finding F4) found that the path model used as
proof, `docs/qa/anchor_305_structural_2026-12-08/pinset_model.py`, was transcribed by hand: it diverged from the
text (the reviewer's model mutants RM1 to RM3 survived) and its "RED on the base" came from rules typed into the
model, not from the base text. This checker replaces it. Every table row quotes the canonical words it records, so
running the checker on an older text builds the model from what that text says, and the invariants, which are code
and not data, decide. `pinset_model.py` stays in its QA folder as the record of the earlier round; it is superseded
and no longer run.

## The rule table

`scripts/gates/upstream_fork_transitions.tsv`, six tab-separated fields per row: `id`, `kind`, `from`, `event`, `to`,
`text`. `kind` is one of `vocab`, `terminal`, `entry`, `row`, `return`, `red`, `green`, `escalate`, `decide`,
`carriage`, `integrity`, `justify`, `pin`, `prose`, `sentence`; `text` is the canonical quotation the row records, byte for byte.
A `prose` row records a sentence that names a lifecycle state but carries no transition, so that the coverage check
can tell "covered" from "forgotten". A `sentence` row quotes one whole sentence of the canonical block, with `from`
set to the key of the paragraph it belongs to (the clause letter, `heading`, or the paragraph's first word such as
`Terms`, `Honest`, `Propagation`; since the structural replacement of round 5, finding R5-5, a one-letter first
word is keyed `word-<letter>`, so a paragraph that starts with a word like `A` never takes a clause letter's key),
`to` set to `-` and `event` set to `modelled` when a rule row quotes inside that
sentence or `unmodelled` when none does. Since round 5 (finding R4-1) the sentence rows, read in file order, are an
ORDERED RECORD of the WHOLE block: one row per sentence, in order and with multiplicity (154 rows, 20 of them
`modelled`: S001 to S113 from round 4, SH01 to SH15 for the heading and the two preamble paragraphs, SP01 to SP26 for
the paragraphs after the Honest boundary). They were generated from the text and reviewed against it; a later text
change is recorded by editing the affected rows by hand, never by regenerating them blindly. The full format is in the file's header.

## The checks

| Check | What it requires |
| --- | --- |
| TEXT | every row's quotation occurs byte for byte in the canonical block |
| BOUND | a non-prose row's quotation runs to the end of its clause: it ends at `.`, `;` or `:`, or each occurrence is followed by one (then a space or a line end), a line end or the block end; a row that fails is not in force |
| CONSEQUENCE | a non-prose row whose `to` is not a list of states quotes the words of that consequence from a fixed vocabulary in the checker's code (for example `decide` needs "is escalated to a recorded operator decision"); a `to` with no vocabulary fails; a `justify` row quotes "is JUSTIFIED while"; a row that fails is not in force |
| TEXT-STATES | every state a transition row names is named, in backticks, in its own quotation |
| SENTENCES | the `sentence` rows, in table order, equal the sentences of the whole canonical block in order and with multiplicity, each under its paragraph's key: a sentence added, removed, changed, moved to another paragraph, reordered or duplicated anywhere in the block fails (the first 15 differences are printed) |
| SENTENCE-CLASS | a `sentence` row is `modelled` exactly when a rule row quotes inside it |
| ANCHORED | every row that is not a `sentence` row quotes words inside one sentence of the block |
| COVERAGE | every Terms and clause (A) to (I) sentence that names a state in backticks holds the quotation of some row |
| VOCAB | the states and terminal states are read from the quoted (F) sentence; "the other seven" matches |
| REACHABLE | every state is entered from an entry state |
| PROGRESS | every open state reaches `upstream-merged` by lifecycle rows alone |
| RED-ANY | a RED re-run of a row in any state refuses the return |
| RE-OPEN | a RED re-run of a carried terminal row that keeps no pin justified reopens it in an open state |
| GREEN | GREEN proceeds, except that an `operator-retained-fork` row asks for a release decision |
| ESCALATE | each clause (E) trigger escalates an open row to a decision; a fix made upstream differently goes to (D) |
| BRANCH | a stale, long-unreadable or gone contribution of a terminal row escalates its branch only |
| DECISIONS | decisions (1) to (4) exist, and (2) to (4) end in terminal states |
| CARRIED-OUT | carriage is computed from fix commits with revert exclusion; decisions (3) and (4) leave carriage and have an integrity rule |
| JUSTIFY | "justified" means exactly: holds an open row or an `operator-retained-fork` row |
| NO-SILENT | every pin set over the carriable states has an expiry, an operator decision, or is returned by a pin rule |

The sentence splitter that COVERAGE uses runs two control needles first; if either fails the checker is BLIND.

## Prerequisites

`python3` (standard library only), `Constitution.md` and the rule table.

## Usage examples

```bash
python3 scripts/gates/upstream_fork_transitions_check.py
python3 scripts/gates/upstream_fork_transitions_check.py --quiet
git show 45550003:Constitution.md > /path/to/old.md
python3 scripts/gates/upstream_fork_transitions_check.py --canon /path/to/old.md   # the model of an older text
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | PASS: every row quotes the canonical text and every invariant holds |
| `1` | FAIL: each failure printed with its check name |
| `2` | BLIND: unreadable input, no or two canonical blocks, a malformed table, or failed control needles |

## What a FAIL means, and the top three causes

1. `TEXT`: the canonical text changed and a row's quotation no longer occurs in it. Update the row to the new words,
   or delete it if the rule is gone, in the same change.
2. `COVERAGE`: a new or changed sentence names a lifecycle state and no row records it. Add a row (or a `prose` row
   when the sentence carries no transition).
3. An invariant such as `NO-SILENT` or `PROGRESS`: the rules in force leave a pin set or a state with no way forward.
   That is a defect of the text, not of the table: fix the canonical rule.

## Honest boundary

The checker proves that the table quotes the text, that each non-prose quotation runs from its trigger through its
consequence to the end of its clause (BOUND, CONSEQUENCE), and that the quoted rules satisfy the listed invariants.
So an edit that changes a quoted trigger or consequence, or adds a disjunct after a quoted clause, takes the row out of
force and an invariant then fails (the round-2 review's mutants MR2-1, MR2-2 and MR2-5 are killed this way). A change to
canonical text that no rule row quotes is seen since round 5 only as a change to the ordered sentence record
(SENTENCES fails until the sentence row is edited); its meaning is not modelled. The checker does not prove that a row
reads its quotation correctly: a row could attach a wrong `from` or `to` to correct words, which TEXT-STATES narrows
for lifecycle states only, so that stays review territory. BOUND checks where a quotation ends, not where it starts; the round-3 review
(finding R3-1) showed that a condition added before a quoted clause, or a new sentence beside it, passed (reviewer
mutants N1, N2b, N3, N4, N5, N6b, N8). Round 4 bound every sentence of the Terms-to-Honest-boundary scope whole, but
as a SET: the round-4 review (finding R4-1) showed that a sentence moved to another clause, a duplicated sentence, a
reordered clause and any sentence added before the Terms or after the Honest boundary passed (reviewer mutants RV1 to
RV4 and a reorder demonstration). Since round 5 SENTENCES compares the ORDERED, clause-keyed list of every sentence
of the whole block with the ordered sentence rows, so each of those edits fails. What remains review territory: a co-edit of the text AND the table (a new sentence recorded with a
new `unmodelled` row), and whether an `unmodelled` sentence really carries no rule (the class is a recorded judgement,
not a proof). Part of the RED on the text of
`45550003` comes from `prose` rows and from rows whose words that text did not yet hold, not from a broken invariant.
The invariants are the ones listed; a property not listed is not checked.

## Related scripts

- `scripts/gates/upstream_fork_transitions.tsv` — the rule table.
- `scripts/gates/upstream_fork_transitions_mutation_test.sh` — its paired §1.1 test
  ([guide](upstream_fork_transitions_mutation_test.md)).
- `scripts/gates/cm_covenant_114_305_propagation.sh` — the propagation gate of the anchor.

## Last verified

2026-12-09 (§11.4.305 structural replacement, round 1): exit 0 on the vehicle text, 215 table rows (61 rule and prose
rows, 154 sentence rows; SP09 and SP10 quote the new text); the paired test 65 passed, 0 failed, 1 skipped (T1, which needs commit `45550003`
and ran on an archive copy with no history), 0 blind (`docs/qa/anchor_305_structural_r1_2026-12-09/`).
2026-12-09 (fifth structural round): exit 0 on the vehicle text, 215 table rows (61 rule and prose rows, 154 sentence
rows); the paired test 63 passed, 0 failed, 0 skipped (`docs/qa/anchor_305_round5_2026-12-09/runs/`).
2026-12-09 (fourth structural round): exit 0 on the vehicle text, 174 table rows (61 rule and prose rows, 113
sentence rows); exit 1 with 135 failures on the text of `45550003` (129 of 174 rows in force); exit 1 with 15 failures
on the round-2 text of `48a65047` (6 TEXT, 6 SENTENCES, 3 ANCHORED: the sentences round 3 changed)
(`docs/qa/anchor_305_round4_2026-12-09/transitions_on_45550003_text.txt`, `transitions_on_48a65047_text.txt`).
2026-12-09 (third structural round): exit 0 on the vehicle text, 61 table rows; exit 1 with 67 failures on the text of
`45550003` (31 of 61 rows in force); exit 1 on the round-2 text of `48a65047` with 3 TEXT failures (the rows of the
round-3 text changes), every invariant holding there
(`docs/qa/anchor_305_round3_2026-12-09/red_transitions_45550003.txt`, `transitions_on_48a65047_text.txt`).
2026-12-08: exit 0 on the vehicle text, 59 table rows; exit 1 with 65 failures on the text of `45550003`
(`docs/qa/anchor_305_round2_2026-12-08/green_transitions_check.txt`, `red_transitions_45550003.txt`).
