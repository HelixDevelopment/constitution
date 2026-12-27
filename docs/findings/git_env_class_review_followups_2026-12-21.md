# Git-env class (CON-402) — owed follow-ups from review round 2 (2026-12-21)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-21 |
| Last modified | 2026-12-27T18:30:00Z |
| Status | placeholder items open; none is a tracked workable item yet |

Review of branch `task/v74-git-env-class` (protocol v2, round 2, verdict GO-with-follow-ups, all findings minor-class under §11.4.276(G.2)). Report: `/mnt/DATA7TB/claude-tmp/reviews/gitenv_r2/report.md`. The ids below are `CON-PENDING-*` placeholders used as `Roadmap-Item:` trailers; filing them in the tracker is owed (§11.4.197). R2-2 (stray-path content check now requires exactly empty content, with a test) and R2-3 (r8 evidence README header) were fixed in the landing change.

**Landing condition (R2-5).** The full `scripts/gates/cm_host_limits_derived_mutation_test.sh` run by the author was still running at landing; its rc is UNCONFIRMED. Evidence at landing is the targeted subset: the G-3 real-harness killed/survived pair, `tests/test_git_env_class.sh` (217/0/1 before the stray-path change), and the pre-grammar mutants (40/0). Any SURVIVED in the full run reopens the item.

## CON-PENDING-GIT-ENV-SOURCED-DATA (R2-1, source-defect of the census gate, minor)

Scoped data still trusts any git-bearing text with no line-1 shebang and no exec bit inside the five evidence roots: sourced files, a later git edit without a shebang, `*.sh.in`, a line-2 or BOM shebang. The same hole exists for every DATA_EXT name (a sourced `.conf` passes on main). Fix class-wide: a shell file whose `.`/`source` target resolves to a data-classified tracked file makes that file judged as shell.

## CON-PENDING-GIT-ENV-R2-4 (test-instrumentation, pre-existing, minor)

G38 proves `git_env` only at the `ls-files` site; dropping the environment at `cat-file --batch`, the exemption diff, or `git show <base-ref>` survives on the branch and on main. Add G38 variants with `--base-ref` and an exemption fixture, each with `GIT_CONFIG_PARAMETERS`.

## CON-PENDING-GIT-ENV-R2-5 (test-instrumentation, minor)

Record the full `cm_host_limits_derived_mutation_test.sh` rc (`hl_mut.rc` under `/mnt/DATA7TB/claude-tmp/reviews/gitenv_author2/`) when the background run ends; a SURVIVED reopens the item.

## CON-PENDING-GIT-ENV-STRAY-NORM (process-doc, nit)

The three empty stray root `paired_*.norm` files should be removed rather than special-cased by exact path.

Closed: the files were removed (CON-PENDING-CLEANUP-2026-12-16) and the exact-path exception was deleted from the census with its fixtures.

## CON-PENDING-GIT-ENV-TS-FORM (carried F4, minor)

`pi-constitution.ts` reason misfit in the exemption row (the row text now admits it).

## CON-PENDING-GIT-ENV-CENSUS-SEAM (carried, minor)

The census seam: CON-653 cannot close until the census runs at a seam.

## CON-PENDING-GIT-ENV-B4-TMPDIR (carried B4, minor)

Cross-device TMPDIR fragility of the B4 behavioural members (TMPDIR on another filesystem).
