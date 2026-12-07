# CON-653 scoping — git-env unscrubbed members

**Revision:** 1
**Last modified:** 2026-12-07T00:00:00Z

Scoping wave T009. CON-653 is **not** closed by this wave: it stays open as the
parent bug (no seam runs the census, so the count can grow). This document
records the re-measurement, the categorisation of the remainder, the one safe
subset that was resolved, and what is owed.

## 1. Re-measurement — 328 is stale

`git_env_class_census.py` was re-run on this checkout before any edit.

| Run | members | hermetic | exempt | unscrubbed | exit |
| --- | --- | --- | --- | --- | --- |
| before (this wave) | 1161 | 639 | 193 | **329** | 1 |
| after (this wave)  | 1161 | 639 | 198 | **324** | 1 |
| observed later, same day (see §8) | 1161 | 743 | 198 | **220** | 1 |

The figure recorded on the item (328) is **not** accurate: the re-measure is
**329**, a drift of +1 since the item was written. The universe and the hermetic
count are unchanged between the first two runs above, so the wave's delta is
exactly attributable to the exemption rows added. The third row is a later
concurrent wave and is not part of this wave's delta — see §8.

## 2. Why the remainder is not a bulk scrub

A blind scrub of all 329 would be wrong, not merely large. Two cases prove it:

- A **sourced library** (`scripts/lib/*.sh`) is read into the caller's shell. A
  top-level scrub there clears the **caller's** `GIT_DIR` as a side effect —
  the opposite of the intent. The census's own closed reason set carries
  `sourced-library` for exactly this case.
- A **read-only gate that must inspect the caller's repository** is the
  census's `subject-follows-caller` case. Scrubbing it makes it inspect the
  wrong tree, which silently breaks the gate rather than hardening it.

So the remainder is resolved per class, with per-file judgement, not in bulk.

## 3. Categorisation of the 324 remaining

Mutually exclusive, sums to 324. Measured from the census `--tsv` detail field.

| Class | Count | What resolves it |
| --- | --- | --- |
| text-mention-no-write | 209 | a `no-git-execution` exemption row, **after a reviewed per-file reading** — no git write was detected, only the word `git` in comments/messages |
| real-git-writer | 94 | per-file judgement: a file-level scrub for a self-contained entry script that builds its own temp repo; NOT a scrub for a read-only gate inspecting the caller's repo |
| scrub-list-mismatch | 6 | mechanical: align the existing scrub list verbatim with `CL_GIT_SCRUB_VARS` |
| python-scrub-ineffective | 4 | mechanical: move the scrub to the canonical top-level `_ge_os.environ.pop` form |
| ts-no-canonical-form | 3 | blocked on the instrument: TypeScript has **no** canonical scrub form defined, so no member edit can resolve it |
| inherits-unscrubbed-lib | 3 | give the sourced library it inherits a scrubbing wrapper |
| wrapper-does-not-scrub | 2 | fix the file's own wrapper (`pr_git`, `g`) so it clears the list |
| other | 3 | re-read individually |

Concentration by top directory: `scripts/gates` 104, `scripts/custody` 53,
`scripts/issue_sync` 24, `scripts/testing` 11, `scripts/pr` 10, `tests/pr` 9,
`tests/release` 7, `scripts/codegraph` 7, `tests/testing` 6, `tests/update` 5,
`tests/lib` 4, `tests/extensions` 4, then a long tail.

## 4. The safe subset that was resolved — `scripts/lib/`, 5 of 6 files

Chosen because it is the smallest coherent class (one directory) whose members
could each be verified by reading the file, and because resolving it required
**no** behaviour change: every row below is a data row in
`config/git_env_class_exemptions.tsv`.

| File | Reason | Why it is truthful |
| --- | --- | --- |
| `scripts/lib/agent_wiring_verdict.sh` | `sourced-library` | sourced into `scripts/update.sh`; git is read-only (`rev-parse --is-inside-work-tree`, `cat-file -e HEAD:<path>`) |
| `scripts/lib/constitution_rule_audits.sh` | `sourced-library` | sourced (its own header documents the form); git is read-only (`ls-files`), with a `find` fallback |
| `scripts/lib/doc_class_set.sh` | `no-git-execution` | the word git appears only in the header comment "No python, no git, no network." |
| `scripts/lib/helix_work_dir.sh` | `no-git-execution` | git appears only in a comment and in the path literal `$d/.git` tested with `[ -e ]` |
| `scripts/lib/wizard_ui.sh` | `no-git-execution` | git appears only in comments ("never touches git", "fetching from github") |

**Census confirms exactly this drop:** 329 → 324, i.e. −5, matching the five
rows; `exempt` 193 → 198; `members` and `hermetic` unchanged; **0 stale rows**.
A row that covers no member, or a row for a file that already scrubs, is a FAIL,
and the census reported neither.

## 5. The one file that could not be resolved, and why

`scripts/lib/storage_budget.sh` remains UNSCRUBBED. It **never runs git**:
`.git` is detected with `[ -d ]`, `[ -f ]` and `find -name .git`, and the words
"git worktree" occur only inside a human diagnostic **message string**.

The census's write detector reads that message as a write, and therefore refuses
**both** `no-git-execution` ("row no-git-execution, but a git write is detected")
**and** `sourced-library` ("row sourced-library, but no file-level scrub; git
write: …"). Both refusals are the same detector false positive.

Rewording the product message to dodge the detector was **rejected**: that fixes
the symptom, not the cause, and it degrades a user-facing diagnostic to satisfy
an instrument (§11.4.6). The correct fix is detector precision — a diagnostic
string is text, not an execution — which belongs with the census precision
follow-ups (CON-403..CON-410 / CON-450 / CON-493 / CON-592 family), not with a
member edit. The row was therefore **not** left in the exemption file: an
ineffective row would read as resolved while resolving nothing.

## 6. What is owed

Filed as **CON-676** (Task, Queued, Medium) in `docs/workable_items.db` and
rendered into `docs/Issues.md`. CON-653 itself stays open.

Suggested order for the remainder, largest-and-safest first: the 209
text-mention class (each needs a reviewed reading before its row), then the 6
list-mismatch and 4 python-scrub mechanical batches, then the 94 real-git-writer
files with per-file judgement, then the 3 TypeScript members once a canonical
form exists in the instrument.

## 7. Honest boundary (§11.4.6)
This wave resolved 5 of 329 members; it did **not** move the census to exit 0
and does not claim to. The `324` figure is a point measurement of this checkout
at this revision. The categorisation is derived from the census's own detail
field, so a classification error in the instrument is inherited here; the
209/94 split rests on the write detector, whose imprecision is demonstrated
concretely by `scripts/lib/storage_budget.sh` in §5.

## Reproduction

```sh
python3 scripts/validation/git_env_class_census.py --tsv   # exit 1, unscrubbed=324
```

## 8. The tree moved during this wave (2026-12-07, same day)

The remainder is being worked in parallel. A later re-measure on the same
checkout, after this wave's work was committed, returned
`members=1161 hermetic=743 exempt=198 unscrubbed=220`: `hermetic` rose by
exactly **104**, which is precisely the `scripts/gates` class count recorded in
§3 (104). That class therefore received real file-level scrubs from a
concurrent worker, not exemption rows.

Consequences, stated plainly:

- The `329 → 324` figures in §1 are this wave's own measurement and remain
  accurate for this wave's delta (−5, the five `scripts/lib` rows).
- They are **no longer the current state of the tree**. The current figure at
  the time of writing is **220**.
- The categorisation in §3 was measured at 324. Its largest class
  (`scripts/gates`, 104) is now resolved, so that table is a snapshot of the
  remainder *at this wave's end*, not a live inventory.
- The per-class reasoning in §2 and §5 is unaffected: it is about *how* each
  class must be resolved, which did not change.

Anyone picking up CON-676 should re-run the census first and re-derive the
per-class counts rather than trusting §3's numbers; the reproduction command in
the Reproduction section below does that.
