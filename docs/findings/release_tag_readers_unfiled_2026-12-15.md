# Release-tag readers — owed items not yet filed (UNFILED - owed), 2026-12-15

> Ported 2026-12-20 from branch `task/release-accept-pre-n` onto `task/v74-pre-n-clean` (review r1 F2, with the
> additions of the section "Placeholders and status after the clean rebuild"). The text below is the original of
> 2026-12-15; the `CON-20xx` ids it cites belong to the old branch and are NOT valid ids on this tree.

**Revision:** 4
**Last modified:** 2026-12-20T22:30:00Z
**Status:** UNFILED - owed. Every row is owed work found in round 4 or round 5 of the `-pre-N` grammar item
(`task/release-accept-pre-n`, the class "every site that reads, validates or orders release tags disagrees with the
others"), or while preparing its landing. None has a row in `docs/workable_items.db`: the collision-free id
allocator (D-27) has not landed, and minting ids by hand would repeat the CON-047 / CON-681 collisions (§11.4.54,
§11.4.214); row X1 below is a collision of exactly that kind. File each row through the allocator as soon as it
lands, then delete it here in the same change. The round-4 per-site inventory is in
`docs/qa/release_pre_grammar_2026-12-09/r4/README.md`; round 5 found two readers it missed (M1, M2).

Round 5 (the independent review of tip `895eb35d`, report held outside the repository) was the last round the
budget allows (`R_max`, §11.4.276(G)). Its verdict is GO-with-follow-ups: no critical or important finding, every
open finding minor-class. Under §11.4.276(G.2) each finding is a follow-up item for the next iteration; all twelve
are listed below, including the four the landing change addresses in documentation or comments only (their rows
stay until the allocator files and closes them).

## Table of contents

- [Round 4 owed items (R1-R4)](#round-4-owed-items-r1-r4)
- [Tag readers the round-4 inventory missed (M1, M2)](#tag-readers-the-round-4-inventory-missed-m1-m2)
- [Round 5 findings (F1-F12)](#round-5-findings-f1-f12)
- [Surviving reviewer mutants](#surviving-reviewer-mutants)
- [Id, tracker and index consistency (X1-X3)](#id-tracker-and-index-consistency-x1-x3)
- [Operator decision owed (O1)](#operator-decision-owed-o1)
- [Placeholders and status after the clean rebuild](#placeholders-and-status-after-the-clean-rebuild)

## Round 4 owed items (R1-R4)

| # | Owed item (proposed title) | Type | Evidence (measured in round 4 unless stated) |
| --- | --- | --- | --- |
| R1 | `constitution_version()` (ext_engine, wiring_ledger) reports the last RELEASE, not that the checkout is a pre-release of the next one | Task | Round 4 fixed the UNKNOWN (None / `unknown`) answer on a `-pre-N` checkout by excluding `helixconstitution-v*-*` from `git describe`; a checkout at `v74-pre-2` now reports `73.8` (`tests/release/test_constitution_version_tags.sh` F3a/F3b). Whether `requires.constitution_version` should see `74-pre-2` (and how it compares with `>=74`) is undecided; an operator decision |
| R2 | The carry-grammar awk is duplicated in two gates (`cm_version_increment_on_deploy.sh` ledger check and `cm_release_tag_carry.sh` tag check) | Task | Both implement §11.4.235(E.5) (i)/(ii)/(iii) separately; only the tag gate reads the shared table `tests/release/version_grammar_vectors.tsv`. One shared awk file (or both gates reading the table) closes the class. Round-5 finding F7 is in this class |
| R3 | `HI_RELEASE_TAG_RE` (install/update_constitution.sh) and the `latest_local_release_tag` regex (constitution_cmd.sh:161) accept no-carry release tags (`helixconstitution-v73.10`) | Bug (minor) | The regex is `(0\|[1-9][0-9]*)(\.(0\|[1-9][0-9]*))*`; with `sort -V` `73.10` would be chosen over `73.9`. No such tag exists today (`git tag -l` measured); the carry gate FAILs it at release |
| R4 | `deriveOpenedInTag` (workable-items `version_tags.go:150`) uses an unscoped `git describe --tags --abbrev=0`, so an item opened after a `-pre-N` (or any foreign) tag reports that tag as its opening version | Bug (minor) | The call has no `--match` and no `--exclude`; whether a pre-release is the right answer for "opened in" is a decision, not a defect, until the operator rules. Round 5: line 161 of the same file has the same class of defect, see M2 |

## Tag readers the round-4 inventory missed (M1, M2)

Round-5 finding F5: the round-4 inventory's "every site" claim was incomplete. Its instrument did not cover
`--contains`, Go argument lists written as `"tag", "--contains"`, or parsers of CHANGELOG headings. Both readers
below are outside the branch diff (they are on `main` as well).

| # | Owed item (proposed title) | Type | Evidence |
| --- | --- | --- | --- |
| M1 | `compute_badges.sh` labels the published pre-release `helixconstitution-v74-pre-2` "Unreleased" in the README version badge | Bug (minor) | `scripts/badges/compute_badges.sh:68` reads the first `## ` heading of `CHANGELOG.md` with `^\(helixconstitution-v[0-9][0-9]*\(\.[0-9][0-9]*\)*\)\( .*\)\{0,1\}$`. The heading `## helixconstitution-v74-pre-2 — 2026-12-09 — PROVISIONAL pre-release` does not match it (the `-pre-2` part), so `ver_state=unreleased` (line 70) and the `PROVISIONAL` branch (line 72, an `elif`) is never reached. `README.md` line 3 renders `version-Unreleased-amber` (read 2026-12-15). The colour is amber either way (fail-safe); the label is wrong. Expected: the heading regex accepts `-pre-N` and `-dev-GROUP` ids, and a provisional pre-release is labelled as such (§11.4.302) |
| M2 | `deriveFixedInTags` (workable-items `version_tags.go:161`) lists every tag that contains the fixing commit, unscoped | Bug (minor) | `git tag --contains <commit> --sort=creatordate` has no prefix scope, so a "fixed in" list includes `-pre-N` tags and any foreign or backup tag. Listing pre tags is arguable (a decision, as in R4); listing foreign tags is wrong. Only line 150 was in R4 |

## Round 5 findings (F1-F12)

Classified by the reviewer per §11.4.235(D) (`finding_layer`) and §11.4.276(G.2) (`severity`). "Addressed here" means
the landing change (the merge of `github/main` `a420d8c7` and the documentation commit after it) changed
documentation or comments only. No code or test behaviour was changed, because the GO covers exactly the reviewed
code.

| # | Layer, severity | Finding | Follow-up owed | State |
| --- | --- | --- | --- | --- |
| F1 | test-instrumentation, minor | Reviewer mutant RM1 survives: `test_constitution_version_tags.sh` has no `-dev-` tag case, so narrowing the readers' `--exclude 'helixconstitution-v*-*'` (`ext_engine.py:1422`, `wiring_ledger.py:352`) to `'helixconstitution-v*-pre-*'` goes unnoticed. With `v74-dev-0.0.1` at HEAD the mutant reports None / `unknown` where the code reports `73.8` | Add a `v74-dev-0.0.1`-at-HEAD case (expect `73.8`) for both readers | owed |
| F2 | test-instrumentation, minor | Reviewer mutant RM2 survives: the pre-number rule's spelling normalisation in `version_grammar.py` `check_explicit` is unpinned (the suite output is byte-identical with and without the mutant). Design nit in the same place: a pre line may continue under another spelling (`v74-pre-1` then `v74.0-pre-2` is accepted), and the derived release is then spelled `v74.0` | Either pin acceptance with a test, or refuse a spelling change inside one release line (one spelling per id, as for leading zeros) and test that | owed |
| F3 | test-instrumentation, minor | Reviewer mutant RM3 survives: the handover guard `[ "$TAG" != "$TAG_VER" ]` (`release_all.sh:238`) changed behaviour against the earlier `main` for a prefix-less numeric `--tag`. With `--tag 75` and newest `v74-pre-2`, the code hands over to `helixconstitution-v74` (the derived next); the mutant, like the earlier `main`, hands over to `helixconstitution-v76` (next of 75). No test and no documentation line covers it | Add a `--tag 75` (foreign numeric) handover case and one line in `docs/scripts/release_all.md`; the case pins whichever answer is wanted | owed |
| F4 | source-defect, minor | `version_grammar.py` `VER_RE` (line 75) ends in `$` and is used with `re.match` (lines 85, 172, 201, 232), so a trailing newline is accepted: `parse $'74\n'` prints `release` with exit 0 (re-measured 2026-12-15 on the merged tree), and the reviewer measured `check-explicit … $'helixconstitution-v74-pre-1\n'` exit 0. An embedded newline followed by more text is refused (`parse $'74\nx'`, exit 1). **Consequence:** `check-explicit` is the only validator of an explicit `--tag` (`release_all.sh:230`), so the engine would go on to make its pre-release commit (`release_all.sh:1498`) and its release commit (`:1640`) before `git tag -a "$TAG"` (`:1716`) refuses the name, leaving local commits and no tag. That partial local state is inferred from the code, UNCONFIRMED by a run; nothing is pushed before the tag. Such a value reaches `--tag` only as a literal (`$'…\n'`), because `$(…)` strips trailing newlines | Use `\Z` or `fullmatch`; add a row `74\n` → refuse to the shared vector table (or a dedicated case if the table cannot hold a newline) | owed |
| F5 | process-doc (branch) / source-defect, minor (`main`, outside the diff) | The round-4 inventory missed two tag readers | M1 and M2 above; correct the inventory in the next evidence round | owed (as M1, M2) |
| F6 | process-doc, minor | `docs/scripts/cm_release_tag_carry.md` was stale in three sections: Internal behaviour step 4 ("every dotted numeric group" only), Paired mutation (it described 3 fixtures; the meta-test runs 75 cases), Last verified (2026-12-04, before the gate change) | Refresh the three sections from the code and the meta-test | addressed here (revision 4 of that document) |
| F7 | process-doc, nit | The comment at `scripts/gates/cm_release_tag_carry.sh:107-108` says the per-id rules are "in the same form as the ledger check … so the two gates read one grammar", but only the tag gate strips the `v` marker before (iii); the ledger carry awk in `cm_version_increment_on_deploy.sh` has no `v` strip | Reword the comment, or fold into R2. It is a code file, so the landing change does not touch it | owed |
| F8 | process-doc, nit | The M23 retirement text in `tests/release/test_release_pre_grammar_mutants.sh` said "No input the tool accepts can tell the two apart". Absolute `code` values differ (`code 74`: 222000000002000000 on the tool, 22200000002000000 on the mutant); only order and injectivity are equal | Reword; if an absolute code is ever stored (a versionCode), pin one golden value and restore M23 | addressed here (comment only); the golden-value part stays owed. `docs/qa/release_pre_grammar_2026-12-09/r4/README.md` keeps the old reading and is not edited, because its `SHA256SUMS` covers it |
| F9 | process-doc, nit | `docs/scripts/release_all.md` said discovery matches names that "ENDS in a grammar id"; the `grep -E` pattern is wider (`v074`, `v73.10`, `v74-pre-01` match it), and `version_grammar.py newest` then ignores those | Reword | documentation addressed here (revision 28 of `release_all.md`); the same overstatement in the code comment `scripts/release/release_all.sh:176` ("A version tag ENDS in a grammar id") is owed |
| F10 | test-instrumentation, nit | `tests/release/test_release_all.sh` section 6 heading "the arithmetic case must fail" was stale: the carry-less tool is now killed by the engine refusing its own next id (exit 2) | Update the comment | addressed here (comment only) |
| F11 | source-defect, nit | `check-explicit` accepts ids outside the `code` domain (`v1000`, `-pre-1000000`) that `code` refuses (exit 3); `code` has no caller in the engine today | Check the domain in `check-explicit`, or document the gap | owed |
| F12 | test-instrumentation, nit | F3g in `tests/release/test_constitution_version_tags.sh` is a grep-only assertion on message text (line 47) | Assert the message through a real UNKNOWN run | owed |

## Surviving reviewer mutants

Three of the five reviewer-authored mutants of round 5 SURVIVED the suites (findings F1, F2, F3); RM4 and RM5 were
killed. Under §11.4.194(6)(d) a surviving reviewer mutant marks unvalidated instrumentation, so these three
behaviours are not pinned by any test on the landed tree:

| Mutant | Mutation | Suite result | Input that tells them apart |
| --- | --- | --- | --- |
| RM1 | `ext_engine.py` and `wiring_ledger.py`: `--exclude 'helixconstitution-v*-*'` → `'helixconstitution-v*-pre-*'` | 9/0, survived | `v73.8`, then `v74-dev-0.0.1` at HEAD: code `'73.8'`/`'73.8'`, mutant `None`/`'unknown'` |
| RM2 | `version_grammar.py` `check_explicit`: the pre-number rule compares `parse(v)[0] == rel` instead of `_strip(...) == _strip(rel)` | 185/0, output byte-identical to the unmutated run | after `v74-pre-1`, `--tag v74.0-pre-2`: code exit 0, mutant refuses |
| RM3 | `release_all.sh`: the HANDOVER guard drops `[ "$TAG" != "$TAG_VER" ] &&` | 185/0, output byte-identical to the unmutated run | `--tag 75` with newest `v74-pre-2`: code hands over to `v74`, mutant to `v76` |

The reviewer's discriminator outputs are held outside the repository with the round-5 report.

## Id, tracker and index consistency (X1-X3)

Found while preparing the landing (§11.4.302(B)); measured 2026-12-15 on the merged tree.

| # | Owed item (proposed title) | Type | Evidence |
| --- | --- | --- | --- |
| X1 | The id `CON-2022` names two different items in the merged tree | Bug | `docs/workable_items.db` (taken from this branch; `main`'s copy has no row between `CON-2019` and `CON-2028`) holds `CON-2022` = "Version grammar: narrow the ambiguity refusals to ids that can affect the newest tag (review F2)", and `docs/Issues.md` renders it. `main` uses `CON-2022`, with no tracker row, for the `--record-retest-evidence` head-length work (S1): the first `####` entry of `CHANGELOG.md`, `docs/findings/s1_retest_evidence_unfiled_2026-12-15.md`, `docs/qa/README.md`, `docs/CONTINUATION.md` (lines 90, 131), the evidence directory `docs/qa/con2022_retest_head_review_r4_2026_12_15/`, and comments in `scripts/release/release_all.sh` (lines 391, 492, 509). `docs/scripts/release_all.md` carries both meanings (line 171 and line 441). `main` commit `2aba23f5` already dropped "hand-minted CON-2020..2022" from the v74 QA catalogue. Whether this branch's rows `CON-2021` to `CON-2027` were minted through an allocator is UNCONFIRMED. Which item keeps the id and how the other is re-filed is a conductor or operator decision (§11.4.54, §11.4.214); no id is renumbered here |
| X2 | Tracker rows `CON-2024` and `CON-2025` are still `Queued` although round 3 fixed both | Task | Round 3 (`06b072f9`) made `cm_release_tag_carry.sh` FAIL `-pre-01`, `-dev-01`, `v074` (CON-2024) and scoped `release_changelog.py` `previous_tag` to the tag's own line (CON-2025), with tests and evidence in `docs/qa/release_pre_grammar_2026-12-09/r3/` and `r4/`; `sqlite3 docs/workable_items.db` shows both `Queued`. Moving them needs the workable-item lifecycle with its evidence fields, not a hand edit |
| X3 | `docs/findings/README.md` says it indexes "every Markdown document under `docs/findings/`", but 13 of them are not in its table | Bug (minor) | Measured 2026-12-15 on the merged tree: 29 `.md` files besides the index, 16 listed after this change. Unlisted, all present on `github/main` (`a420d8c7`): `agent-brief-sizing.md`, `anthropic-identity-impossible.md`, `claude-api-failure-root-cause.md`, `con653_git_env_scrub_scripts_gates.md`, `host_saturation_from_oversubscription.md`, `kimi-quota-exhausted-not-region.md`, `kimi-region-hardcoded-wrong.md`, `kimi-token-expired.md`, `live-model-verification.md`, `model-availability-live-matrix.md`, `msub-identity-defect.md`, `tui_glitch_root_cause_measured.md`, `warning-triage.md`. Each is named in at least one other tracked `.md` file (`git grep -F`), so whether any is unreachable from the README (§11.4.212) is UNCONFIRMED; the index's own claim and its count are wrong. Not fixed here: outside this branch's scope (§11.4.293) |

## Operator decision owed (O1)

| # | Decision | Evidence |
| --- | --- | --- |
| O1 | Should the release notes of a final release (`v74`) cover the whole cycle since the previous release (`v73.8`), or only the changes since the newest pre-release (`v74-pre-2`), as now? | Round-5 observation, not a finding: the notes fallback uses the "previous tag in the same line", which is documented. §11.4.66 |

## Placeholders and status after the clean rebuild

Added 2026-12-20 on `task/v74-pre-n-clean` (round-1 review `prenclean_r1`, findings F1 to F7). No CON id is
minted by hand (§11.4.54, §11.4.214); each placeholder below is replaced by the allocator's id when it files the
item. The old branch's `CON-2026` and `CON-2027` were two independent operator decisions and stay two placeholders.

| Placeholder | Type | What it is | State |
| --- | --- | --- | --- |
| CON-PENDING-PRE-N-RESTART | Operator decision | Does `N` of `REL-pre-N` restart at 1 for each release (the engine does this, an INTERPRETATION)? §11.4.230(F.1) says the `-dev-` counter never restarts and §11.4.151 says "never reset"; the order of 2026-12-09 does not say. §11.4.66. (Formerly CON-2026.) | owed, open |
| CON-PENDING-PRE-N-TO-FINAL | Operator decision | Is the id after `REL-pre-N` the release `REL` (the engine does this, an INTERPRETATION) or `REL-pre-(N+1)`? Same as O1 below for the release notes. (Formerly CON-2027.) | owed, open |
| CON-PENDING-PRE-N-CANON-AMENDMENT | Task (canon text change) | `Constitution.md` §11.4.230(F.1) on `main` defines pre-release ids only as `REL-dev-GROUP` (the `-dev-` counter never reset). The operator order of 2026-12-09 ("Release engine MUST accept `<release>-pre-<N>` tags") has no matching canon text, so this tree cites §11.4.230(F.1) for a grammar canon does not contain. Needs an operator-approved amendment of §11.4.230(F.1) (the old branch carried a draft with `progressive/rules/11.4.230.md` and the mirrors). **NOT done here:** `Constitution.md` is not edited by this change. Review r1 F1 (process-doc, important): land with or before the PR, or carry as this tracked item with an operator acknowledgement. | owed, open |
| (review r1 F3) | Task | `docs/guides/release_publishing_guide.md` no longer calls `-rc` tags valid | fixed in this change (revision 3) |
| (review r1 F4 = round-5 F4 above) | Bug (minor) | `VER_RE` accepted a trailing newline | fixed in this change: `fullmatch`, tests C27c to C27e, mutant M41 (a mutant on `check-explicit`'s own check is equivalent: it then calls `parse`) |
| (review r1 F5 = RM1 to RM3 above) | test-instrumentation | surviving reviewer mutants RM1, RM2, RM3 stay unpinned | owed |
| (review r1 F6 = R12) | nit | `vg parse "$TAG_VER"` in the HANDOVER guard (`release_all.sh`) is always true there | equivalent mutant R12; commented in place, behaviour unchanged |
| (review r1 F7) | process-doc | the grammar admits `v75` while `v74` exists only as pre-releases | documented in `docs/scripts/version_grammar.md`; the decision belongs with CON-PENDING-PRE-N-RESTART |
| CON-PENDING-PRE-N-PLACEHOLDER-MEANING | process-doc | `CON-PENDING-V74-PRE-N` is cited in six sites and the `Roadmap-Item:` trailers but is defined nowhere: it stands for the `-pre-N` grammar item itself (old CON-2021) and for two fixed sub-items (old CON-2024 in `cm_release_tag_carry.sh`, old CON-2025 in `release_changelog.py`); give each its own placeholder or define it here (review r2 N1) | owed |
| CON-PENDING-PRE-N-HANDOVER-FOREIGN-TAG | test-instrumentation | the handover target after an explicit `--tag` outside the prefix grammar (the `else` value in `release_all.sh` HANDOVER) is unpinned: mutant O5 survives every release suite; fold into the RM3 follow-up with one case for a foreign and a prefix-less numeric `--tag` (review r2 N2) | owed |
| CON-PENDING-PRE-N-NOTES-END-FALLBACK | test-instrumentation | the notes range end `git log -20 "$end"` when no grammar predecessor exists is unpinned: mutant O9 survives every release suite (non-equivalent by reading, no live discriminator run) (review r2 N3) | owed |
| CON-PENDING-PRE-N-RM1A-RM1B | test-instrumentation | reviewer mutant RM1 (`--exclude ...-pre-*`) survives on `ext_engine` (RM1a) and `wiring_ledger` (RM1b), 9/0 each (review r2 F5) | owed |
| CON-PENDING-PRE-N-RM2 | test-instrumentation | reviewer mutant RM2 (pre-number rule compares `parse(v)[0]` instead of the stripped release) survives 188/0 (review r2 F5) | owed |
| CON-PENDING-PRE-N-RM3 | test-instrumentation | reviewer mutant RM3 (HANDOVER guard drops the `$TAG != $TAG_VER` test) survives 188/0 and 172/0 (review r2 F5) | owed |
