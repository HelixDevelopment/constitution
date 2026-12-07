# Verification evidence — `scripts/setup.sh` + `scripts/install.sh` (CON-614)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-03T20:10:00Z |
| Status | active |
| Item | CON-614 |
| Tree verified | worktree `wt-setup`, branch `feat/setup-sh`, HEAD `f720680d`, merged to `main` as `7503b594` |
| Reviewer | independent agent (did not write the code) |
| Method | own fixtures, own mutations, live before/after contrast, two full suite runs |

## Table of contents

- [C1 (CRITICAL, data loss) — `--ref` rollback must never delete a pre-existing repository](#c1-critical-data-loss---ref-rollback-must-never-delete-a-pre-existing-repository)
- [I1 — identity is checked on content that SETUP ITSELF brings in](#i1-identity-is-checked-on-content-that-setup-itself-brings-in)
- [I2 — a marker block whose `@` pointer dangles does not count as inheriting](#i2-a-marker-block-whose-pointer-dangles-does-not-count-as-inheriting)
- [I3 — a standalone nested clone is updated but never staged](#i3-a-standalone-nested-clone-is-updated-but-never-staged)
- [I4 — the codegraph step no longer claims completion it did not observe](#i4-the-codegraph-step-no-longer-claims-completion-it-did-not-observe)
- [Suite results](#suite-results)
- [Residuals (carried as follow-ups)](#residuals-carried-as-follow-ups)
- [Verdict](#verdict)


## C1 (CRITICAL, data loss) — `--ref` rollback must never delete a pre-existing repository

Mechanism: `git submodule add` prints `Adding existing repo at 'submodules/constitution' to the index` (it
clones nothing), setup set `ADDED=1`, and the rollback then ran `submodule deinit -f`, `git rm -f` and
`rm -rf .git/modules/<rel>` — destroying committed AND uncommitted files while claiming "nothing was installed".

| | BEFORE (`17f2f9a0`) | AFTER (`c5323181`) |
| --- | --- | --- |
| message | `✓ added submodules/constitution` then `✗ ref 'does-not-exist' does not exist … nothing was installed` | `✗ submodules/constitution already exists in the project and is not the Helix Constitution: setup will not add a submodule over it and did not touch it; nothing was changed` |
| exit | 1 | 3 (refused before any add) |
| directory | **GONE** | EXISTS |
| own `.git` | **GONE** | YES |
| committed file | **GONE** | `PRECIOUS committed` |
| untracked file | **GONE** | `PRECIOUS uncommitted` |
| `.gitmodules` | absent | absent (untouched) |

## I1 — identity is checked on content that SETUP ITSELF brings in

- Foreign bare repo served over `file://` (no Helix marker, its `scripts/setup.sh` appends to a marker file):
  `✗ the content at submodules/constitution (cloned from file:///…/foreign.git) is not the Helix Constitution
  … none of its scripts was run` → `✗ the install was undone`, **exit 3**, foreign marker **ABSENT**, path gone.
- Declared-but-uninitialised submodule (`submodule deinit -f`): `✗ … (initialised from its .gitmodules URL) is
  not the Helix Constitution` → `✗ the initialisation was undone`, **exit 3**, declaration kept.

## I2 — a marker block whose `@` pointer dangles does not count as inheriting

```
DANGLING-in-block   rc=1 (expected 1)     RESOLVING-in-block rc=0 (expected 0)
DANGLING-@-line     rc=1 (expected 1)     EMPTY-block       rc=1 (expected 1)
```
End-to-end: a stale block is replaced — `✓ CLAUDE.md: a STALE inheritance block (its pointer did not resolve
to submodules/constitution) was replaced by a correct one at the top` → `SETUP VERDICT: OK`.
Residual: `hs_has_inherit` does not strip backticks, so a hand-written carrier in the guide's backticked prose
style is a false negative (generated carriers are unaffected).

## I3 — a standalone nested clone is updated but never staged

```
AFTER (c5323181): behind the latest upstream: be17225 -> bb446a8
  submodules/constitution is a standalone clone, not a registered submodule (.gitmodules does not declare it):
  it was updated, its gitlink was NOT staged        EXIT: 0
  gitlinks staged: []      control BEFORE (17f2f9a0): gitlinks staged: [submodules/constitution]
```

## I4 — the codegraph step no longer claims completion it did not observe

```
642: hs_say "  running: bash $cg --project $root --wait $op"
643: hs_to "$to" bash "$cg" --project "$root" --wait "$op" </dev/null || rc=$?
646: hs_warn "$label: gave up WAITING after ${to}s (--index-timeout); a detached bulk indexer may still be
     running and its result was NOT verified …; not claimed finished"
1080: hs_warn "lumen index NOT started: a detached codegraph indexer is still running (…)"
```
Success is claimed only on writer exit 0. Residuals: no capability probe of the writer's `--wait` (an older
submodule writer that silently detaches would still be reported "finished"), and the failure message
enumerates exits 1/3/5/6/7/8 but not 2/4.

## Suite results

```
run1: setup-script: PASS 570 FAIL 2   EXIT=1
run2: setup-script: PASS 570 FAIL 2   EXIT=1     (identical, deterministic)
FAIL t22 real run: exit is exactly 0 (expected [0] got [5])
FAIL t22 exit 0 without verdict OK
```
Both failures are `t22` running the REAL hook installer, whose `post_update_hook.sh` fails three gates that
**already fail in that worktree**: `CM-HELIX-DEPS-MANIFEST-PRESENT: BLIND (exit 2)`,
`CM-PR-DELIVERY-ACCOUNT-NAME-FREE: FAIL — account appears in CHANGELOG.md:17`,
`CM-FULL-SUITE-MANIFEST-COMPLETE: FAIL`. Round 4 touched none of them
(`git diff --name-only 17f2f9a0..HEAD -- scripts/gates config/full_suite_manifest.tsv CHANGELOG.md` → 0 lines).
Setup correctly reports FAILED and exits 5 — the assertions are honest, not a regression.

## Residuals (carried as follow-ups)

1. An **empty** leftover directory at `submodules/constitution` also refuses install (`[ -e ]` guard) —
   fail-closed, no data loss, recoverable with `rmdir` (`source-defect`, minor).
2. I4 residuals above; plus `hs_sub_update` looks the URL up with the path as the .gitmodules SECTION name,
   so `protocol.file.allow=always` is not added when name ≠ path (a local `file://` init then fails).

## Verdict

**GO.** No critical or important `source-defect` remained. Landed as merge commit `7503b594`.
