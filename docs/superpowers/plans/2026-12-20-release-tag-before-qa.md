# Release tag before the human manual-QA record: design note

**Revision:** 7
**Last modified:** 2026-12-21T08:16:33Z

Tracked item: `CON-PENDING-RELEASE-TAG-BEFORE-QA` (no id has been minted; the id allocator is not on `main`).

## 1. Decision this implements

Operator decision of 2026-12-20 (relayed by the conductor, not verbatim; source: memory note
`project_operator_decision_2026_12_20_release_when_qa_ready`, and §11.4.288 decision (1) / §11.4.290):
the production tag `helixconstitution-v74` is cut BEFORE the human manual-QA record. The human QA record
becomes a post-tag confirmation; findings become v75 scope. The seams themselves are not relaxed.

## 2. What the engine did before this change, round-1 reading (read from `scripts/release/release_all.sh`, not run)

| Fact | Where |
| --- | --- |
| `--production` sets `CLASS=release`. In phase 4 (VALIDATE), after validation passes, `require_full_release_evidence` runs for `CLASS=release` | (round-1 line number removed: it went stale; find the function by name) |
| It requires BOTH `retest-latest.json` (§11.4.40, `"rc":0`, commit an ancestor of HEAD, no non-generated change since) AND `manual-qa-latest.confirmed` (§11.4.185, same commit rules) | (round-1 line number removed: it went stale; find the function by name) |
| It never writes the QA record; the refusal text tells a human to write it by hand | (round-1 line number removed: it went stale; find the function by name) |
| VALIDATE already refuses the tag on failing `compute_badges.sh --check`, `run_full_suite.sh --verify-manifest` or `require_independent_digests.sh`; each is SKIPPED when its script is absent (latent binding) | (round-1 line number removed: it went stale; find the function by name) |
| Phase 5 pushes through `push_all_upstreams.sh --apply` and dies when it fails; there is NO separate parity read-back and NO huge-blocker check anywhere in the engine | (round-1 line number removed: it went stale; find the function by name) |
| The label on the changelog entry is `release`; the tag message is the bare tag; the report `docs/qa/releases/<tag>.md` has no QA line | (round-1 line number removed: it went stale; find the function by name) |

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

## 4b. Round 3 (second review NO-GO, findings N1..N5, m1..m10): one class, fixed as a class

The reviewer named ONE class: **an evidence file that was never actually read or validated still counts as a pass** (F2, N1, N2).
Tests were edited before the engine (RED: 235 PASS / 64 FAIL, of which 47 behavioural and 17 mutant-pattern mismatches because the
mutants target lines the fix introduces; GREEN is recorded in the round report).

### 4b.1 Inventory of every evidence read (class-exhaustive, clause C of §11.4.276)

Columns: what a missing / empty / unreadable / malformed / template-copy file did BEFORE round 3, and what it does NOW. "Control" is
how the read proves it ran.

| # | Read | Reader | Before round 3 | Now | Control |
| --- | --- | --- | --- | --- | --- |
| 1 | `retest-latest.json` | `evidence_half_retest` | absent and rc-less alike gave one message; empty/unreadable merged into "ABSENT"; `"rc":0` matched `"rc":0123` | absent, unreadable-or-empty and no-rc-0 each refuse with their own text; `"rc":0` must be followed by `,` or `}` | grep of the literal; the commit line must parse and be an ancestor |
| 2 | `manual-qa-latest.confirmed` (plain FULL gate) | `evidence_half_qa` | existence + a hex sha only: zero-byte, TEMPLATE copy with a sha, placeholder reviewer, engine-written all passed or gave the wrong reason | `qa_record_check`: non-empty, `commit:` bare sha, reviewer and what real, engine-written needs approval | zero-byte and TEMPLATE-copy fixtures refuse with distinct text |
| 3 | per-tag `manual-qa-<tag>.confirmed` (chain check) | `qa_record_check` | **file existence only** (`-f`): a zero-byte file cleared the chain (N2) | the same `qa_record_check`, with the commit required to be THAT tag's commit | zero-byte, template, wrong-commit, placeholder fixtures refuse |
| 4 | `engine-written-qa-approval.txt` | `engine_qa_approved` | did not exist: an engine-written record was accepted (N3) | readable, non-empty, real `approved-by:` and `decision:`; none ships | approval absent / empty / placeholder / no decision all refuse; present approves |
| 5 | `huge_blockers.tsv` | `huge_blocker_register` | the awk exit status was ignored and no ROWS line was required: an unreadable file read as "0 rows, 0 open" (N1); a `#id` open row read as a comment (m1) | the `ROWS` line is the positive control (no ROWS line, or a non-zero awk exit, refuses as UNREADABLE); a `#` row with an open/closed status is MALFORMED | chmod-000 fixture; `#77` fixture |
| 6 | `manual-qa-owed-*.md` in the tree | `require_qa_after_tag_seams` | never read: a PENDING tag absent from the checkout (tags not fetched) was invisible (m2) | each owed file names a tag that must be present locally and have a valid record; the file of the tag being cut is skipped (known limit) | deleted-tag fixture refuses |
| 7 | the earlier-tag listing | `git for-each-ref` in the seams | its exit status was swallowed by `2>/dev/null` in a process substitution: a failed listing read as "no earlier tag"; lightweight tags whose commit subject held the label counted (m4) | the exit status is checked and a failure refuses; only annotated tags count (`%(objecttype)`) | lightweight-tag fixture passes, failed listing refuses |
| 8 | the tag message after tagging | post-tag read-back | never read: a tagger that ignored `--message` left a production tag with no PENDING label | `git tag -l --format=%(contents)` must carry the label, else refuse | tagger-drops-message fixture refuses |
| 9 | the changelog entry label | seams function | never read | the changelog must carry the label, else refuse | changelog_edit-missing fixture refuses |
| 10 | the parity verifier output | `parity_seam` | exit status only: a verifier that printed nothing and exited 0 passed | exit 0 AND a `RESULT:` line in the log | silent-verifier fixture refuses |
| 11 | the readiness trio | seams function | existence of the two scripts (`-x`); the digest script is checked by VALIDATE | unchanged: their exit status is the verdict (stdout is not parsed — UNCONFIRMED beyond the status) | RM-series mutants |
| 12 | the previous report | `--publish-only` writer | not read: the rewritten report dropped the PENDING, readiness, parity and owed lines (N4) | the cut's readiness / parity / owed lines are read before rewriting and kept, else a NOT RUN note | publish-only fixture |
| 13 | the tag object | `--publish-only` (`QA_PENDING_NOW`) | not read: notes and report said nothing about PENDING for an existing PENDING tag (N4) | the tag object and its per-tag record are read; unreadable refuses | N4 fixtures and mutants |
| 14 | the written confirmation | `--confirm-manual-qa` | not read back after the write | the commit line must read back as the tagged commit | covered by the confirm cases |

### 4b.2 Engine-written records — conservative default, decision PENDING

Round 2 found that the README and the TEMPLATE said an engine-written record "is not accepted until approved", while the code accepted it
(N3). The conservative default is now implemented: a record carrying an `engine-written:` line is **refused** by `qa_record_check` unless
`docs/qa/release-evidence/engine-written-qa-approval.txt` holds a real `approved-by:` and `decision:`. No approval file ships. This
is a mechanism only: **whether the operator accepts engine-written records (§11.4.66) is an OPEN operator decision and is not taken here.**
Consequence: after `--confirm-manual-qa` the next `--qa-after-tag` release is refused until the operator writes a record by hand or creates the approval file.
The `independence:` field no longer cites §11.4.240(F): that clause defines a tier vocabulary this record does not meet, so it states that no tier is established (m5).

### 4b.3 Other round-3 changes and known limits

- N4: a `--production --publish-only` of an existing PENDING tag keeps the PENDING label, the readiness, parity and owed lines (or says they were NOT RUN); the notes read the tag's state (`QA_PENDING_NOW`). `--publish-only` still runs no evidence gate and its manifest regeneration follows the staleness check (F10, a pre-existing limit, not changed here).
- m3: a `--qa-after-tag` tag name that cannot be a file name is a usage error before anything is written. m7: the readiness wording is "the tree prepared from `<parent of the release commit>`". m8: `TBD`, `todo`, `unknown`, `none`, `n/a`, `-`, `<...>` are placeholders everywhere a reviewer or what is read or written.
- m6: this note's section 2 and the README no longer quote line numbers. m10: the `CON-PENDING-*` ids are still unregistered placeholders.
- Known limits: the same-name retry exemption in row 6; the readiness scripts' stdout is not parsed; the real-tag-listing "sees tags" control is the exit status only; M1/M2/P1 (14 manifest rows missing on main) belong to another branch and are untouched.

## 4c. Round 4 (operator-approved narrow round: R3-1, R3-2, R3-3)

- R3-1 (important, regression of the N1 fix): `[[ ${RUN_START_HEAD@a} == *r* ]]` aborted under `set -u` when the variable was unset, and the engine runs `set -uo pipefail`. Both sites in `evidence.sh` (source time and `ev_init`) are now `if [[ -n ${RUN_START_HEAD+x} ]]; then [[ ${RUN_START_HEAD@a} == *r* ]] || unset RUN_START_HEAD; fi`. Tests in `test_evidence_validator.sh` source the module and call `ev_init` under `set -u` with the variable unset (three cases, one for each site); two mutants revert each site.
- R3-2 (minor): a readonly EMPTY or valueless `RUN_START_HEAD` made `readonly RUN_START_HEAD="$h"` fail with "readonly variable" while `ev_init` returned 0. The assignment is now checked and `ev_init` dies with exit 2; two tests, one mutant.
- R3-3 (minor, pre-existing): the `QA_PENDING_TEXT` label checks are "contains", not anchored (module `_ev_tag_object` and the tag-state read, the engine's tag-subject loop and its tag read-back, the changelog grep). NOT fixed here: the tag subject has the form `<tag> — <label>`, so the right anchor (suffix, exact line, or prefix after the tag) is a decision that touches about eight sites in two files. Recorded as `CON-PENDING-TAGQA-R3-3` (unregistered placeholder, no id minted) for pass 1b.
- R4-1 (test-instrumentation, important but non-blocking per the round-4 reviewer; verdict GO-with-follow-ups): the mutant runner's row delimiter `|` breaks any row whose old text contains `||`, so 5 mutant kills are syntax-error kills, not behaviour kills. Fix: a tab or `\x1f` delimiter, a `bash -n` refusal of every mutated file before it is run, and a corrected round-3 N14 record. NOT fixed here. Recorded as `CON-PENDING-TAGQA-R4-1` (unregistered placeholder, no id minted) for pass 1b.

## 4d. Round 5 (post-merge census refresh, CON-PENDING-TAGQA-STRUCTURAL-1A)

After main (95d3cd4c) was merged, the evidence census (`tests/release/test_evidence_census.sh` 53/5, `test_evidence_structure.sh` 8/3) no longer matched, and three census mutants (allow-no-dup-check, allow-any-reason, allow-no-count-check) survived. Cause, shown by diffing a fresh census against the frozen one: only statement-hash drift. Main rewrote the version-derivation statements of `release_all.sh` (tag grammar, `vg` tool, `--match` scoped `describe` in `release_changelog.py`); the allowlist and the frozen census are keyed by the sha256 of the normalised statement, so five allowlisted statements changed hash and one statement became two. `main` alone (95d3cd4c) holds none of these test files, so the question is not applicable there. The census and validator source logic is NOT changed. The expected-red set (`evidence_structure_expected_red.txt`, 69 rows) and the guard-red set are unchanged: no engine statement that 1b rewires is allowlisted.

Row by row (new statement hash prefix; every statement was printed and read, not inferred from its hash):

| File / function | New statement (shortened) | Old row | Decision and why it is safe |
| --- | --- | --- | --- |
| release_all.sh `<main>` | `_vtags=$(git for-each-ref --sort=-creatordate ... refs/tags \| grep -E <version grammar>)` (c19bf7a6) | 968d5d7b `newest=` same listing | allow, read, version-derivation: lists tag NAMES to derive the prefix; reads no evidence file and no tag body |
| release_all.sh `<main>` | `CUR_TAG=$(git tag -l "${TAG_PREFIX}[0-9]*" \| vg newest ...)` (54393488) | cff401ff `git tag -l ... --sort=-v:refname` | allow, tag-op, version-derivation: same purpose, ordering moved into `version_grammar.py` |
| release_all.sh `<main>` | `git tag -l "${TAG_PREFIX}[0-9]*" \| vg check-explicit ...` (84709bcd) | new (no old row) | allow, tag-op, version-derivation: reads tag names to refuse a reused or out-of-grammar explicit `--tag`; reads no evidence |
| release_all.sh `make_notes` | `prev=$(git tag -l ... \| vg prev ...)` (4e340aca) | dffc694d `git tag --sort=-v:refname \| sed -n 2p` | allow, read, release-notes-tag-order: names the predecessor tag for the changelog range |
| release_all.sh `make_notes` | `git rev-parse -q --verify "refs/tags/$TAG" ... && end="$TAG"` (9a8080a8) | new | allow, tag-op, tag-existence-check: existence test only, same class as the two existing `rev-parse --verify` rows |
| release_changelog.py `previous_tag` (two statements) | `git describe --abbrev=0 --tags *match ...` (31896060, d294e919) | 9419379/a0e43b4e | allow, read, release-notes-tag-order: the same two `describe` calls, now scoped by `--match`; still a tag-name read |

Net effect: allow rows 49 to 51 (two statements became three plus the new existence check; `test_evidence_census.sh` constant updated from 49 to 51), FAIL rows unchanged at 69 (all release_all.sh, the frozen red of 1b). No row was allowlisted to make a red row green: each of the new rows is a tag-name or tag-existence read with no evidence token, and none of the 69 expected-red rows moved. The three surviving mutants are killed again because the defect checks they pair with (`dup`, `reason`, `count`) run against a consistent allowlist again.

## 5. Not done here, stated honestly

- Whether engine-written §11.4.185 records are accepted (§11.4.66) is PENDING; the conservative default refuses them (4b.2).
- Whether `--qa-after-tag` should become the default for `--production` (that changes the existing meaning of a FULL label) is an open operator decision.
- The huge-blocker register is a new, hand-maintained file; its content is only as true as its maintainer. It is a seam, not a proof.
- The `-pre-N` tag grammar is NOT changed by this vehicle; it arrived through the merge of main (see 4d).
- No anchor text is amended. §11.4.185 / §11.4.290 wording still says manual QA gates a release tag in places; reconciling the canon text is separate work.

## 4e. Round 5 review follow-ups (landing)

- F2 (test-instrumentation, minor, pre-existing; filed as `CON-PENDING-TAGQA-R5-F2`): the census allowlist check validates `kind` and `reason` only against the closed vocabularies, not against the statement, so a swap between two valid values (reviewer mutants m11, m12) passes every test; only review guards it. Possible fix: a per-reason token or shape rule, or a stated blind spot. NOT fixed here.
- R4-1 stays `CON-PENDING-TAGQA-R4-1` as recorded in section 4c.
- F1 (process-doc, minor): fixed; the plan and `docs/README.md` carry the real UTC commit time.
