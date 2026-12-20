# Release tag before the human manual-QA record: design note

**Revision:** 2
**Last modified:** 2026-12-20T00:00:00Z

Tracked item: `CON-PENDING-RELEASE-TAG-BEFORE-QA` (no id has been minted; the id allocator is not on `main`).

## 1. Decision this implements

Operator decision of 2026-12-20 (relayed by the conductor, not verbatim; source: memory note
`project_operator_decision_2026_12_20_release_when_qa_ready`, and §11.4.288 decision (1) / §11.4.290):
the production tag `helixconstitution-v74` is cut BEFORE the human manual-QA record. The human QA record
becomes a post-tag confirmation; findings become v75 scope. The seams themselves are not relaxed.

## 2. What the engine does today (read from `scripts/release/release_all.sh`, not run)

| Fact | Where |
| --- | --- |
| `--production` sets `CLASS=release`. In phase 4 (VALIDATE), after validation passes, `require_full_release_evidence` runs for `CLASS=release` | lines 1614-1618 |
| It requires BOTH `retest-latest.json` (§11.4.40, `"rc":0`, commit an ancestor of HEAD, no non-generated change since) AND `manual-qa-latest.confirmed` (§11.4.185, same commit rules) | lines 411-452 |
| It never writes the QA record; the refusal text tells a human to write it by hand | lines 453-476 |
| VALIDATE already refuses the tag on failing `compute_badges.sh --check`, `run_full_suite.sh --verify-manifest` or `require_independent_digests.sh`; each is SKIPPED when its script is absent (latent binding) | lines 1581-1602 |
| Phase 5 pushes through `push_all_upstreams.sh --apply` and dies when it fails; there is NO separate parity read-back and NO huge-blocker check anywhere in the engine | lines 1640-1690 |
| The label on the changelog entry is `release`; the tag message is the bare tag; the report `docs/qa/releases/<tag>.md` has no QA line | lines 1511, 1699, 1790 |

So of the four seams the order names ("retest record, readiness verdict, no open huge blocker, parity"),
only the retest record is an explicit seam today; the readiness verdict is the VALIDATE trio, parity is
only "the push exited 0", and a huge blocker is not machine-visible at all.

## 3. Minimal change

One new opt-in flag, `--qa-after-tag`, valid ONLY together with `--production` (else exit 2). Default
behaviour (both halves before the tag) is unchanged, so every existing case of `tests/release/test_release_all.sh` keeps its meaning.

With `--qa-after-tag`:

1. **Retest half: still required**, same function, same staleness rule (`evidence_half_retest`, extracted from `require_full_release_evidence` without changing its text or behaviour).
2. **Readiness verdict: still required, and now explicit.** In this mode VALIDATE may not skip: if `compute_badges.sh`, `run_full_suite.sh` or `require_independent_digests.sh` is absent the run refuses (absence blocks as FAIL, §11.4.236). Their results are recorded in the release report as the readiness verdict for the candidate commit.
3. **No open huge blocker: new explicit seam.** `docs/qa/release-evidence/huge_blockers.tsv` (header `id`, `status`, `summary`; status in {`open`, `closed`}) must exist and hold no `open` row. Absent file, malformed row or an `open` row refuses. A `.TEMPLATE` ships; the real file is NOT seeded, so a conscious act creates it (an agent-seeded empty register would be an assertion nobody made).
4. **Parity: new explicit seam.** After the phase-5 push and before the tag, `scripts/sync/verify_upstream_parity.sh --repo <root> --sha HEAD` must exit 0 (exit 1 or 2 refuses; 2 is never a pass; an absent script refuses).
5. **Manual QA: NOT required pre-tag, and stated as pending.** The changelog entry label, the tag message, the release notes and the release report carry the literal `manual QA: PENDING (post-tag confirmation)`. A pre-existing `manual-qa-latest.confirmed` is neither read nor counted in this mode.

Post-tag step, new mode `--confirm-manual-qa TAG --reviewer ID --what TEXT [--findings TEXT]`:

- Refuses unless the tag exists, its commit is an ancestor of HEAD, `reviewer`/`what` are non-empty and not `UNCONFIRMED`, and `docs/qa/release-evidence/manual-qa-<tag>.confirmed` does not exist (never overwritten).
- Refuses without an interactive confirmation read from a terminal (the §11.4.185 record is a human act; a non-interactive run exits 2, the same pattern as `confirm_release`). HONEST LIMIT: the guard proves a pty existed, not who answered; a process can hold a pty. The record therefore says `independence: unverified` and `engine-written: yes`, and operator approval of an engine-written record (§11.4.66) is PENDING.
- Writes `manual-qa-<tag>.confirmed` and `manual-qa-latest.confirmed` with `reviewer`, `commit` (the TAGGED commit, a bare 40-hex sha), `tag`, `date`, `what`, `findings`. The two files stay readable by the unchanged `evidence_commit` parser.
- Does NOT commit, push or tag: the record lands through the normal pull-request path.

## 4. Test plan (RED first, real invocation)

New file `tests/release/test_release_tag_before_qa.sh`: real `release_all.sh` run in a temp git repo (copied from the `mkfix` shape), fake `HOME`, credentials cleared, `--no-publish`, no network (the fixture's only remote is the repo's own `.git`, so the real parity script reads it with `git ls-remote`). Cases: flag without `--production` refused; retest absent refused; retest stale refused; huge-blocker register absent / malformed / open refused; parity BEHIND refused; trio script absent refused; all seams green and NO QA record gives rc 0, a tag, and the PENDING line in changelog/tag message/report; default mode still refuses without QA record (regression); post-tag step: refuses without a tty, refuses empty reviewer, refuses unknown tag, refuses an existing record, and with a real pty writes both files with the tagged commit, after which the default FULL gate accepts the record. Paired mutations: drop each seam from the implementation and the matching case must go RED.

## 4a. Round 2 (review NO-GO, findings F1..F11)

Changes: the new test has a manifest row (F1); a zero-byte register is refused (F2); the fallback `git tag -a` carries the PENDING message (F3); the readiness line reflects each check's real result, names the tagged commit and the register's provenance (F4); `--qa-after-tag --publish-only` is refused (F5); an earlier PENDING tag with no `manual-qa-<tag>.confirmed` blocks the next one and the owed item is opened as a placeholder file (F6); the confirmation record states its independence honestly and a tag with `/` cannot partial-write (F7); minors (F8, F9) and the reviewer's mutants RM01..RM10 adopted as mutants in the test (F11). RM03 is an equivalent mutant (VALIDATE refuses an absent digest script before the seam runs); the seam's redundant branch was removed and the mutant moved to the VALIDATE line. F10 (pre-existing: `--production --publish-only` runs no evidence gate, the manifest regenerated in PREPARE is committed after the staleness check, `--record-retest-evidence` shift handling) is not touched here.

## 5. Not done here, stated honestly

- Whether `--qa-after-tag` should become the default for `--production` (that changes the existing meaning of a FULL label) is an open operator decision.
- The huge-blocker register is a new, hand-maintained file; its content is only as true as its maintainer. It is a seam, not a proof.
- The `-pre-N` tag grammar (vehicle `task/release-accept-pre-n`) is NOT touched here; while it is unlanded the engine still refuses when `-pre-N` is the newest tag.
- No anchor text is amended. §11.4.185 / §11.4.290 wording still says manual QA gates a release tag in places; reconciling the canon text is separate work.
