# Release log — backup/atm1220_r9-held-20261105

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Fixes (10)](#fixes-10)
  - [Documentation (1)](#documentation-1)
  - [Chores and maintenance (4)](#chores-and-maintenance-4)
  - [Other changes (13)](#other-changes-13)
- [Full commit list (28 commits, newest first)](#full-commit-list-28-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `backup/atm1220_r9-held-20261105` |
| Commit | `0558712e3e7c5f0d79aa31df95f4a72e7c3b93ff` |
| Date | 2026-10-14T14:54:42+05:00 |
| Previous release | `helixconstitution-v69` |
| Commits in range | 28 |
| Footprint | 708 files changed, 59568 insertions(+), 14378 deletions(-) |

## Changes by type

### Fixes (10)

- **fastcycle**: T048 round-3 STRUCTURAL baseline redesign — single supervisor (subreaper, PDEATHSIG chain, pidfd signalling, CLOEXEC locks, ledger cleanup) replacing trap/token/proc-scan stop machinery; stop-matrix test; V4R3-1..14 closed (`b61583e387`)
- **fastcycle**: T048 round-3 structural remediation — review_record gate (record-as-pointer, guard table, capability from principals), sampling boundary matrix (single window rule, BLIND loaders), anchor_citations error-site inventory + index checksum, timing/golden/commit-stage test hardening (`ef82977bc8`)
- **fastcycle**: T048 round-2 structural remediation — tokens (atomic ingest, canonical order), sampling (single classifier, instant ordering), review-record binding to batch/change/round/base/head + all-batch coverage, baseline (session-kill, lock, protocol honesty) (`3e8e85556b`)
- **anchors**: recognise bare '### N.M Title' headings (1.1, 2.1), assign 11.4.276 to a group, regenerate constitution_index.yaml (`45df76bec7`)
- **fastcycle**: T048 round-1/2 remediation — timing/golden evidence binding (F-E), anchor_citations v3 + plan_struct causes (F-F2) (`70ae9f819a`)
- **fastcycle**: T048 restart round-1 structural remediation — token ingest, sampling as-of, review-record gate authority, baseline replay, anchor/plan-struct (R3-R8 NO-GO classes) (`30b2dd1648`)
- **hooks**: carrier-strip #35 — bounded-3-pass iterative entity-decode (`a71b1767b4`)
- **hooks**: carrier-strip #34 extended to detector-1 — double-escaped HTML tag FP (`7a422e00d6`)
- **hooks**: carrier-strips #32-#34 — AKIA doc-placeholder + HTML-rendering FPs (`60e1f42107`)
- **hooks**: carrier-strip #31 — ssh:// URL-form git remote email-adjacency FP (`a174007d08`)

### Documentation (1)

- regenerate remaining doc twins (README/CHANGELOG/AGENT_GUARDRAILS/codegraph-Status/owed-gates) (`a398270979`)

### Chores and maintenance (4)

- **fastcycle**: justify SC2016 in commit-stage timer test (precheck gate) (`853fa64f1a`)
- **fastcycle**: justify SC1091 in r1restart golden regression (precheck gate) (`d1bb3bf4ba`)
- **fastcycle**: clear 24 shellcheck findings in round-1 fix delta (pre-review precheck gate) (`fd6785277f`)
- **fastcycle**: clear shellcheck findings in US1 review subject (pre-review precheck gate) (`1634b0353a`)

### Other changes (13)

- fastcycle V4 round 15 (ATM-1220 r9, STRUCTURAL §11.4.276(E)): close the round-8 review -- lock home from the password database, the census closes the assignment/emptying CLASS, every reviewer mutant caught (`0558712e3e`)
- fastcycle V4 round 14b: [R12PARITY-rootsticky] uses /tmp itself, not ${TMPDIR} (`655ff86af2`)
- fastcycle V4 round 14b: state the remote-ACL boundary of the trusted-parent rule (`788f6c0d2d`)
- fastcycle V4 round 14 (scoped follow-up, fresh budget): close the round-7 review -- an ACL grant is never "group-private", the census's 7 escapes, the /tmp lock pre-plant (`acfc314238`)
- fastcycle V4 round 7 (the LAST budget round, §11.4.276): close the round-6 review -- group-private trust, a fail-closed census, every reviewer mutant caught (`33c9697b5b`)
- fastcycle V4 round 6 (STRUCTURAL, §11.4.276(E)): ONE trusted-parent rule, both languages, removal through held fds (`efee315a80`)
- fastcycle V4 round 5 (focused, §11.4.276): never block on a planted name -- one open helper pair, class-wide (`ac99ebaa5f`)
- fastcycle V4 round 4 (STRUCTURAL, §11.4.276(E)): one lease for the state directory (`ab9b607bac`)
- fastcycle V4 round 3 (STRUCTURAL, §11.4.276(E)): report state outlives every decider (`6d0d0eeddd`)
- HELD (local only, DO NOT PUSH): snapshot of all uncommitted constitution work, 2026-10-12 (`4b13814917`)
- fastcycle/review: precheck gate round-6 structural fix (directive parity oracle, gitlink co-pack, test-mode lock) (`511559a240`)
- bootstrap: precheck gate round-5 (severity floor, memory-capped lint, committed-verifier provenance) — LOCAL ONLY pending independent review (`60dddf8bdf`)
- cascade: docs(mistiq-vader): close ATM-1117 round-4 scope + file ATM-1121 follow-up (`ac5d70df75`)

## Full commit list (28 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `0558712e3e` | 2026-10-14 | fastcycle V4 round 15 (ATM-1220 r9, STRUCTURAL §11.4.276(E)): close the round-8 review -- lock home from the password database, the census closes the assignment/emptying CLASS, every reviewer mutant caught |
| `655ff86af2` | 2026-10-14 | fastcycle V4 round 14b: [R12PARITY-rootsticky] uses /tmp itself, not ${TMPDIR} |
| `788f6c0d2d` | 2026-10-14 | fastcycle V4 round 14b: state the remote-ACL boundary of the trusted-parent rule |
| `acfc314238` | 2026-10-13 | fastcycle V4 round 14 (scoped follow-up, fresh budget): close the round-7 review -- an ACL grant is never "group-private", the census's 7 escapes, the /tmp lock pre-plant |
| `33c9697b5b` | 2026-10-13 | fastcycle V4 round 7 (the LAST budget round, §11.4.276): close the round-6 review -- group-private trust, a fail-closed census, every reviewer mutant caught |
| `efee315a80` | 2026-10-13 | fastcycle V4 round 6 (STRUCTURAL, §11.4.276(E)): ONE trusted-parent rule, both languages, removal through held fds |
| `ac99ebaa5f` | 2026-10-13 | fastcycle V4 round 5 (focused, §11.4.276): never block on a planted name -- one open helper pair, class-wide |
| `ab9b607bac` | 2026-10-13 | fastcycle V4 round 4 (STRUCTURAL, §11.4.276(E)): one lease for the state directory |
| `6d0d0eeddd` | 2026-10-12 | fastcycle V4 round 3 (STRUCTURAL, §11.4.276(E)): report state outlives every decider |
| `4b13814917` | 2026-10-12 | HELD (local only, DO NOT PUSH): snapshot of all uncommitted constitution work, 2026-10-12 |
| `511559a240` | 2026-10-09 | fastcycle/review: precheck gate round-6 structural fix (directive parity oracle, gitlink co-pack, test-mode lock) |
| `60dddf8bdf` | 2026-10-09 | bootstrap: precheck gate round-5 (severity floor, memory-capped lint, committed-verifier provenance) — LOCAL ONLY pending independent review |
| `b61583e387` | 2026-10-08 | fix(fastcycle): T048 round-3 STRUCTURAL baseline redesign — single supervisor (subreaper, PDEATHSIG chain, pidfd signalling, CLOEXEC locks, ledger cleanup) replacing trap/token/proc-scan stop machinery; stop-matrix test; V4R3-1..14 closed |
| `853fa64f1a` | 2026-10-08 | chore(fastcycle): justify SC2016 in commit-stage timer test (precheck gate) |
| `ef82977bc8` | 2026-10-08 | fix(fastcycle): T048 round-3 structural remediation — review_record gate (record-as-pointer, guard table, capability from principals), sampling boundary matrix (single window rule, BLIND loaders), anchor_citations error-site inventory + index checksum, timing/golden/commit-stage test hardening |
| `3e8e85556b` | 2026-10-08 | fix(fastcycle): T048 round-2 structural remediation — tokens (atomic ingest, canonical order), sampling (single classifier, instant ordering), review-record binding to batch/change/round/base/head + all-batch coverage, baseline (session-kill, lock, protocol honesty) |
| `d1bb3bf4ba` | 2026-10-08 | chore(fastcycle): justify SC1091 in r1restart golden regression (precheck gate) |
| `45df76bec7` | 2026-10-08 | fix(anchors): recognise bare '### N.M Title' headings (1.1, 2.1), assign 11.4.276 to a group, regenerate constitution_index.yaml |
| `70ae9f819a` | 2026-10-08 | fix(fastcycle): T048 round-1/2 remediation — timing/golden evidence binding (F-E), anchor_citations v3 + plan_struct causes (F-F2) |
| `fd6785277f` | 2026-10-08 | chore(fastcycle): clear 24 shellcheck findings in round-1 fix delta (pre-review precheck gate) |
| `30b2dd1648` | 2026-10-08 | fix(fastcycle): T048 restart round-1 structural remediation — token ingest, sampling as-of, review-record gate authority, baseline replay, anchor/plan-struct (R3-R8 NO-GO classes) |
| `1634b0353a` | 2026-10-08 | chore(fastcycle): clear shellcheck findings in US1 review subject (pre-review precheck gate) |
| `a71b1767b4` | 2026-10-05 | fix(hooks): carrier-strip #35 — bounded-3-pass iterative entity-decode |
| `a398270979` | 2026-10-05 | docs: regenerate remaining doc twins (README/CHANGELOG/AGENT_GUARDRAILS/codegraph-Status/owed-gates) |
| `7a422e00d6` | 2026-10-05 | fix(hooks): carrier-strip #34 extended to detector-1 — double-escaped HTML tag FP |
| `60e1f42107` | 2026-10-05 | fix(hooks): carrier-strips #32-#34 — AKIA doc-placeholder + HTML-rendering FPs |
| `ac5d70df75` | 2026-10-05 | cascade: docs(mistiq-vader): close ATM-1117 round-4 scope + file ATM-1121 follow-up |
| `a174007d08` | 2026-10-05 | fix(hooks): carrier-strip #31 — ssh:// URL-form git remote email-adjacency FP |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse backup/atm1220_r9-held-20261105^{commit}
git log --oneline helixconstitution-v69..backup/atm1220_r9-held-20261105 | wc -l
git diff --shortstat helixconstitution-v69..backup/atm1220_r9-held-20261105
python3 scripts/release/release_changelog.py . backup/atm1220_r9-held-20261105 --print | diff - docs/changelogs/backup_atm1220_r9-held-20261105.md
```
