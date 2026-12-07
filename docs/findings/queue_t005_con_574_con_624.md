# Queue T005 — CON-574 and CON-624: both verdicts, and whether the §11.4.301 collision is real

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T17:09:02Z |
| Status | active |

Two queued tracker items were read from `docs/workable_items.db`, their premises measured against
`main` at `0a4c2a2a0aa6`, and resolved as far as an agent may resolve them. **Neither premise is a
live defect on `main`.** CON-624's anchor-collision premise is false — the collision was resolved by
renumbering before either pull request landed. CON-574's premise is true but its entire remainder is
an operator act (credential rotation) plus one unrecoverable artefact.

## Verdicts

| Item | Premise | Verdict | Why | Remaining owner |
| --- | --- | --- | --- | --- |
| CON-624 | "anchor 11.4.301 is claimed twice" | **STALE** — premise false on `main` | §11.4.301 heads exactly one mandate; the two tied rules landed as §11.4.302 and §11.4.303 | operator: close pull requests 48 and 49 |
| CON-574 | secrets in 27 other own-org repositories, report only | **REAL, operator-only** | rotation is the operator's act (§11.4.10); the per-file report is lost | operator: rotate per repository; decide whether to order a re-scan |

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

**What is still true, and what is not.** Pull requests 48 and 49 remain OPEN on the GitHub remote,
and their branch contents still claim §11.4.301:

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

**CON-624**
1. Close GitHub pull requests **48** and **49** as superseded — their rules are on `main` as
   §11.4.302 and §11.4.303, and both branches are `CONFLICTING` and would overwrite
   `progressive/rules/11.4.301.md`. A recorded operator decision naming the two pull request numbers
   is the unblock condition (the consumer ledger classes this as an operator act; an agent may not
   perform it).
2. Nothing else. Pull request **50** is already MERGED.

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

## Not done here, and why (§11.4.6)

The tracker documents were updated for these two items only: `docs/Issues.md` (two bodies: the status
line and the `**Operator-Block-Details:**` line each) and `docs/Issues_Summary.md` (two rows, the two
count cells they move, and the revision bump — re-counted afterwards, 536 rows and the counts table
agree). The HTML/PDF siblings of both were **not** regenerated:

```text
$ ls -la --time-style=+%Y-%m-%dT%H:%M docs/Issues.md docs/Issues.html docs/Issues.pdf
… 2026-12-07T18:11 docs/Issues.md
… 2026-12-07T16:15 docs/Issues.html
… 2026-12-07T16:15 docs/Issues.pdf
```

The sibling staleness predates this session and is whole-corpus, not this item's: the shared
`docs/workable_items.db` carried other sessions' in-flight item state when this session read it
(`workable-items diff` reported 9 differences on items this session never touched — CON-645,
CON-653, CON-654 among them), so regenerating the siblings here would have landed another owner's
uncommitted work under this change (§11.4.293 scope discipline). The regeneration belongs to whoever
owns that state: `scripts/testing/sync_issues_docs.sh --skip-formats` then stage 3.

## Honest boundary (§11.4.6)

Measured: the anchor-block count in all five governance carriers plus the progressive rule registry;
the state and mergeability of the three pull requests; the absence of secret values from the tracker
and the database; the absence of the scan artefacts; the absence of the per-file report on this host;
the decision-record id drift.

NOT measured or NOT claimed: whether any of the 1082 reported findings is a live credential (the
report never classified them, and this session did not scan the repositories); whether the per-file
report exists on another host or in an operator archive (only `/tmp`, `/var/tmp` and
`/home/milosvasic` to depth 5 were searched); whether closing the two pull requests is safe from the
hosting platform's side beyond their `CONFLICTING` read-back; and whether the same id drift affects
rows of the decision record outside decisions 3, 4 and 7, which were not enumerated.
