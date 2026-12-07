# P6 — Release readiness for v74.0: dry-run verdict, every blocker, the tag it would create

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T09:38:03Z |
| Status | active |

## Table of contents

- [1. What was run (and what it proved)](#1-what-was-run-and-what-it-proved)
- [2. The tag](#2-the-tag)
- [3. Blocking findings (7)](#3-blocking-findings-7)
  - [B1 — `--production` is REFUSED today: no §11.4.40 retest record and no §11.4.185 manual-QA record (HARD, engine)](#b1---production-is-refused-today-no-11440-retest-record-and-no-114185-manual-qa-record-hard-engine)
  - [B2 — The tag identity is a decision, not a default (HARD, decision)](#b2-the-tag-identity-is-a-decision-not-a-default-hard-decision)
  - [B3 — §11.4.302: 21 branches sit outside `main` with no pull request and no recorded exemption (HARD, mission rule)](#b3-114302-21-branches-sit-outside-main-with-no-pull-request-and-no-recorded-exemption-hard-mission-rule)
  - [B4 — `compute_badges.sh --check` FAILS on the current tree (CONDITIONAL — repaired by PREPARE)](#b4-compute_badgessh---check-fails-on-the-current-tree-conditional-repaired-by-prepare)
  - [B5 — `run_full_suite.sh --verify-manifest` FAILS on the current tree (CONDITIONAL — repaired by PREPARE)](#b5-run_full_suitesh---verify-manifest-fails-on-the-current-tree-conditional-repaired-by-prepare)
  - [B6 — The tree is not quiescent: parallel work-streams are committing during the audit (CONDITIONAL — environmental)](#b6-the-tree-is-not-quiescent-parallel-work-streams-are-committing-during-the-audit-conditional-environmental)
  - [B7 — The promoted CHANGELOG release section would be EMPTY (documentation defect, measured)](#b7-the-promoted-changelog-release-section-would-be-empty-documentation-defect-measured)
- [4. Version / badge surface audit for a v74.0 bump](#4-version-badge-surface-audit-for-a-v740-bump)
- [5. Verified GREEN (do not re-litigate)](#5-verified-green-do-not-re-litigate)
- [6. Checklist that must be TRUE before the real release fires](#6-checklist-that-must-be-true-before-the-real-release-fires)
- [7. Honest boundary](#7-honest-boundary)

**Status summary.** `NOT READY — 7 blocking findings`. No tag was created, nothing was pushed,
`config/release.conf` was not modified, and `--yes` / `--release` were never passed.

**Measured at HEAD `7bb772f0`** (the tree moved three times from `d24ed403` to `7bb772f0` DURING this
audit — parallel work-streams are committing to `main` — so every number below was re-measured at the
final HEAD; the checks that were re-run are marked "re-measured").

---

## 1. What was run (and what it proved)

| # | Command | Exit | Result |
| --- | --- | --- | --- |
| R1 | `bash scripts/release/release_all.sh --dry-run` | **0** | clean 8-phase dry run; derived tag `helixconstitution-v73.9`; `published: 0 skipped: 0 unconfirmed: 0 failures: 0` |
| R2 | `bash scripts/release/release_all.sh --dry-run --tag helixconstitution-v74.0 --production` | **0** | clean dry run; `release tag: helixconstitution-v74.0 (release)`; handover would open `helixconstitution-v74.1` |
| R3 | `bash scripts/badges/compute_badges.sh --check --root .` | **1** | `BADGES: MISMATCH` (README row stale) — re-measured |
| R4 | `bash scripts/run_full_suite.sh --verify-manifest` | **3** | `RESULT: MANIFEST-MISMATCH (11 problem(s); nothing was run)` — re-measured |
| R5 | `bash scripts/run_full_suite.sh --generate-manifest` (no `--write`) | **0** | prints the manifest the PREPARE step would write: adds exactly the 11 missing rows, removes none |
| R6 | `bash scripts/badges/compute_badges.sh --facts` | **0** | `CANON_SHA == INDEX_SHA == CATALOG_SHA`, `TWIN_DOCS_STALE=0`, `GATES_UNPAIRED=0` |
| R7 | `bash scripts/sync/verify_upstream_parity.sh --repo .` | **0** | `RESULT: every upstream carries the sha` — 9 push URLs CURRENT |
| R8 | `bash scripts/sync/verify_unmerged_have_prs.sh --repo . --remote github_helixdevelopment --gh HelixDevelopment/HelixConstitution` | **1** | `RESULT: FINDINGS ... branches=89 no-pr=21 unknown=0` |
| R9 | `bash scripts/gates/cm_release_tag_carry.sh --repo . --prefix helixconstitution` | **0** | `PASS — every 'helixconstitution-' tag obeys the decimal-carry grammar` (16 tags, 0 violations) |
| R10 | `git ls-remote` of all 8 configured remotes for `refs/heads/main` and `refs/tags/helixconstitution-v74.0` | 0 | every remote at `7bb772f0`; **no** `helixconstitution-v74.0` anywhere |

**The dry run is green and proves very little about the phases that matter.** In `DO_IT=0` the engine
prints `[dry-run] badge --check, manifest --verify` instead of running them (phase 4), and it skips
`require_full_release_evidence` entirely (phase 4 tail). So a clean dry run is a **precondition**, never
a readiness proof — the `die`s that stop a real release live in the branches the dry run does not enter.

## 2. The tag

| Question | Measured answer |
| --- | --- |
| Last release tag | `helixconstitution-v73.8` |
| Tag the engine derives on its own (`--dry-run`) | **`helixconstitution-v73.9`** (decimal-carry bump of the last position) |
| Tag a v74.0 mission release would create | **`helixconstitution-v74.0`** — only with an explicit `--tag helixconstitution-v74.0` |
| Cycle the derived release opens | `helixconstitution-v74.0` (from v73.9) |
| Cycle the explicit v74.0 release opens | `helixconstitution-v74.1` (from v74.0) |
| §11.4.151 prefix convention (`<PREFIX>-<version>`, `TAG_PREFIX=helixconstitution-v` from `config/release.conf`) | **MATCHES** — `helixconstitution-v74.0` is grammar-legal; `CM-RELEASE-TAG-CARRY` PASSes on all 16 prefixed tags |
| Version consistent with `config/release.conf` | **YES** — the config supplies only the prefix; the version comes from the tags, and `v74.0` carries that prefix exactly once |

Two consequences that decide the mission:

1. **Without `--tag`, the release is v73.9, not v74.0.** Running the engine "as is" produces a tag the
   operator did not ask for.
2. **v74.0 is not the successor of v73.8** — the immediate successor is `v73.9`, which is skipped.
   §11.4.151 says version codes increment "never reset, never skipped". Releasing v74.0 directly
   therefore needs a **recorded operator decision** (§11.4.66) naming the skipped cycle, or a v73.9
   release first. `docs/qa/release-readiness-v74.0.md` already records that "v74.0" in the cycle name
   means *the cycle opened after the v73.9 release*, not a releasable tag.

## 3. Blocking findings (7)

### B1 — `--production` is REFUSED today: no §11.4.40 retest record and no §11.4.185 manual-QA record (HARD, engine)

`docs/qa/release-evidence/` **does not exist** (measured: `ls docs/qa/release-evidence/` →
`No such file or directory`), so both halves `require_full_release_evidence` demands are absent:

```text
§11.4.40 retest evidence ABSENT
  expected docs/qa/release-evidence/retest-latest.json (written by --with-retest on success)
§11.4.185 manual-QA confirmation ABSENT
  expected docs/qa/release-evidence/manual-qa-latest.confirmed (written by a HUMAN, never by this engine)

release: REFUSING the FULL ("release") label.
release: FULL release refused: §11.4.40/§11.4.185 evidence absent or stale (use --prerelease for an
honest provisional tag, or --with-retest to produce the retest half)
```

A **production** release cannot be cut until both exist for the released commit. The retest half is
hours of `--include-heavy` work; the QA half must be written by a human and the engine must never write
it. Note the engine's own warning in that message: "v73.5, v73.6, v73.7 and v73.8 shipped FULL while
their §11.4.40 retest (CON-381) was still Queued — do not make it five."

### B2 — The tag identity is a decision, not a default (HARD, decision)

See §2. The engine will produce `helixconstitution-v73.9` unless `--tag helixconstitution-v74.0` is
passed, and v74.0 skips the immediate successor. **Decision required before the real run.**

### B3 — §11.4.302: 21 branches sit outside `main` with no pull request and no recorded exemption (HARD, mission rule)

```text
RESULT: FINDINGS remote=github_helixdevelopment git@github.com:HelixDevelopment/HelixConstitution.git
        branches=89 no-pr=21 unknown=0        (exit 1)
```

Every one is a `NO-PR` finding under §11.4.302 ("every change reaches `main` through a pull request").
The release engine does not refuse on this; the **mission** does. Each needs a pull request or a row in
an `--exempt` file with a real reason.

### B4 — `compute_badges.sh --check` FAILS on the current tree (CONDITIONAL — repaired by PREPARE)

```text
BADGES: MISMATCH        (exit 1)
computed: gates-231/231_paired  mutation_tests-240  submodules-29/29_linked  twins-7/7_current  readiness-ready
readme:   gates-228/228_paired  mutation_tests-236  submodules-27/27_linked  twins-6/7_current   readiness-blocked
```

The **underlying facts are green** (R6: SHA parity, `TWIN_DOCS_STALE=0`, `GATES_UNPAIRED=0`) — only the
README literal is stale. PREPARE runs `scripts/testing/update_readme_badges.sh` (measured executable)
and phase 5 has a bounded settle loop. If that repair does not converge, phase 4 dies
`validation failed — refusing to tag` and phase 6's tagger aborts on
`compute_badges.sh --check fails at $SHA`. **Not proven to converge here**: rewriting the README was out
of scope for this dry run, so the repair is *mechanised but unexercised in this pass*.

### B5 — `run_full_suite.sh --verify-manifest` FAILS on the current tree (CONDITIONAL — repaired by PREPARE)

```text
RESULT: MANIFEST-MISMATCH (11 problem(s); nothing was run)      (exit 3)
```

The 11 census files without a manifest row: 8 × `scripts/gates/*_mutation_test.sh`, 
`scripts/custody/custody_sweep_mutation_test.sh`, `tests/extensions/test_pi_required_packages{,_mutation}.sh`,
`tests/jev/test_pi_gate_calibration_sample.sh`. PREPARE runs
`run_full_suite.sh --generate-manifest --write`, and **R5 measured that regeneration adds exactly those
11 rows and removes none** — so the repair is proven sufficient, provided PREPARE actually runs before
phase 4.

### B6 — The tree is not quiescent: parallel work-streams are committing during the audit (CONDITIONAL — environmental)

`HEAD` advanced `d24ed403 → 7bb772f0` (three commits) while this audit ran, and `CHANGELOG.pdf` /
`GEMINI.pdf` were dirty at the final measurement. A release needs §11.4.84 quiescence and §11.4.121
(no commit while a build writes tracked artifacts); phase 5 does `git add -A` and phase 6 refuses with
`tree is dirty at tag time — commit or pass --allow-dirty`. Releasing into a moving tree would sweep
another stream's half-finished work into the release commit.

### B7 — The promoted CHANGELOG release section would be EMPTY (documentation defect, measured)

The cycle's entries sit **under the `# Changelog` H1** (lines 3–162), not in a `## ` section: the first
`## ` heading is line 163 (`helixconstitution-v73.8`). Running the real promotion
(`changelog_edit.py promote ... helixconstitution-v74.0 ...`) on a **copy** produced
`## helixconstitution-v74.0 — 2026-12-05 — release` with no body, and the tagger's notes extraction
(`git show $SHA:CHANGELOG.md | awk ...`) then yields **55 bytes** — the heading and a blank line.

This does **not** abort: the tagger only requires non-empty notes, and the published release body comes
from `release_changelog.py` (measured exhaustive, 64 KB) via `make_notes`, not from that section. But a
production release whose CHANGELOG gains a content-free heading while the whole cycle's work is
unattributed under the H1 is a documentation-layer defect that must be fixed before the operator reads
it as the release record. (Promotion itself is verified non-destructive: the copy differed from the
original by 10 diff lines, headings only, no content lost.)

## 4. Version / badge surface audit for a v74.0 bump

| Surface | Now | After a v74.0 release | Verdict |
| --- | --- | --- | --- |
| `README.md` version badge | `version-v73.8-green` | `version-v74.0` (badge derives from the first `## ` CHANGELOG heading, which promotion rewrites to the tag) | **STALE NOW**, repaired by PREPARE |
| `compute_badges.sh` output | `version-v73.8-green` | `version-v74.0-green` | same source, same repair |
| `VERSION` file | **absent** (measured: `ls VERSION` → no such file) | nothing to bump; `compute_badges` treats a `VERSION` path as generated if one ever appears | **N/A** |
| `CHANGELOG.md` first `## ` heading | `## helixconstitution-v73.8 — 2026-12-04 — release` | rewritten by PREPARE to the release tag | OK mechanically (see B7 for the empty body) |
| `docs/changelogs/<tag>.md` convention | 29 files, newest `helixconstitution-v73.8.md`; **no** `helixconstitution-v74.0.md` | written by PREPARE (`release_changelog.py --rev HEAD`) | **absent by design** in a dry run — must exist in the release commit |
| `docs/qa/releases/<tag>.md` evidence report | absent | written by the engine at release | absent by design before the run |
| Stray tag `v1.0.0` (+ `docs/changelogs/v1.0.0.md`) | points at `19af0876` (2026-07-24) | unaffected | **§11.4.151 prefix violation in the tag namespace** (an unprefixed release tag). `CM-RELEASE-TAG-CARRY` only inspects `helixconstitution-` tags, so it does not flag it. Historical; never re-tagged (§11.4.113). |

## 5. Verified GREEN (do not re-litigate)

- 8 targets configured and **8 of 8 publishable**; all six token variables present
  (`CODEBERG_GITEA_TOKEN`, `GITFLIC_TOKEN`, `GITHUB_TOKEN_PR_WRITE`, `GITLAB_TOKEN`, `GITVERSE_TOKEN`,
  `M3W_GITEA_TOKEN`) — read by name only, never printed.
- All nine push URLs currently carry `7bb772f0` (R7 exit 0) — §11.4.299 parity holds right now.
- No upstream carries `helixconstitution-v74.0` (R10), so the tagger will not hit
  `already has <tag>` / `never replaced (§11.4.113)`.
- Every PREPARE/validate/tag/push script the engine calls is executable
  (`sync_governance_twins.sh`, `export_docs_formats.sh`, `sync_issues_docs.sh`,
  `update_readme_doc_links.sh`, `run_full_suite.sh`, `update_readme_badges.sh`, `compute_badges.sh`,
  `tag_and_release.sh`, `push_all_upstreams.sh`).
- `CM-RELEASE-TAG-CARRY` PASS (R9).

## 6. Checklist that must be TRUE before the real release fires

1. [ ] **B2 decided**: `--tag helixconstitution-v74.0` is the intended tag, and the operator has recorded
   the v73.9 skip (§11.4.66) — or the release is cut as `helixconstitution-v73.9`.
2. [ ] **B1 half 1**: `docs/qa/release-evidence/retest-latest.json` exists, holds `"rc":0`, names an
   ancestor of the release commit, and no non-generated file changed since (i.e. the retest ran on this
   tree: `run_full_suite.sh --include-heavy` then `--record-retest-evidence <log>`).
3. [ ] **B1 half 2**: `docs/qa/release-evidence/manual-qa-latest.confirmed` exists, human-written, names
   the release commit, with no non-generated change since.
4. [ ] **B6**: `git status --porcelain` empty and no other stream mid-write (§11.4.84 / §11.4.121).
5. [ ] **B4**: `compute_badges.sh --check` exits 0 after PREPARE's badge write and after the release
   commit's settle loop.
6. [ ] **B5**: `run_full_suite.sh --verify-manifest` exits 0 after PREPARE's `--generate-manifest --write`.
7. [ ] **B3**: every one of the 21 `NO-PR` branches has a pull request or a reasoned exemption row.
8. [ ] **B7**: the cycle's entries are moved under a `## ` section so the promoted release entry is not
   empty.
9. [ ] Dry run re-run clean at the fire-time HEAD (`bash scripts/release/release_all.sh --dry-run`), and
   the same run with `--tag` + `--production` reviewed for the phases it does not exercise.
10. [ ] `verify_upstream_parity.sh --repo .` exit 0 **at fire time** (it is 0 now; the tree is moving).

## 7. Honest boundary

Every verdict above is a measurement at HEAD `7bb772f0` with the exact command and exit code shown, or a
reading of the engine's own source with the file and line context quoted. Nothing here was inferred from
the clean dry run: the dry run is green **because** the phases that refuse are not entered in `DO_IT=0`.
The badge and manifest repairs are *mechanised and measured as sufficient* but were **not executed** in
this pass (both write to the tree), so their convergence after PREPARE is `UNCONFIRMED` until the real
run — or a dedicated rehearsal in a scratch clone — proves it.

**No tag was created, nothing was pushed, no release was published, and `config/release.conf` is
unmodified** (measured: `git tag -l | wc -l` still 28, no `*v74*` tag exists, `git status --porcelain
config/release.conf` empty, nothing staged). `CHANGELOG.md` was never written: the promotion rehearsal
ran on a copy under `/tmp`. The only file this audit added is this document. The dirty entries still in
`git status` (`CHANGELOG.pdf`, `GEMINI.pdf`) belong to the parallel export stream, not to this run —
which is precisely finding B6.
