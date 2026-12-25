# Rollout

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-10-18 |
| Last modified | 2026-12-25T00:00:00Z |
| Status | active |
| Stage | Action | Go/no-go |
| --- | --- | --- |
| 0 | Land the generated layer + validators (this delivery) | structure/behavior/submodule PASS, matrix 20/20 |
| 1 | Consumers keep `HELIX_CONSTITUTION_MODE=monolith` for one cycle | no consumer breakage reported |
| 2 | Flip new sessions to `progressive` (default) | the token measurement completes and passes |
| 3 | Remove the monolith preload from consumer agent configs | one full cycle with no rule-loading failure |

Rollback at any stage: `HELIX_CONSTITUTION_MODE=monolith`.

## Consumer forms (context-efficiency WP12)

A consumer project imports the constitution in one of two forms (`scripts/context/consumer_mode.sh`, guide `docs/scripts/consumer_mode.md`):

| Form | Import line in the consumer's `CLAUDE.md` | When it is safe |
| --- | --- | --- |
| thin | `@submodules/constitution/CLAUDE.md` (legacy layout: `@constitution/CLAUDE.md`) | while the constitution's `CLAUDE.md` is still the full text (`config/carrier_forms.tsv` form `full`), or when the context hooks are registered in the project's `.claude/settings*.json` (SessionStart and PreToolUse) |
| pin-full | `@submodules/constitution/carriers/full/CLAUDE.full.md`, under the heading `## INHERITED FROM <path>/CLAUDE.md` | always: the full carrier text is loaded whatever form the constitution's `CLAUDE.md` takes |

Steps for a consumer: `consumer_mode.sh check --root <project>` (read-only, exit 1 and the fix command when unsafe); `pin-full` (backup under the git directory, byte-exact, refuses a missing full text); `opt-in` (back to thin; refused unless the hooks are registered and `--live-evidence <file>` holds a line starting `HELIX-CTX ACTIVE` from a real session); `undo` (restores the backup, refuses when the file changed after the operation). `setup.sh`, `install_constitution.sh` and `update.sh` accept the pinned import: they neither flag, prepend nor replace it.

Release note: a consumer that updates the constitution WITHOUT running our scripts (no `update.sh`, no hook) is not checked by us; it relies only on the first-line status check of the loaded carrier, and whether a model acts on it is model-dependent (not measured). Nothing flips with this work package: all four carriers stay `full`.

Not done here: pinning every consumer checkout on this host (each project changes its own `CLAUDE.md` through its own pull request); the hook marker defaults to `scripts/context/hooks/` until the WP10 hooks exist; no live agent session produced a `HELIX-CTX ACTIVE` line.
