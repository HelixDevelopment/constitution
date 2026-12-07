# Release log — helixconstitution-v73

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:22:02Z |
| Status | active |

## Table of contents

- [Changes by type](#changes-by-type)
  - [Features (1)](#features-1)
  - [Fixes (21)](#fixes-21)
  - [Documentation (5)](#documentation-5)
  - [Tests (2)](#tests-2)
  - [Chores and maintenance (1)](#chores-and-maintenance-1)
  - [Other changes (4)](#other-changes-4)
- [Full commit list (34 commits, newest first)](#full-commit-list-34-commits-newest-first)
- [Verification](#verification)

> Generated from git history by `scripts/release/release_changelog.py` — never typed by hand.

| Field | Value |
| --- | --- |
| Version | `helixconstitution-v73` |
| Commit | `0cb356056efdd343b80d017910b69e03b634e627` |
| Date | 2026-10-31T20:23:38+01:00 |
| Previous release | `helixconstitution-v72.2` |
| Commits in range | 34 |
| Footprint | 265 files changed, 46220 insertions(+), 569 deletions(-) |

## Changes by type

### Features (1)

- **installer**: curl|bash installer, update script, setup prompt, decisions wizard, layout hardening, docs (`a0609ec286`)

### Fixes (21)

- **installer**: validate settings.json strictly on jq and python paths (empty/null/multi-doc/malformed refused, post-merge verification), cap new-file modes at 0644, warn on symlink replacement, refuse directory; tests and mutants (`4d39b88111`)
- **installer**: stat -L mode preserve, umask-respecting new files, python refuses invalid JSON, hard-link snapshot warns instead of refusing; tests with real-JSON fixtures and mutants; docs (`aa013491f1`)
- **deps**: re-pin llmctl and claude_toolkit manifest refs to the recorded gitlinks (a1bf949, 25c4803) (`d585ea457a`)
- **installer**: hard-link containment (mktemp+rename, link-count refusal), ignore ambient HELIX_ACTION_OUT_ROOT, tests for M1/M2/M4/H1/H3 (`ac2bcd11df`)
- **installer**: contain .claude settings writes, remove args-file test seam from production, gate honours flag only (`380e692b20`)
- **extensions**: bound staging pid (A3), recovery docs, honest known limits for experimental engine (`c252eedf65`)
- **installer**: link ownership proofs, root-clarity explicit opt-in, args-file TMPDIR canonical + test seam (`210505f96b`)
- **extensions**: round 11 - remove requires signed state record, signed remove journal, new tests+mutants (`75e0dfe94c`)
- **extensions**: round 10 - remove refuses ids outside the project lock, signed add journal, symlinked shared dirs refused, new tests+mutants (`8e34817a74`)
- **constitution-cmd**: args-file path/inode verification (no traversal delete), stdin removed, register/installer symlink defences, root-clarity no false SKIP (`e7b897cbc3`)
- **extensions**: round 9 - ident-bound remove journal, fstat link/inode checks, realpath sandbox, new mutants (`a89ad0df3c`)
- **constitution-cmd**: add skills/constitution/register.sh (plugin gate invariant 6) + test (`df0525e02e`)
- **gates**: cm_canonical_root_clarity SKIPs on a standalone canon checkout (false FAIL); known failures list for v73 (`bd4d09ca99`)
- **constitution-cmd**: replace heredoc with --args-file (removes delimiter breakout class), residue guard, wiring plan (`dafaabf202`)
- **gates**: CM-KILLPG-PGID-GUARD round 5 - output integrity, shell operand grammar, python decoding, honest gap docs (`5bdc833b65`)
- **gates**: CM-KILLPG-PGID-GUARD round 4 structural rewrite (strings are code-bearing by default) (`180f7efc9e`)
- **gates**: CM-KILLPG-PGID-GUARD review round 2 - structural code tokenizer, shell-string sinks, audited allow marker, alias class (`a2d73b3241`)
- **gates**: CM-KILLPG-PGID-GUARD review round 1 - no name-trusting wrapper exemption, no line-dropping, no tests exclusion (`fe559ba7d8`)
- **gates**: CM-KILLPG-PGID-GUARD and CM-CLI-AGENT-PLUGINS-WIRED baseline failures (`bb0d4cde84`)
- **constitution-cmd**: review round 2 low items - redactor (PEM, URL userinfo, AIza), 4 test gaps, 4 mutants killed (`eb6d6f34a7`)
- **constitution-cmd**: review round 1 - stdin heredoc args (no shell expansion), truncation marker + real rc, bold anchors, ext arg allow-list, redaction, docs, 12 mutants killed (`275e6574a2`)

### Documentation (5)

- release entry for helixconstitution-v73 with verified/provisional/open labelling; README availability no longer placeholder (`0cb356056e`)
- **readme**: add Ask DeepWiki badge to the badge row (`25d81d5dc9`)
- fix review findings (submodules path in inheritance, known limits, extensions update removed, counts, stale rows) (`1f77a65cf0`)
- consistent /constitution status, hedge unverified older-tag claim, current gate behaviour, placeholders marked (`30b56eec83`)
- /constitution implemented, extensions labelled experimental/dormant, orphans linked, mermaid fix, rounds 9-11 notes (`641258902b`)

### Tests (2)

- **layout**: pin revert mutations to pre-hardening commit, no-op mutants reported BROKEN, sliceable suite, TERM-safe cleanup (`cda2971ecd`)
- **install**: fixtures independent of real follow-up prompts; self-guard commit allow-empty (`7e222dcd6e`)

### Chores and maintenance (1)

- set executable bit on six shebang scripts (mode-only) (`e276b41c46`)

### Other changes (4)

- merge: origin/main into installer work (`6683831274`)
- Auto-commit 1793455250188 (`dcb330723b`)
- merge: origin/main into installer work (`9d78ce70d0`)
- merge: origin/main (v72.2) into installer work (`85bc8c3669`)

## Full commit list (34 commits, newest first)

| Commit | Date | Subject |
| --- | --- | --- |
| `0cb356056e` | 2026-10-31 | docs: release entry for helixconstitution-v73 with verified/provisional/open labelling; README availability no longer placeholder |
| `4d39b88111` | 2026-10-31 | fix(installer): validate settings.json strictly on jq and python paths (empty/null/multi-doc/malformed refused, post-merge verification), cap new-file modes at 0644, warn on symlink replacement, refuse directory; tests and mutants |
| `aa013491f1` | 2026-10-31 | fix(installer): stat -L mode preserve, umask-respecting new files, python refuses invalid JSON, hard-link snapshot warns instead of refusing; tests with real-JSON fixtures and mutants; docs |
| `d585ea457a` | 2026-10-31 | fix(deps): re-pin llmctl and claude_toolkit manifest refs to the recorded gitlinks (a1bf949, 25c4803) |
| `e276b41c46` | 2026-10-31 | chore: set executable bit on six shebang scripts (mode-only) |
| `25d81d5dc9` | 2026-10-31 | docs(readme): add Ask DeepWiki badge to the badge row |
| `1f77a65cf0` | 2026-10-31 | docs: fix review findings (submodules path in inheritance, known limits, extensions update removed, counts, stale rows) |
| `ac2bcd11df` | 2026-10-31 | fix(installer): hard-link containment (mktemp+rename, link-count refusal), ignore ambient HELIX_ACTION_OUT_ROOT, tests for M1/M2/M4/H1/H3 |
| `30b56eec83` | 2026-10-31 | docs: consistent /constitution status, hedge unverified older-tag claim, current gate behaviour, placeholders marked |
| `cda2971ecd` | 2026-10-31 | test(layout): pin revert mutations to pre-hardening commit, no-op mutants reported BROKEN, sliceable suite, TERM-safe cleanup |
| `380e692b20` | 2026-10-31 | fix(installer): contain .claude settings writes, remove args-file test seam from production, gate honours flag only |
| `c252eedf65` | 2026-10-31 | fix(extensions): bound staging pid (A3), recovery docs, honest known limits for experimental engine |
| `210505f96b` | 2026-10-31 | fix(installer): link ownership proofs, root-clarity explicit opt-in, args-file TMPDIR canonical + test seam |
| `641258902b` | 2026-10-31 | docs: /constitution implemented, extensions labelled experimental/dormant, orphans linked, mermaid fix, rounds 9-11 notes |
| `7e222dcd6e` | 2026-10-31 | test(install): fixtures independent of real follow-up prompts; self-guard commit allow-empty |
| `75e0dfe94c` | 2026-10-31 | fix(extensions): round 11 - remove requires signed state record, signed remove journal, new tests+mutants |
| `8e34817a74` | 2026-10-31 | fix(extensions): round 10 - remove refuses ids outside the project lock, signed add journal, symlinked shared dirs refused, new tests+mutants |
| `6683831274` | 2026-10-31 | merge: origin/main into installer work |
| `e7b897cbc3` | 2026-10-31 | fix(constitution-cmd): args-file path/inode verification (no traversal delete), stdin removed, register/installer symlink defences, root-clarity no false SKIP |
| `dcb330723b` | 2026-10-31 | Auto-commit 1793455250188 |
| `a89ad0df3c` | 2026-10-31 | fix(extensions): round 9 - ident-bound remove journal, fstat link/inode checks, realpath sandbox, new mutants |
| `df0525e02e` | 2026-10-31 | fix(constitution-cmd): add skills/constitution/register.sh (plugin gate invariant 6) + test |
| `bd4d09ca99` | 2026-10-31 | fix(gates): cm_canonical_root_clarity SKIPs on a standalone canon checkout (false FAIL); known failures list for v73 |
| `9d78ce70d0` | 2026-10-31 | merge: origin/main into installer work |
| `dafaabf202` | 2026-10-31 | fix(constitution-cmd): replace heredoc with --args-file (removes delimiter breakout class), residue guard, wiring plan |
| `5bdc833b65` | 2026-10-31 | fix(gates): CM-KILLPG-PGID-GUARD round 5 - output integrity, shell operand grammar, python decoding, honest gap docs |
| `180f7efc9e` | 2026-10-31 | fix(gates): CM-KILLPG-PGID-GUARD round 4 structural rewrite (strings are code-bearing by default) |
| `a2d73b3241` | 2026-10-31 | fix(gates): CM-KILLPG-PGID-GUARD review round 2 - structural code tokenizer, shell-string sinks, audited allow marker, alias class |
| `fe559ba7d8` | 2026-10-31 | fix(gates): CM-KILLPG-PGID-GUARD review round 1 - no name-trusting wrapper exemption, no line-dropping, no tests exclusion |
| `bb0d4cde84` | 2026-10-31 | fix(gates): CM-KILLPG-PGID-GUARD and CM-CLI-AGENT-PLUGINS-WIRED baseline failures |
| `eb6d6f34a7` | 2026-10-31 | fix(constitution-cmd): review round 2 low items - redactor (PEM, URL userinfo, AIza), 4 test gaps, 4 mutants killed |
| `275e6574a2` | 2026-10-31 | fix(constitution-cmd): review round 1 - stdin heredoc args (no shell expansion), truncation marker + real rc, bold anchors, ext arg allow-list, redaction, docs, 12 mutants killed |
| `85bc8c3669` | 2026-10-31 | merge: origin/main (v72.2) into installer work |
| `a0609ec286` | 2026-10-31 | feat(installer): curl\|bash installer, update script, setup prompt, decisions wizard, layout hardening, docs |

## Verification

Every figure above is reproducible with:

```bash
git rev-parse helixconstitution-v73^{commit}
git log --oneline helixconstitution-v72.2..helixconstitution-v73 | wc -l
git diff --shortstat helixconstitution-v72.2..helixconstitution-v73
python3 scripts/release/release_changelog.py . helixconstitution-v73 --print | diff - docs/changelogs/helixconstitution-v73.md
```
