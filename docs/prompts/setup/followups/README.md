# Setup follow-up briefs — index

**Revision:** 1
**Last modified:** 2026-12-04T18:17:23Z

Index of every Markdown document under `docs/prompts/setup/followups/`. This file exists so that no
document below is an orphan: the parent prompt (`docs/prompts/setup/latest.md`) links this directory,
and a directory link resolves to its `README.md` (§11.4.212 — no document may be unreachable from the
README).

These are agent prompt templates run in order after a setup or update run, not prose documents: each
carries YAML frontmatter and no H1. The titles below are each file's own `title:` frontmatter value,
and the ordering is the order the files are numbered to run in — nothing here is invented.

**3 documents.**

- [Verify the constitution incorporation (read-only)](01_verify_incorporation.md) — `requires_previous_success: true`
- [Decision layer (Jev) — optional, opt-in, shadow mode only](02_wire_decision_layer_optional.md) — `requires_previous_success: true`
- [Final report](03_final_report.md) — `requires_previous_success: false`
