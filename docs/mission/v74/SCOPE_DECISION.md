# v74 Scope Decision — the bar for the tag

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T15:06:10Z |
| Status | PROPOSED — awaiting operator approval |
| Decision owner | operator (§11.4.66) |

## Table of contents

- [1. What this document decides — and what it does not](#1-what-this-document-decides--and-what-it-does-not)
- [2. Measured baseline](#2-measured-baseline)
- [3. The inclusion rules](#3-the-inclusion-rules)
- [4. The result: three numbers, one bar](#4-the-result-three-numbers-one-bar)
- [5. The v74 tag bar — 34 items](#5-the-v74-tag-bar--34-items)
- [6. Deferred to v75 — 502 items, by class with a recorded decision each](#6-deferred-to-v75--502-items-by-class-with-a-recorded-decision-each)
- [7. This is the bar for the tag](#7-this-is-the-bar-for-the-tag)
- [8. What shipping v74 at this scope would mean](#8-what-shipping-v74-at-this-scope-would-mean)
- [9. Evidence, reproduction, and honest boundaries](#9-evidence-reproduction-and-honest-boundaries)

## 1. What this document decides — and what it does not

A release gate of **536 open workable items** is not a bar; it is the whole backlog.
Nothing can be said to "pass" it, and nothing can be said to be waiting on it, because
no finite tag cycle clears 536 items across 216 low-severity Tasks, 114 instrumentation
follow-ups and 19 unbuilt capabilities.

This document computes a **release-relevant subset from the tracker itself**, states the
rule behind every inclusion and every exclusion, and proposes the count the v74 tag
should be gated on.

It does **not** close, edit, re-status or re-type a single item. Deferred items stay
open, tracked, and in the backlog exactly as they are. The only artefacts produced are
this decision document, its companion TSV, and the read-only script that derives both.

The one thing it does decide, if the operator approves it, is **what "v74 is out" is
allowed to mean**.

## 2. Measured baseline

Measured read-only from `docs/workable_items.db` (sha256 `d3a233e8b4d49e39…`,
3,051,520 bytes, mtime 2026-12-07T14:57:34+01:00) at commit `4c3113a3`:

| Measure | Value |
| --- | --- |
| Open items (`current_location='Issues'`) | **536** |
| Closed items (`current_location='Fixed'`) | 103 |
| Open by status | Queued 481 · In progress 35 · Ready for testing 16 · Reopened 2 · Operator-blocked 2 |
| Open by type | Task 386 · Bug 131 · Feature 19 |
| Open by severity (case-normalised) | high 40 · critical 1 · medium 147 · low 344 · unset 5 |
| `Reopened` events in the entire history | **2** (`CON-255`, `CON-257`, one each) |
| Items with `reopens_count > 1` | **0** |
| `closure_date` populated on any of the 103 Fixed rows | **0** |

Two of those rows are load-bearing and both are bad news:

- **Two reopen events across 616 items is not a quality result.** §11.4.214 records this
  exact shape: a recurrence that re-enters as a NEW id never increments the original's
  counter, and ~15 items mapping to ~9 root causes is the measured pattern. The reopen
  counter is an **undercount**, so rule R3 below is a floor, not a census.
- **`closure_date` is NULL on all 103 fixed items**, so the tracker cannot substantiate
  a burn-down rate at all. The "11 closures then net 0 across two waves" figure in the
  task brief is operator-supplied and is **not machine-verified from this database**;
  it is treated below as a stated premise, not as evidence.

## 3. The inclusion rules

Four rules. Each is mechanical, re-runnable, and cites the anchor that makes it a rule
rather than a preference. The implementation is `docs/mission/v74/v74_scope_decide.py`;
the per-item result is `docs/mission/v74/v74_scope.tsv`.

### R1 — unfixed defect with a user-visible or gate-blocking effect

`Type='Bug'` **and** (severity ∈ {medium, high, critical, unset} **or** the title names a
failing gate/test/build/release/install/setup surface).

*Why:* this project's product IS its gates. A `Bug` in a gate, a scanner, a wrapper or a
runner is user-visible in the only sense the product has (§11.4/§11.4.1: the end user of
this repository is every consuming project). An unset severity is included rather than
assumed harmless (§11.4.201(4), conservative-safe default on an unresolvable signal).

**Count: 82.**

### R2 — names a gate, test, build, release, install or setup surface failing

The title names one of {gate, test, suite, build, release, install, setup, bootstrap,
runner, hook, wrapper, preflight, precheck, verify, verifier, guard, full-suite, retest,
census, scan, scanner, classifier, oracle, ratchet, baseline, check, unit, integration}
**and** asserts a failure or absence (fail, broken, crash, refuses, silent, hangs,
missing, skips, does not, never, loses, drops, wrong, false, false PASS, RED, survives,
unpinned, unregistered, ignored, forged, exit 0, exit 2, leak, stale, drift, not PASS,
has no, without a, unbuilt, not wired, is absent) — **and** carries no
instrumentation/process-doc marker (`FU-n`, mutant, nit, process-doc, wording, typo,
cross-reference, under-claim/over-claim) already owned by §11.4.235(D), **and** is not
already in R1/R4.

*Why:* this is the operator's rule verbatim, and it catches the Task-typed items that
R1 cannot reach — the ones where a surface is declared working and is not.

**Count: 61.**

### R3 — a fix that did not hold

`Status='Reopened'` **or** `reopens_count > 1`.

*Why:* §11.4.189 ranks the most-reopened work for the deepest scrutiny and §11.4.226
records that every fix whose done-claim was preceded by a real on-target RED→GREEN held,
while source-green-only closures bounced. An item that already failed once is the
highest-information item in the tracker.

**Count: 2** (both also R1). Items with `reopens_count > 1`: **0 — a measured zero, not
an omission.** Per §11.4.214 that zero is itself suspect and is reported as such.

### R4 — recorded high impact on the governance or release machinery

`Type='Task'` **and** severity ∈ {high, critical}.

*Why:* the author already recorded a human judgement that this item is high impact. A
scope rule that silently drops 16 high-severity items because they were typed `Task`
rather than `Bug` would be taste dressed as a rule. `Feature` is deliberately excluded —
§11.4.16 defines a Feature as capability **not previously offered**, so a release gate
does not owe it; that exclusion is recorded in §6.

**Count: 16.**

## 4. The result: three numbers, one bar

| Set | Definition | N | Deferred |
| --- | --- | --- | --- |
| **N_FLOOR** | R1 ∪ R2 ∪ R3 ∪ R4 — the faithful application of all four rules | **159** | 377 |
| **N_BAR** | R1 ∪ R3 ∪ R4 — every defect, every failed fix, every high-impact Task; drops R2's 61 instrumentation/surface nits | **98** | 438 |
| **N_TAG** | severity ∈ {high, critical} (non-Feature, excluding one recorded re-scope) ∪ Reopened ∪ three named medium-severity tag-falsifiers | **34** | **502** |

All three were computed, not chosen. The recommendation is **N_TAG = 34**, for three
reasons that are themselves measured:

1. **N_FLOOR = 159 is not a release gate, it is the backlog.** 159 items including 61
   instrumentation nits would gate a tag on §11.4.235(D) `test-instrumentation` and
   `process-doc` findings — which §11.4.276(G) explicitly forbids: a minor-class finding
   is a tracked follow-up for the next iteration, never a build gate. Gating v74 on
   nit-clearing is the §11.4.276 round-inflation failure moved from one item to a release.
2. **N_BAR = 98 is the right *priority order* but the wrong *tag*.** 63 of those 98 are
   medium/low-severity items that do not assert that main's own gate suite, the §11.4.40
   retest, or the release machinery is RED or unproducible. They are the v75 committed
   backlog — and they should be worked in this order — but shipping does not become false
   because a medium-severity census nit is open, whereas it does become false while a
   secret scanner has a false PASS.
3. **N_TAG = 34 is the set whose un-fixed state makes the tag's own sentence untrue.**
   Every member is either (a) a defect in a gate, scanner or runner that the tag will
   cite as green, (b) a broken release/tag/publish path, (c) a mandatory-anchor mechanism
   the tag will cite as present, or (d) a fix that already failed to hold.

### The three named medium-severity tag-falsifiers

R1's severity floor is medium, but three medium items falsify the tag directly and are
promoted into the bar by name, with their quoted reason:

| id | Why it is in the bar at medium severity |
| --- | --- |
| `CON-642` | "No 11.4.40 retest evidence exists for the current tree while v73.4-v73.6 shipped PROVISIONAL on a non-green retest" — the tag's own precondition. |
| `CON-654` | "cm_oracle_strategy_named_and_independent.sh is permanently RED: 221 files are above the committed ratchet baseline at HEAD" — main is not green. |
| `CON-517` | "tag_and_release.sh --dry-run skips the gh/glab auth check, the GitHub repository-id de-dup and the gitea token check" — the release tool can report success without credentials. |

### The one exclusion inside the high-severity set

`CON-640` ("Documentation debt re-scoped from measurement (v77): 753 of 2127 tracked .sh
lack a docs/scripts companion guide…") is `Task/high` and would otherwise be in the bar.
It is excluded because **its own title records the deferral decision** — re-scoped to
v77. §11.4.6: the record decides, not this document. It is the only item in the tracker
whose title carries such a re-scope, and it is reported as `DEFER-RECORDED-RESCOPE` in
the TSV rather than silently filtered.

## 5. The v74 tag bar — 34 items

Full id list (sorted). Rule column: R1 defect · R3 failed fix · R4 recorded high impact ·
`named` = promoted medium tag-falsifier. The one-line reason is the item's own title,
truncated; the TSV carries the full text.

| id | Type | Sev | Rule | Reason (item's own title) |
| --- | --- | --- | --- | --- |
| CON-158 | Bug | high | R1 | `meta_test_verification.sh` renamed a submodule and `sed -i` edited the tracked gate in place; its mutation 2 was a syntax error |
| CON-255 | Bug | medium | R1+R3 | `fc_timer_run` keeps a caller's ignored INT/QUIT only for the `SIGINT` trap spelling |
| CON-257 | Bug | medium | R1+R3 | `review_record` suites that skip proof legs print `NOTE SKIPPED` and exit 0, read as PASS |
| CON-402 | Bug | high | R1 | Ambient git variables redirect a write into a foreign repository |
| CON-423 | Bug | high | R1 | `history_secret_scan.sh` exact-match pass deadlocks on a repository with a few thousand blobs |
| CON-425 | Bug | high | R1 | A `refs/replace` entry hides a secret blob from the exact-match pass and from gitleaks |
| CON-450 | Bug | high | R1 | git-env scrub preamble breaks the fastcycle path-operation census; `test_fc_safepath_v4r12..v4r15` FAIL on main |
| CON-453 | Bug | high | R1 | git attributes and textconv hide secrets from `gitleaks detect` |
| CON-479 | Bug | high | R1 | `forge.sh` GitVerse leg: release-ensure ends `UNVERIFIED-COMMIT` (exit 5) for every annotated tag |
| CON-485 | Task | high | R4 | GitVerse release write path is LIVE-UNPROVEN and the release list answers 404 |
| CON-498 | Task | high | R4 | Author-only reviewer list under §11.4.297(D)(2): amend the anchor or add a second account? |
| CON-517 | Bug | medium | named | `tag_and_release.sh --dry-run` skips every auth and de-dup check |
| CON-519 | Task | high | R4 | Sync-all-upstreams vehicle (round 11, NO-GO) has no tracker item on main |
| CON-521 | Task | high | R4 | v73.4 rehearsal-fix vehicle (round 7) is unregistered |
| CON-539 | Bug | high | R1 | `'! grep -v … \| grep -q .'` under `pipefail` false-passes on SIGPIPE, so `--hostname` checks pass intermittently |
| CON-541 | Task | high | R4 | Regular recursive fetch and pull of all upstreams and submodules is not wired into init/setup/bootstrap |
| CON-574 | Task | high | R4 | Secrets found in other own-org repositories: report only; the operator rotates |
| CON-585 | Bug | high | R1 | Secret scanners skip a tag that points straight at a blob or tree |
| CON-586 | Bug | high | R1 | `gitleaks_run_scan.sh`: forced log options give a false PASS |
| CON-590 | Bug | high | R1 | `secret_canon.hits()` misses credential keys with an unlisted tail word |
| CON-591 | Bug | high | R1 | Secret readers miss an unquoted `IDENTIFIED BY` value, heredoc values and leet/rot13 key names |
| CON-600 | Task | high | R4 | Consumer Constitution change requests: tracked backlog document and one item per open request |
| CON-622 | Task | high | R4 | `dispatch_stamp.sh` refuses a dispatch without `class=`, so the tier policy does not apply |
| CON-624 | Task | high | R4 | Open PRs 48/49/50: anchor 11.4.301 is claimed twice; operator acceptance owed |
| CON-641 | Task | high | R4 | SLSA Build Level 2 is not met: no hosted build platform, no signed provenance, no SBOM |
| CON-642 | Bug | medium | named | No §11.4.40 retest evidence exists for the current tree |
| CON-645 | Task | high | R4 | The §11.4.210 operator-request auto-capture hook is not wired |
| CON-653 | Bug | high | R1 | git-env census does not PASS on main: 171 tracked code files are UNSCRUBBED |
| CON-654 | Bug | medium | named | `cm_oracle_strategy_named_and_independent.sh` is permanently RED: 221 files above the ratchet baseline |
| CON-665 | Task | high | R4 | No instrument classifies a gate's paired mutation test as condition-class or artefact-class |
| CON-667 | Task | high | R4 | No seam requires a printed count to carry its provenance; 9 of 11 README rows were false |
| CON-668 | Task | high | R4 | Two of the 15 §11.4.27 test types stay PARTIAL |
| CON-669 | Task | high | R4 | The §11.4.40 full retest cannot be produced: `run_full_suite.sh` REFUSES with exit 12 |
| CON-674 | Bug | critical | R1 | Destructive-path guard: class H does not fire on the 2026-10-23 incident shape when the delete uses `${HOME:?}` |

**Composition:** 19 Bug (13 high · 1 critical · 5 medium) + 15 Task (all high).
**4 of the 34 need an operator act before the fix can land** — `CON-498` (a recorded
decision between two options), `CON-574` (secret rotation), `CON-624` (operator
acceptance of a duplicate anchor claim), `CON-645` (consent to edit the operator's
settings.json, §11.4.287). The remaining **30 carry no operator dependency visible in
the title** and are agent-fixable.

## 6. Deferred to v75 — 502 items, by class with a recorded decision each

Nothing here is dropped. Every item keeps its id, its status and its place in the
tracker; §11.4.197 (a started requirement never evaporates) and §11.4.261(D) (closed **or**
tracked) are satisfied by the item remaining open and tracked. Deferral means one thing
only: **it is not a precondition of the v74 tag.**

| Class | N | What it is | Recorded decision and why it is not a v74 blocker |
| --- | --- | --- | --- |
| `DEFER-V75-BACKLOG` | 63 | In N_BAR (98), below the tag bar: medium/low severity, does not assert main's gates, the retest or the release machinery is RED/unproducible | **Committed as the first work of v75, in this priority order.** Deferred from the tag because a medium-severity census or read-back nit does not falsify the tag's claim, and §11.4.276(G) makes it a tracked follow-up rather than a gate. This is the largest single class and is where v75 starts. |
| `DEFER-V75-SURFACE-NIT` | 60 | In N_FLOOR only (R2): names a failing gate/test/build surface but is an instrumentation or process-doc nit | **Deferred as minor-class under §11.4.235(D)/§11.4.276(G).** Measured examples that justify the class: `CON-561` "BSD and macOS `date` refuse every value (**fails safe**)"; the GitLab pre-release `F1/F2/F3/F5/F6` print-and-read-back nits over already-working code. Each is a real improvement, none makes the tag false. |
| `DEFER-V75-TASK` | 198 | `Task` at low or medium severity naming no failing gate/test/build/release/install/setup surface | **Deferred as ordinary roadmap work.** These are the day-to-day Tasks of a governance repo. A release gate that waited on 198 of them would never be cut; §11.4.260's cutting-edge posture is a standing obligation, not a tag precondition for every Task. |
| `DEFER-V75-INSTRUMENTATION` | 114 | Title carries an `FU-n`, mutant-adoption, nit, or process-doc marker | **Deferred as test-instrumentation / process-doc per §11.4.235(D).** These are follow-ups of already-closed parents (measured pattern: `CON-049`…`CON-058` are `CON-043`/`CON-1217` follow-ups). §11.4.276(G) states the rule directly: a minor-class finding is a tracked follow-up for the next iteration and does not gate a build — so it cannot gate a tag. |
| `DEFER-V75-LOW-DEFECT` | 47 | `Bug` at low severity naming no failing surface | **Deferred, not closed, with the severity as the recorded reason.** These are cosmetic or narrow-blast-radius defects. Deferring them is an explicit operator-visible decision, taken here, that a low-severity defect may ship behind a tracked item — §11.4.290's PROVISIONAL-DONE labelling is the honest mechanism for exactly this. **This is the class most likely to be contested and it should be: it is the only class where a known defect ships.** |
| `DEFER-V75-NEW-CAPABILITY` | 19 | `Type='Feature'` | **Deferred as capability, not defect (§11.4.16).** Includes the six Constitution commands (`/deblock`, `/solo`, `/continue`, `/check_progress`, `/create_command`, `/report_issue`), the concurrency-cap engine, the heartbeat and endless-loop detection. A release gate does not owe new capability. **Caveat recorded:** `CON-663` and `CON-664` are Features where a *documented* flag refuses with `rc 2` "not implemented yet" — that is a §11.4.266 claim-vs-reality exposure in the doc surface, and the v74 doc work must not newly advertise them. |
| `DEFER-RECORDED-RESCOPE` | 1 | `CON-640`, high-severity docs debt | **Deferred by its own recorded decision** — its title already re-scopes it to v77 ("Documentation debt re-scoped from measurement (v77)"). This document does not re-take that decision (§11.4.6). |
| **Total deferred** | **502** | | |

## 7. This is the bar for the tag

> **The bar for the v74 tag is the 34 items in §5. Not 536, not 159, not 98.**
>
> v74 may be tagged when, and only when, all 34 are closed with captured evidence at the
> §11.4.226 class floor for their defect layer, **and** the release seam of §11.4.298 /
> §11.4.40 / §11.4.236 passes on the tag candidate's own fingerprint.
>
> Every one of the other 502 items is deferred to v75 under the recorded decision in §6
> and stays open, tracked, and visible in `Issues.md` and the §11.4.259 badge row until
> it closes.

### Release-class consequence (this is not free)

Under §11.4.290(G) a release may ship while contained scopes have `O > 0` **only** in a
release class the project declares provisional-eligible — by default dev and pre-release.
A **production-class** release requires every contained scope at `production-ready`
(§11.4.230(F)(3)), which from a 536-item backlog is not reachable.

So approving N_TAG = 34 means the v74 tag is, honestly, a **provisional-eligible
(pre-release) tag**, and its changelog must list the deferred classes from §6 as open
debt with their ids, per §11.4.290(G). If the operator wants a **production-class** v74
tag, the bar is N_BAR = 98 — and the honest statement is that v74 then slips by the
63 `DEFER-V75-BACKLOG` items, at whatever rate those close.

### If 34 is still too large

It may be, and the reason would not be item count. Two of the 34 — `CON-642` and
`CON-669` — are the §11.4.40 retest itself: `run_full_suite.sh` **REFUSES with exit 12
(REFUSED-RECENT-WORK)** because no fresh §11.4.46 artefact covers the tree. Until that
one refusal is cleared, **no tag of any class is possible regardless of how many of the
other 535 items close.** That makes `CON-669` the true critical path, and any plan that
starts elsewhere is optimising the wrong number.

The smaller bar, if one is required, is therefore not "some of the 34" but a strict
prefix of it: **clear `CON-669` → `CON-642` → `CON-654` → `CON-653` (main's own gates
green and the retest producible), then the 9 secret-scanner items, then the destructive
guard `CON-674`, then the release/tag machinery.** That is a re-ordering of the same 34,
not a smaller scope, and it is the ordering this document recommends for the work itself.

## 8. What shipping v74 at this scope would mean

Shipping v74 with a 34-item bar would mean the Constitution's own machinery is
trustworthy for the first time in this release line: its secret scanners have no known
false PASS and no known blind spot, its destructive-path guard fires on the incident that
destroyed an operator's home directory, its main branch passes its own gate suite, the
§11.4.40 full retest can actually be produced and is green, the release tool cannot report
a successful cut without credentials, every upstream is fetched and every tag is verified
against the provider, and no fix that already failed is still shipped as fixed. It would
**not** mean the backlog is clear: 502 items would ship open and labelled, including 47
low-severity defects and 19 unbuilt capabilities, and a pre-release-class tag with that
debt listed in its changelog is an honest artefact rather than a green one. The value of
the decision is not the number 34; it is that for the first time "v74 is out" would be a
sentence that can be checked and would survive being checked.

## 9. Evidence, reproduction, and honest boundaries

**Reproduce every number in this document:**

```bash
python3 docs/mission/v74/v74_scope_decide.py
```

Read-only (`sqlite3` open with `mode=ro`); it writes only
`docs/mission/v74/v74_scope.tsv` and prints the class counts. The TSV carries all 536
open items with `rule`, `faithful`, `bar`, `tag_bar`, `defer_class`, `defer_reason` and
the full title, so any exclusion can be audited item by item.

**The R2 instrument was control-needled (§11.4.273), and the first pass was wrong.**
The initial subject pattern used `\b…\b` word boundaries, which refuse at an underscore.
Two known-positive needles — `gitleaks_run_scan.sh … false PASS` and
`cm_oracle_strategy_named_and_independent.sh … permanently RED` — returned **no match**,
and the first pass therefore under-counted R1 by 7 (75 instead of 82) and R2 by 18.
The pattern was widened to `(?<![A-Za-z])…(?![A-Za-z])`, plural forms and absence
phrasings were added, and the final instrument passes **9/9 positive and 6/6 negative**
control needles. The numbers in this document are the post-needle numbers. This is
recorded because a census that informed a release decision without a control needle is
exactly the §11.4.273 failure, and it happened here first.

**Honest boundaries (§11.4.6):**

- **The keyword rules are a heuristic, not a semantic classifier.** R2 will miss a
  failing surface phrased in a way no needle covered, and R1's severity floor trusts the
  recorded severity. Both directions of error are visible in the TSV, which is why the
  full 536-row classification ships with this document instead of only the 34.
- **The reopen signal is a measured undercount** (§11.4.214), so R3 is a floor: an item
  that bounced under a new id is invisible to it. `reopens_count > 1` returning **0** is
  not evidence that no item is fragile.
- **The burn-down premise is unverified.** "11 closures then net 0 across two waves" is
  operator-supplied; `closure_date` is NULL on all 103 Fixed rows, so this database
  cannot confirm or refute it. Nothing in this document's arithmetic depends on it, but
  §7's "at whatever rate those close" inherits that uncertainty.
- **Deferring a defect is a decision with a cost, not a formality.** The
  `DEFER-V75-LOW-DEFECT` class (47 items) is the one where a known defect ships. That is
  permitted only because each stays tracked (§11.4.261(D)) and because the release class
  is pre-release (§11.4.290(G)) — not because a low-severity defect is harmless.
- **This decision closes nothing and is not the approval.** It is `Status: PROPOSED`.
  Approving it, amending N, or choosing the production-class bar of 98 are all operator
  decisions (§11.4.66), and the document is written to make each of them a single choice
  rather than a re-derivation.
