# P6 — Release evidence records: the exact schema the FULL gate reads, what is populated, what is UNCONFIRMED

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-06 |
| Last modified | 2027-01-01T16:00:00Z (revision 4: `non_generated_changes` cited by function name, not line range); 2027-01-01T13:11:00Z |
| Status | active |

## Table of contents

- [1. The reader, quoted](#1-the-reader-quoted)
  - [Half 1 — `retest-latest.json` (§11.4.40)](#half-1-retest-latestjson-11440)
  - [Half 2 — `manual-qa-latest.confirmed` (§11.4.185)](#half-2-manual-qa-latestconfirmed-114185)
- [2. What was created](#2-what-was-created)
- [3. Populated vs UNCONFIRMED](#3-populated-vs-unconfirmed)
- [4. Gate verdict — before and after, plus a hazard proof](#4-gate-verdict-before-and-after-plus-a-hazard-proof)
- [5. Why the continued refusal is the CORRECT outcome](#5-why-the-continued-refusal-is-the-correct-outcome)
- [6. How to clear it (operator actions only)](#6-how-to-clear-it-operator-actions-only)
- [7. Anti-bluff statement](#7-anti-bluff-statement)

**Status summary.** `PARTIAL — records scaffolded, zero gate-decisive fields populated`.
`docs/qa/release-evidence/` now exists with a schema README and two `.TEMPLATE` records. The
production gate **still correctly refuses** the FULL label, because the two things it wants are a
multi-hour complete-suite retest and a human manual-QA confirmation — neither of which exists, and
neither of which this task may fabricate. The one record that stands between us and shipping
unverified code (§11.4.185) was deliberately left unwritten.

---

## 1. The reader, quoted

`scripts/release/release_all.sh`, function `require_full_release_evidence()` at line **367**, called
from phase 4 at line **1478** and only when `CLASS=release` **and** the run is not a dry run
(`release_all.sh:1477`: `if [ "$CLASS" = "release" ]; then`).

The two paths (`release_all.sh:332-334`):

```sh
RELEASE_EVIDENCE_DIR="$PROJECT_ROOT/docs/qa/release-evidence"
RETEST_EVIDENCE="$RELEASE_EVIDENCE_DIR/retest-latest.json"
QA_EVIDENCE="$RELEASE_EVIDENCE_DIR/manual-qa-latest.confirmed"
```

The commit parser, which fixes the field syntax (`evidence_commit`, `release_all.sh:353`):

```sh
sed -n "s/.*\"\?${key}\"[[:space:]]*[:=][[:space:]]*\"\?\([0-9a-f]\{7,40\}\)\"\?.*/\1/p" "$f" | head -1
```

so a `commit` key must be followed by `:` or `=` and a **bare hex sha of 7–40 chars**.

### Half 1 — `retest-latest.json` (§11.4.40)

Acceptance (`release_all.sh:370`):

```sh
if [ ! -f "$RETEST_EVIDENCE" ] || ! grep -q '"rc":0' "$RETEST_EVIDENCE" 2>/dev/null; then
```

The engine's own writer (`record_retest_pass`, `release_all.sh:359`) emits exactly:

```sh
printf '{"commit":"%s","rc":0,"at":"%s","suite":"run_full_suite.sh --include-heavy"}\n' \
    "$(head_commit)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"$RETEST_EVIDENCE"
```

Required fields, therefore: **`commit`** (hex, ancestor of HEAD), **`rc`** (literal `0`),
**`at`** (UTC ISO-8601), **`suite`**, plus `log` when written by `--record-retest-evidence`.
Validation on top: the commit must be an ancestor of HEAD (`git merge-base --is-ancestor`) and no
non-generated path may have changed since it (the function `non_generated_changes` in `release_all.sh`), where
generated means `GENERATED_PATH_RE` (`release_all.sh:437`):
`docs/`, `CHANGELOG.(md|html|pdf|docx)`, `README.(md|html|pdf)`, `VERSION`, `Stats.(md|html|pdf)`, `LICENSE`.

`--record-retest-evidence` additionally refuses a log that lacks a `RESULT:` line containing `PASS`,
lacks the `identity: head=` commit, ran at a different HEAD, or was taken with a dirty tree.

### Half 2 — `manual-qa-latest.confirmed` (§11.4.185)

Acceptance starts at `release_all.sh:389` (`if [ ! -f "$QA_EVIDENCE" ]; then`): the file must exist
**and** `evidence_commit` must find a `commit` ancestor of HEAD with the same
no-non-generated-change rule. The engine's own guidance to a human (`release_all.sh:426-429`) is a
flat `key: value` file:

```
reviewer: <id>
commit: <sha>
date: <iso-8601>
what: <build + flows tested>
```

Required fields: **`reviewer`**, **`commit`**, **`date`**, **`what`** — and the writer must be a
human. The source records this twice, verbatim: `release_all.sh:26` names the file as
*"(docs/qa/release-evidence/manual-qa-latest.confirmed, human-written)"*, and the gate's own refusal
text at `release_all.sh:425` reads *"A human records the manual-QA half (this engine must never write
it):"*.

---

## 2. What was created

| Path | Purpose | Read by the gate? |
| --- | --- | --- |
| [docs/qa/release-evidence/README.md](../../qa/release-evidence/README.md) | The schema, quoted from `release_all.sh`, for whoever fills the records | no |
| `docs/qa/release-evidence/retest-latest.json.TEMPLATE` | Every field of half 1, with the measured-fact block | **no** — `.TEMPLATE` suffix |
| `docs/qa/release-evidence/manual-qa-latest.confirmed.TEMPLATE` | Every field of half 2, plus the gate's post-conditions and instructions | **no** — `.TEMPLATE` suffix |

The gate tests the two **exact** filenames, so no template is ever opened. Beyond that, both
templates keep their `commit:` value un-parsable (`UNCONFIRMED`, not a hex sha) **on purpose** —
proven in §4 below, so a renamed template still cannot satisfy the gate.

Neither `retest-latest.json` nor `manual-qa-latest.confirmed` was created. That absence is the
deliverable, not an omission.

---

## 3. Populated vs UNCONFIRMED

Gate-decisive fields populated: **0 of 9** (5 in half 1, 4 in half 2). Every one of them is a claim
about work that has not happened.

| Record | Field | State | Why | Owes it |
| --- | --- | --- | --- | --- |
| retest | `rc` | `UNCONFIRMED` | no complete-suite run exists for this HEAD | conductor / operator (`--with-retest --yes`) |
| retest | `commit` | `UNCONFIRMED` | must be the HEAD the retest actually ran on | same |
| retest | `at` | `UNCONFIRMED` | timestamp of that run | same |
| retest | `log` | `UNCONFIRMED` | the PASS log behind the record | same |
| retest | `suite` | populated (constant) | `run_full_suite.sh --include-heavy` is the writer's literal; `scripts/run_full_suite.sh` verified present and executable | — |
| manual-QA | `reviewer` | `UNCONFIRMED` | a person has not been named | operator / QA team |
| manual-QA | `commit` | `UNCONFIRMED` | the sha a human actually tested | operator / QA team |
| manual-QA | `date` | `UNCONFIRMED` | when that confirmation happened | operator / QA team |
| manual-QA | `what` | `UNCONFIRMED` | the build identity and flows exercised end-to-end | operator / QA team |

Measured facts that *were* available and are recorded in the templates' `_facts_measured_at_template_creation`
block (8 of them, all first-hand at 2026-12-06T09:45:24Z):

| Fact | Measured value |
| --- | --- |
| HEAD | `8a34f1e38a9b1e47d08c6daa08e49dbcfbe1a800` |
| branch | `main` |
| worktree | clean (0 modified) |
| latest tag | `helixconstitution-v73.8` |
| v74 tags present | none (`git tag -l '*v74*'` empty) |
| tag count in family | 28 |
| suite manifest | `scripts/run_full_suite.sh --verify-manifest` → `RESULT: MANIFEST-OK`, `total=1266`, rc=0 |
| full-suite PASS log on this HEAD | **ABSENT.** The only such log in the tree is `docs/qa/retest-partial-2026-12-04/run.log`: truncated (47 lines, no `RESULT:` line) and its `identity: head=0d4a01e0201c` is **not** this HEAD |
| `docs/qa/release-evidence/` in `.gitignore` | not ignored — the templates are committable (§11.4.215) |

The manifest check is a real gate I ran, not a substitute for the retest: it proves the suite
*manifest* verifies, not that the suite *passes*.

---

## 4. Gate verdict — before and after, plus a hazard proof

The gate was executed as the **real function text**, extracted verbatim from
`release_all.sh:91-93` (its `die`/`say`/`log`) and `release_all.sh:332-433` (the whole evidence
block) into a read-only harness and invoked with `PROJECT_ROOT` set. Nothing was re-implemented, and
no release action (tag, commit, push) was taken — the harness stops at the gate.

**Run 1 — baseline, before creating anything**

```
§11.4.40 retest evidence ABSENT
  expected docs/qa/release-evidence/retest-latest.json (written by --with-retest on success)
§11.4.185 manual-QA confirmation ABSENT
  expected docs/qa/release-evidence/manual-qa-latest.confirmed (written by a HUMAN, never by this engine)
release: FULL release refused: §11.4.40/§11.4.185 evidence absent or stale
```

**Run 2 — after creating the directory and both templates**

```
§11.4.40 retest evidence ABSENT
§11.4.185 manual-QA confirmation ABSENT
release: FULL release refused: §11.4.40/§11.4.185 evidence absent or stale
```

Unchanged, exactly as it must be: the templates are not evidence.

**Run 3 — hazard proof: what if somebody renames the templates into the gate's exact filenames?**
Both were copied to a scratch directory under the real names and the same real gate code was pointed
at them:

```
§11.4.40 retest evidence ABSENT          (the template has no "rc":0)
§11.4.185 manual-QA record names commit '<none>', which is not an ancestor of HEAD
release: REFUSING the FULL ("release") label.
```

So a renamed template fails **both** halves — the `.TEMPLATE` suffix is not the only thing
protecting us, and a shortcut cannot buy a FULL label.

---

## 5. Why the continued refusal is the CORRECT outcome

The gate is not blocking on a missing file that paperwork could supply. It is blocking on two
absent *acts*:

* **§11.4.40** — a complete retest (`run_full_suite.sh --include-heavy`) has never run against
  `8a34f1e3`. It is a multi-hour op and, per §11.4.89, belongs to the conductor rather than a
  subagent. There is no artefact to distil, and `--record-retest-evidence` would refuse a
  partial log (measured: `docs/qa/retest-partial-2026-12-04/run.log` has no `RESULT:` line and a
  different HEAD), which is the guard working correctly.
* **§11.4.185** — no human has confirmed a build of this tree end-to-end. That is an operator act.
  Writing it would be the single most damaging bluff available in this repository: it is precisely
  the record that turns "tests pass" into "we shipped" (§11.4.290 — the v73.5–v73.8 FULL labels
  shipped while their §11.4.40 retest was still Queued; this gate is the remediation for exactly
  that history).

The honest label available today is `--prerelease` (PROVISIONAL), which is what the gate's own
refusal text recommends as option 2.

---

## 6. How to clear it (operator actions only)

1. **Retest half** — `bash scripts/release/release_all.sh --with-retest --yes`, which runs the full
   suite and writes `retest-latest.json` itself on PASS. If the suite ran outside the engine, feed
   the finished log to `--record-retest-evidence <log>`; it refuses anything that is not a real PASS
   on the current clean HEAD.
2. **Manual-QA half** — a human fills `manual-qa-latest.confirmed.TEMPLATE` with a real reviewer,
   the tested sha, the UTC time and the flows exercised, then renames it. Not an agent task.
3. Re-run the gate: both halves must pass, and any later change to a non-generated path voids them
   by design.

---

## 7. Anti-bluff statement

* No manual-QA confirmation was written, and none will be by any agent.
* No `retest-latest.json` with `"rc":0` was written: no run backs it.
* No number, timestamp or sha in the templates was invented — every populated value is a first-hand
  measurement listed in §3, and every value that could not be measured is the literal `UNCONFIRMED`
  with its reason.
* The gate verdicts in §4 are the gate's own stdout, produced by its own code.

**Side effect, disclosed.** While this task wrote the records, the documentation tooling hook regenerated some
stale export twins whose Markdown sources already contain the content (measured at the end of the task:
`README.html` +11 lines — the already committed "Mission records" paragraph; `README.pdf`, `Constitution.pdf`,
`CLAUDE.pdf` binary-only sub-KB deltas from re-rendering). **No `.md` source was edited by this task**, and no
export content was authored by it. The one source edit outside the two deliverables is a single index row in
`docs/mission/README.md`, added so this record and the evidence README are reachable from the top README and
`doc_reachability_report.py --check` stays at `ORPHANS 0` (§11.4.212).
