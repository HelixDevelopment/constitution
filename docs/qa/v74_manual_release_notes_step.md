# v74 manual release-notes step — what the release notes must state, and how (replaces CON-641 / HLBA-2 for v74)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-20 |
| Last modified | 2026-12-20T16:00:00Z |
| Status | DRAFT — text prepared for the cut; nothing here has been run. The CON-641 drop and this manual step were covered by the operator's decision 3 of 2026-12-20 (relayed, not verbatim) |
| Authority | operator decision of 2026-12-20 (relayed, not verbatim): CON-641 (HLBA-2) is replaced by a manual release-notes step and dropped from the v74 bar; §11.4.290(G) (release labelling), §11.4.6 (no guessing), §11.4.246 (supply-chain integrity: the honest current level), §11.4.299 (read-back), §11.4.271 (waiver schema) |
| Audience | the person who cuts `helixconstitution-v74` (operator or the author agent under decision D2 of [`BAR_RECONCILE_PROPOSAL.md`](../mission/v74/BAR_RECONCILE_PROPOSAL.md)) |
| Replaces | the HLBA-2 proposal (branch `task/hlba2-proposal-v2`, unmerged) for this release only; its open decisions D-1..D-8 become v75 follow-ups. CON-641 stays an open tracked item; this step closes nothing |

## Table of contents

- [1. What this step is, and what it is not](#1-what-this-step-is-and-what-it-is-not)
- [2. Preconditions](#2-preconditions)
- [3. Steps](#3-steps)
- [4. Statements that must NOT appear](#4-statements-that-must-not-appear)
- [5. Text block to adapt](#5-text-block-to-adapt)
- [6. Checks before the release-notes pull request merges](#6-checks-before-the-release-notes-pull-request-merges)
- [7. Honest boundary](#7-honest-boundary)

## 1. What this step is, and what it is not

CON-641 asked for a build that meets SLSA Build Level 2 (hosted build platform, signed provenance, SBOM). The 2026-12-20 decision does not build any of that for v74. It replaces it with a step that makes the release notes **say exactly what is and is not true about how the tag was built**, so a reader can never take v74 for an L2 artifact.

It is not HLBA-2 (a local build, signed provenance and an independent rebuild comparison compared mechanically), it produces no provenance, it does not rebuild anything, and it proves nothing about the artifact: it records facts the person cutting the tag has read.

## 2. Preconditions

- The commit to be tagged is chosen, the tree is clean, and the §11.4.40 retest record exists for it (under decision D2 of 2026-12-20 the cut uses the release engine, so the record is engine-written).
- [`docs/security/SLSA_LEVEL.md`](../security/SLSA_LEVEL.md) was re-read at that commit; if its revision header is older than the commit's last change to the build, install or release scripts, say so in the notes instead of repeating it.

## 3. Steps

Record each result in the release notes with the command output or the file line it came from. A fact not read is written `UNCONFIRMED`, never filled in.

1. **Commit and tree.** `git rev-parse HEAD`; `git status --short` (empty); the tag target commit if different (the merge commit of the release-notes pull request).
2. **Retest.** The final `RESULT:` line of the §11.4.40 run, its exit code, the path of the archived log and, when the engine recorded it, `docs/qa/release-evidence/retest-latest.json`. Only `PASS-FULL` (exit 0) is written as "retest passed"; anything else is written as what it is.
3. **Build statement.** The tag is produced by a local checkout on the maintainer's host; there is no hosted build platform for this repository and no build log from one. Source is byte-pinned by git; rendered documents are not reproducible across hosts (CON-649). That is the known limit, listed with its id. `install.sh` fetching `setup.sh` without a digest pin (CON-650) is NOT a known limit: CON-650 is a decided blocker closed before the cut (D8, 2026-12-20), so it is written here only if it is found still open, as a finding that stops the cut.
4. **Provenance and SBOM.** Quote the current state from `docs/security/SLSA_LEVEL.md` section 1 (at the time of writing: Build L0, no signed provenance, no SBOM). If someone signed a checksum of the release artifacts, say what was signed, with what key *type* (never a key value) and where the signature is published; otherwise write "no signed provenance".
5. **Independent rebuild.** Write one of: `not performed`, or `performed by <role> on <host class> at <UTC>: byte-identical yes/no, <how compared>`. Do not infer a match from the absence of a mismatch.
6. **Release class and QA ordering** (decisions D3 and D4 of the proposal): the declared class; that the §11.4.185 manual QA record is pending and written by a human after the tag; the text `manual QA: PENDING (post-tag confirmation)`; and that D3 and D4 are recorded decisions (not a waiver; waiver fields apply only if the operator later chooses one).
7. **Lists** (§11.4.290(G)): VERIFIED, PROVISIONAL, REOPENED, OVERDUE as separate lists, then Owed by id with class, taken from [`bar_reconcile_proposal.tsv`](../mission/v74/bar_reconcile_proposal.tsv) after the tracker refresh. No bare "N done".
8. **Skipped legs.** Each skipped release leg with its reason (for the GitVerse leg: the item ids `CON-479` and `CON-485`, "release write path unproven", decision D5).
9. **Read-back table.** Per upstream: tag present (`git ls-remote --tags`), `main` CURRENT (`scripts/sync/verify_upstream_parity.sh --fleet ...`), and per forge the Release object read back. A forge not read back is `UNCONFIRMED`, not "published".

## 4. Statements that must NOT appear

- "SLSA Build Level 2", "SLSA L2 compliant", "provenance verified", "reproducible build" or "hermetic build" (none is measured for v74).
- "all tests pass" or "fully verified" for the tag; the retest line is quoted instead.
- "production-ready" unless the §11.4.230(E.3) status for every contained scope read `production-ready`; with open provisional items and QA after the tag it does not.
- Any account name, key, token or credential value (names of variables only, §11.4.10).
- "confirmed by manual QA" before the human record exists.

## 5. Text block to adapt

Replace every `<FILL: ...>`; a block with one left is not publishable.

```text
### Supply-chain and build statement (manual release-notes step, replaces CON-641 for this release)

- Commit: <FILL: 40-hex commit>; tree clean at the tag: <FILL: yes/no>.
- §11.4.40 retest: <FILL: RESULT line, exit code, log path, record path or "not recorded">.
- Build: local, on the maintainer's host; no hosted build platform. SLSA level of this repository: <FILL: quote docs/security/SLSA_LEVEL.md section 1>. This release does NOT claim SLSA Build Level 2.
- Signed provenance: <FILL: none | what was signed, key type, where published>. SBOM: <FILL: none | path>.
- Independent rebuild: <FILL: not performed | role, host class, UTC, identical yes/no, method>.
- Known supply-chain limits: rendered documents are not reproducible across hosts (CON-649). CON-650 (install.sh downloading setup.sh without a digest pin) is a blocker closed before the cut, not a known limit; if it is still open at the cut it is a finding that stops the cut, never a line here.
- Release class: <FILL: declared class>. §11.4.185 manual QA: PENDING, written by a human after the tag; recorded decisions: production declared provisional-eligible for v74 only (D3), tag first through `--qa-after-tag` (D4, no waiver).
- Skipped legs: <FILL: leg, reason, item ids | none>.
- Read-back per upstream: <FILL: table>.
- Follow-ups carried to v75: CON-641 (HLBA-2) with decisions D-1..D-8; <FILL: other ids>.
```

## 6. Checks before the release-notes pull request merges

- `git grep -n 'FILL:' -- CHANGELOG.md` returns nothing for the new entry.
- The statements of section 4 are absent: `git grep -n -i -E 'SLSA (Build )?L(evel )?2|reproducible build|hermetic build' -- CHANGELOG.md` shows only lines that say v74 does NOT claim them.
- The pull request follows `config/delivery.conf` (merge commit, independent review verdict named by head); the rendered changelog twins are regenerated with the recipe the pre-2 entry names.

## 7. Honest boundary

This step records what the person cutting the tag read; it does not verify that the artifact is the one tested, that the build is clean or that any statement above is true on a host nobody inspected. It replaces a control with a disclosure, by operator decision, for v74 only. The control (HLBA-2 and the SLSA L2 work of CON-641) is deferred, not dropped from the tracker.
