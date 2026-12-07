# Queue T005 — CON-574 and CON-624: both verdicts, and whether the §11.4.301 collision is real

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T17:33:58Z |
| Status | active |

Two queued tracker items were read from `docs/workable_items.db`, their premises measured against
`main`, and resolved as far as an agent may resolve them. **Neither premise is a live defect on
`main`.** CON-624's anchor-collision premise is false — the collision was resolved by renumbering
before either pull request landed — and the act the item owed was performed, not deferred. CON-574's
premise is true and its remainder is genuinely the operator's (credential rotation, plus one
acceptance criterion left UNCONFIRMED by the item itself).

The first pass of this queue task was refused for declaring both items `Operator-blocked` without
exhausting the §11.4.21 self-resolution paths. This revision is the retry: **CON-624 is closed as a
completed result**, and CON-574 keeps `Operator-blocked` only with a measured, per-path exhaustion
audit in its body. Section "Attempt 2" records exactly what the refusal changed.

## Verdicts

| Item | Premise | Verdict | Why | Remaining owner |
| --- | --- | --- | --- | --- |
| CON-624 | "anchor 11.4.301 is claimed twice" | **FIXED** — premise false, owed act performed; item `Completed (→ Fixed.md)` | §11.4.301 heads exactly one mandate (the two tied rules landed as §11.4.302 and §11.4.303); pull requests 48 and 49 are CLOSED as superseded and 50 was already MERGED | operator, as a formality: ratify the close (§11.4.66), or `gh pr reopen 48\|49` — nothing else is owed |
| CON-574 | secrets in 27 other own-org repositories, report only | **REAL, operator-only** — `Operator-blocked` with the full four-part audit in the item body | rotating a live credential is the operator's act (§11.4.10); the per-file report copy's LOCATION is left UNCONFIRMED by the item's own acceptance criteria (§11.4.66) | operator: rotate per repository, or accept the aggregate as final, or order the re-scan, or waive the per-file leg — any ONE, each with an observable signal |

## CON-624 — the §11.4.301 collision is NOT real

The item's finding, verbatim: "pull requests 48 and 49 both add section 11.4.301 … whichever lands
second must be renumbered."

That was true of the two open branches. It is false of the canonical corpus. Measured:

```text
$ grep -n "11\.4\.301" Constitution.md
13409:### §11.4.301 — Cost-tier default-deny: a pay-as-you-go provider alias defaults to its CHEAP model tier …
13435:**Canonical authority:** … §11.4.301.
13437:**Propagation gate `CM-COVENANT-114-301-PROPAGATION`** (literal `11.4.301` as a block-start …
13509:**Numbering note (§11.4.54, §11.4.227).** The relayed decision named this anchor §11.4.299 …
$ grep -c "11\.4\.301" Constitution.md
4
```

Four textual occurrences, **one block-start heading**. The other three are the anchor's own
authority line, its own propagation-gate contract, and the numbering note in §11.4.303 that records
the renumbering.

The block-start count is the measurement that decides a collision, not the occurrence count.
Measured across every declared governance carrier by the corpus's own instrument:

```text
$ bash scripts/gates/cm_anchor_block_integrity.sh
✅ PASS  C2/C3 Constitution.md present with 272 block-start(s)
✅ PASS  C4 Constitution.md: every anchor id is a block-start at most once (no DUPLICATION / number collision)
✅ PASS  C4 AGENTS.md / CLAUDE.md / QWEN.md / GEMINI.md: … no DUPLICATION / number collision
✅ CM-ANCHOR-BLOCK-INTEGRITY: PASS — every declared governance carrier defines each anchor at most once, needle-certified
```

Its control needle (C0) proves the extractor counts blocks, keeps sub-anchors distinct, and ignores
mid-body citations, so the PASS is a measurement and not a blind instrument.

**Where the two tied rules actually are.** Each heads exactly one mandate, in every carrier:

| anchor | mandate | carriers |
| --- | --- | --- |
| §11.4.301 | cost-tier default-deny (2026-12-05) | `Constitution.md`, `AGENTS.md`, `CLAUDE.md`, `QWEN.md`, `GEMINI.md`, `progressive/rules/11.4.301.md` |
| §11.4.302 | every spotted issue is fixed (2026-12-01) — pull request 48's rule | idem, `progressive/rules/11.4.302.md` |
| §11.4.303 | sensitive data in a private nested submodule (2026-11-30) — pull request 49's rule | idem, `progressive/rules/11.4.303.md` |

The renumbering is recorded in the corpus itself, in §11.4.303's own numbering note: "the relayed
decision named this anchor §11.4.299 … By the time it could land, `main` had itself used §11.4.301
(2026-12-05, cost-tier default-deny) and §11.4.302 (2026-12-01, every spotted issue is fixed); an
anchor number is never reused, so the rule lands at the next free number §11.4.303." That is
§11.4.54 never-reuse obeyed, not violated.

**What was still true at the first pass, and what is now closed.** At the first pass, pull requests 48
and 49 remained OPEN on the GitHub remote and their branch contents still claimed §11.4.301 (both are
now CLOSED — see "Attempt 2"):

```text
$ gh pr view 48 --json state,mergeable,headRefName   → OPEN, CONFLICTING, task/R20-669-11-4-301-fix-every-spotted-issue
$ gh pr view 49 --json state,mergeable,headRefName   → OPEN, CONFLICTING, task/SENSITIVE-DATA-PRIVATE-SUBMODULE-2026-11-30-private-nested-submodule
$ gh pr view 50 --json state,mergeable,headRefName   → MERGED, UNKNOWN,  task/RELEASE-GATE-HOSTED-STATIC-2026-12-01
```

Both are `CONFLICTING`, not mergeable — the item's state line ("all three open and mergeable on
2026-12-03") is stale on both counts. Their substance already landed on `main` through the direct
path, under §11.4.302 and §11.4.303. Merging either as-is would overwrite `progressive/rules/11.4.301.md`
(the cost-tier anchor) with a different anchor — which is the real collision risk that remains, and it
is a reason to close the branches, not to renumber anything on `main`. Pull request 50 is already
MERGED, so the item's third leg ("operator decision to merge or close 50") is satisfied.

**Nothing was renumbered by this session.** No anchor number, in any carrier, was changed.

## CON-574 — real, and entirely the operator's

The item is honest about its own shape: it is a **report**, and the operator rotates. Three checks
were run on the parts an agent can measure.

**(1) No secret value reached the tracker or the database.** Control-needled:

```text
$ printf 'ghp_<40 chars>\n-----BEGIN RSA PRIVATE KEY-----\n' > /tmp/needle.txt
$ grep -cE "ghp_[A-Za-z0-9]{20,}|github_pat_|sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----" /tmp/needle.txt
2                                    ← positive control: the instrument sees
$ echo "notacredentialZZZZ" | grep -cE "ghp_[A-Za-z0-9]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----"
0                                    ← negative control
$ grep -cE "<same alternation + eyJ…>" /tmp/con574_section.txt   → 0   (22-line CON-574 section of Issues.md)
$ grep -cE "<same alternation>" /tmp/con574_db.txt               → 0   (246-byte DB row)
```

Both real results are zeros from an instrument that was shown to return 2 for a present value and 0
for a fabricated one. The item's own rule ("no value is ever written to the tracker, logs or
commits") holds.

**(2) No scan artefact is tracked in the repository.**

```text
$ git ls-files | grep -iE "real_by_path|SKIPPED\.tsv|CONTROLS\.tsv"
docs/qa/engine_idgrammar_2026_11_17/class_red_d3fa_controls.tsv
```

One hit, and it is an unrelated id-grammar fixture (a similarly-named `*_controls.tsv` from a
different investigation), not this scan's `CONTROLS.tsv`.

**(3) The per-file report is LOST, and that is the one acceptance criterion that can no longer be
met by an agent.** The item requires "a copy of the per-file report … before the scan files are
lost", and warned that they live in a session scratchpad. Control-needled search:

```text
$ find /tmp/ctrlnest -name "real_by_path.txt" | wc -l                          → 1   (positive control)
$ find /tmp /var/tmp -maxdepth 6 \( -name real_by_path.txt -o -name SKIPPED.tsv -o -name CONTROLS.tsv \) \
    -not -path "/tmp/ctrlnest/*" | wc -l                                       → 0
$ find /home/milosvasic -maxdepth 5 -name "real_by_path.txt" -not -path "/tmp/ctrlnest2/*" | head -5
                                                                               → (nothing)
```

The finder was proven to find a planted file in both runs. The per-file paths are therefore gone
from this host. The **aggregate** report survives in full — 1082 unique (repository, kind, path)
rows, 2216 hits, per-repository hit/row counts, the kind histogram, and the two repositories skipped
as over 3 GB — because it was written into the item itself. Only the file-level detail is lost, and
recovering it requires re-running the scan across the 27 repositories, which is an operator decision
on cost, not an agent's call.

## Operator actions owed (exact, §11.4.21)

**CON-624 — one formality, nothing else**
1. Ratify the close in a recorded operator decision (§11.4.66) naming pull requests 48 and 49. The
   close itself is done: both are CLOSED as superseded (their rules are on `main` as §11.4.302 and
   §11.4.303, both branches were `CONFLICTING` and would have overwritten
   `progressive/rules/11.4.301.md`). **Observable signal:** a decision record naming the two numbers.
   If the operator prefers them open, `gh pr reopen 48 --repo HelixDevelopment/constitution` (and the
   same for 49) restores either exactly — the branches were never deleted.
2. Nothing else. Pull request **50** is MERGED.

**CON-574**
1. Rotate, per repository, the credentials found in the 27 repositories, starting with
   `vasic-digital/sftp` (991 of the 1000 `jwt` rows live there). Record the rotation per repository.
   Whether any row is a live credential or a test fixture is UNKNOWN — the report never classified it.
2. Decide whether the file-level report is worth re-deriving: say whether to re-run the scan
   (cost: one clone-and-scan pass over 26 repositories, two skipped as over 3 GB) or to accept the
   aggregate report as final. §11.4.66.

## A second defect found here and fixed only where CON-574 reaches it

`docs/operator_decisions/2026-11-12_relayed_decisions.md` maps its decisions to item ids that are no
longer the items holding those decisions. It was written 2026-11-12 and forecast ids
`CON-331`…`CON-334`; those numbers were taken by unrelated items created 2026-11-15
(`CON-331` Jev CHANGELOG, `CON-332` CMA_JEV_LIVE default, `CON-333` fix227 `SendEnv *`,
`CON-334` git identity guard), so the real items landed later as `CON-573`, `CON-574` and `CON-575`
on 2026-11-17.

| decision | record says | actual item | status |
| --- | --- | --- | --- |
| 3 — apply the security scripts after GO | CON-332 | CON-573 | **reported, not fixed here** — belongs to CON-573 |
| 4 — export `CMA_JEV_PREFER` until the failover fix lands | CON-334 | CON-575 | **reported, not fixed here** — belongs to CON-575 |
| 7 — secrets: report only, operator rotates | CON-333 | CON-574 | **corrected in this session** — CON-574 names this row |

Only decision 7's row was corrected, because CON-574 is the item in scope and its own body cites
decision 7. The other two are left for their own items rather than widened into this one. The
correction adds the resolved ids beside the forecast ones; it does not rewrite the decision text.

## Attempt 2 (2026-12-07, retry) — what the refusal changed, and the measurements behind it

**Why the first pass was refused.** Both items were left `Operator-blocked`. CON-624's own body said
"the consumer ledger lists the acceptance of pull request 48 under the operator's id as an act agents
may not do" and the first pass repeated it as *closing another account's pull requests*. Measured
today, that sentence is false in its load-bearing part:

```text
$ gh auth status
  ✓ Logged in to github.com account milos85vasic (GITHUB_TOKEN)
$ gh pr view 48 --json author -q .author.login   → milos85vasic
$ gh pr view 49 --json author -q .author.login   → milos85vasic
```

The authenticated account IS the author of both pull requests, and §11.4.297's merge-gate rules
address merging, not closing. So §11.4.21(a) ("CLI/API access already available") was not exhausted,
and the close was performed:

```text
$ gh pr close 48 --repo HelixDevelopment/constitution --comment "…superseded by main; rule is on main as §11.4.302…"
✓ Closed pull request HelixDevelopment/constitution#48
$ gh pr close 49 --repo HelixDevelopment/constitution --comment "…superseded by main; rule is on main as §11.4.303…"
✓ Closed pull request HelixDevelopment/constitution#49
$ gh pr view 48/49/50 --json state   → CLOSED / CLOSED / MERGED
$ gh api repos/HelixDevelopment/constitution/branches/task/R20-669-…        → branch present
$ gh api repos/HelixDevelopment/constitution/branches/task/SENSITIVE-DATA-… → branch present
```

No-loss check before closing: every file path either branch touches was tested for existence on
`main` — 29 distinct paths across the two, **0 missing** — and each branch is `CONFLICTING`, with its
own `progressive/rules/11.4.301.md` carrying a DIFFERENT anchor. Closing (not deleting) is exactly
reversible: `gh pr reopen <n>` restores the pull request and the branch was never touched (§11.4.288,
§9.2).

**The anchor-collision claim, re-measured from scratch.** Not by occurrence count but by block-start
count, with a control needle on the same instrument:

```text
$ bash scripts/gates/cm_anchor_block_integrity.sh      → PASS (C0 needle-certified; 272 blocks in
                                                          Constitution.md, 110 in each of AGENTS/CLAUDE/
                                                          QWEN/GEMINI; "every anchor id is a block-start
                                                          at most once")
$ grep -cE '^(###|\*\*) *§?11\.4\.301[^0-9]' Constitution.md AGENTS.md CLAUDE.md → 1 / 1 / 1
$ grep -cE '^(###|\*\*) *§?11\.4\.302[^0-9]' …  (positive control)              → 1 / 1 / 1
$ grep -cE '^(###|\*\*) *§?11\.4\.999[^0-9]' …  (fabricated negative control)  → 0
$ grep -nE '^#+ *§?11\.4\.30[0-9]' Constitution.md → 300, 301, 302, 304, 303 — five DISTINCT numbers,
                                                       each exactly once
```

**No anchor-number collision exists on `main`. This is not a §11.4.54 never-reuse violation** — the
reuse was refused at landing time and recorded in §11.4.303's own numbering note: the rule was named
§11.4.299, then §11.4.301, and landed as §11.4.303 because `main` had already taken §11.4.301
(cost-tier default-deny, 2026-12-05) and §11.4.302 (every spotted issue is fixed, 2026-12-01).
Nothing was renumbered by this task, silently or otherwise.

One honest observation, reported and NOT acted on: `304` is a block-start before `303` in
`Constitution.md` (line 13469 before 13505). That is ordering, not reuse — two distinct anchors, no
gate covers the order, and renumbering anything here would be a §11.4.54 violation of a different
kind. It is reported, not fixed.

**CON-574: the audit was strengthened, and one claim of the first pass was too strong.** The first
pass wrote that the per-file report "can only be re-derived by an operator-authorised re-scan". The
second half is true, the first is not — re-derivation is agent-FEASIBLE with in-repo tooling, which
was measured rather than assumed:

```text
# how many of the 27 reported repositories are on this host?
$ for r in <the 27>; do [ -d ~/Projects/$r ] && …; done   → 1 of 27 (only catalogizer)
# does the in-repo scanner actually emit per-file paths today?
$ python3 scripts/credscan/credscan.py scan --root /home/milosvasic/Projects/catalogizer --json
  → exit 0; 473 files with findings; 4551 findings
  → its own controls: positive_seen=true, negative_clean=true, file_path_seen=true
```

So the per-file report CAN be produced by an agent — for the 26 repositories that are not on this
host it costs 26 clones, which is the cost-and-scope decision the item itself reserves to the
operator (§11.4.66). The report-loss claim was re-measured with a control needle on this host:

```text
$ find /tmp /var/tmp -maxdepth 6 -name real_by_path.txt | wc -l        → 1  (planted positive control)
$ find /tmp /var/tmp /home/milosvasic -maxdepth 6 \( -name real_by_path.txt -o -name SKIPPED.tsv \
      -o -name CONTROLS.tsv \) -not -path "/tmp/ctl_needle/*" | wc -l  → 0  (the report is gone)
```

**Tracker state written by this retry.** `docs/Issues.md` and `docs/Fixed.md` are regenerated from the
single source of truth (`workable-items sync md-to-db` then `db-to-md`, byte-identical round trip):
CON-624 moved Issues → Fixed as `Completed (→ Fixed.md)` with this document as its evidence and its
title corrected to state the measured outcome (the old title asserted the false collision), and
CON-574's `**Operator-Block-Details:**` line was rewritten with the four sub-facts and the per-path
exhaustion audit. `workable-items validate` → OK (640 items); `workable-items diff` → DB and Markdown
in sync; `cm_item_operator_blocked_details.sh` → PASS (5 Operator-blocked items, all four-subfact).

## Not done here, and why (§11.4.6)

The `docs/Issues_Summary.md` rows, the HTML/PDF siblings and the README doc-links were **not**
regenerated, on the §11.4.293 scope rule (this task's scope is the two items and this one document):

```text
$ ls -la --time-style=+%Y-%m-%dT%H:%M docs/Issues.md docs/Issues.html docs/Issues.pdf \
      docs/Fixed.md docs/Fixed.html docs/Fixed.pdf
… 18:32 docs/Issues.md      … 18:23 docs/Issues.html   … 18:23 docs/Issues.pdf
… 18:31 docs/Fixed.md       … 18:23 docs/Fixed.html    … 18:23 docs/Fixed.pdf
```

That is a §11.4.60 (composite docs-sync) gap **created by this retry**: the HTML/PDF siblings were
last regenerated by another session at 18:23 and the markdown moved under them at 18:31/18:32. It is
left to the doc-sync owner rather than fixed here because the same command regenerates
`Issues_Summary`, `Fixed_Summary`, the README doc-links and every Status pair across the whole
corpus — a concurrent session was manifestly editing that chain while this task ran (siblings
regenerated at 18:23, and two hook files plus `scripts/issue_sync/tests/*` were reformatted by an
automatic run mid-task), so running it here would land another owner's state under this change.

The `docs/workable_items.db` divergence the first pass reported (9 differences on untouched items) is
**gone**: measured today, `workable-items diff --db docs/workable_items.db --issues docs/Issues.md
--fixed docs/Fixed.md` → "DB and Markdown are in sync (compared 640 Markdown item(s) against 640 DB
item(s))", so regeneration was safe and changed nothing outside these two items (the regenerated
`Issues.md`/`Fixed.md` were byte-compared before being written). The summary + export regeneration
belongs to the doc-sync owner: `scripts/testing/sync_issues_docs.sh --skip-formats` then stage 3.
Also left alone deliberately: this session did NOT touch `scripts/workable-items/secret_canon.py`,
`scripts/hooks/guard-destructive-paths.py`, `scripts/hooks/test_guard_bypasses.py`,
`scripts/gates/wiring_sweep_result.tsv`, `docs/findings/evidence/guard_stdin_device_bypass_2026-12-07.json`
or `docs/mission/v77/wave_queue.tsv`, all of which changed in the working tree while it ran — foreign
state, not this task's (§11.4.293).

## Honest boundary (§11.4.6)

Measured: the anchor-block count in all five governance carriers plus the progressive rule registry;
the state and mergeability of the three pull requests; the absence of secret values from the tracker
and the database; the absence of the scan artefacts; the absence of the per-file report on this host;
the decision-record id drift.

NOT measured or NOT claimed: whether any of the 1082 reported findings is a live credential (the
report never classified them, and this session did not scan the 27 repositories); whether the
per-file report exists on another host or in an operator archive (only `/tmp`, `/var/tmp` and
`/home/milosvasic` to depth 6 were searched); whether the credential scan this session ran on the one
local repository uses the SAME rule set as the original 2026-11-12 scan (it is the in-repo
`scripts/credscan` rules, so its 473 files / 4551 findings are evidence that the TOOL PATH works, not
a re-derivation of the original 1082 rows); whether the GitHub branches behind 48 and 49 can be
reopened if the platform later restricts it (only the one-line `gh pr reopen` path is recorded); and
whether the same id drift affects rows of the decision record outside decisions 3, 4 and 7, which
were not enumerated.
