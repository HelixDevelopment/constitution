# pi-constitution — Changelog

All notable changes to the pi-constitution Pi extension are documented here.

Format: [Keep a Changelog](https://keepachangelog.com/)
Types: `Added`, `Changed`, `Fixed`, `Removed`, `Security`

---

## [Unreleased]

### Fixed

- Detection resolves the project root by walking up from `ctx.cwd` (lexically normalised): the walk stops at the first directory (nearest first) that holds a `.git` entry (file or directory), holds the full canonical triad (`Constitution.md`, `CLAUDE.md`, `AGENTS.md`) itself, or binds the constitution (`submodules/constitution` or `constitution/`, either one holding the full triad). A binder counts when it is the start directory, has its own `.git`, or has a `.git` in an ancestor strictly below `$HOME` (within 16 levels); a directory named `submodules` is never itself a legacy binder. At most 16 levels, never above `$HOME` (a `.git` AT `$HOME`, e.g. a dotfiles repo, never counts), `..` and `.` segments are collapsed lexically; falls back to the normalised `ctx.cwd`. Limits: a non-git project with `ctx.cwd` in a subdirectory reports `missing` (start Pi at the project root, or `git init`); a git umbrella folder that holds a canon clone beside other folders cannot be told apart from a monorepo package and reports `legacy`. A subdirectory of the canon now reports `self`; a monorepo package that binds its own constitution is found before the outer `.git`; a plain parent folder holding a canon checkout (e.g. `~/Projects`) and a `submodules/` directory are not mistaken for a binding.
- With no usable `$HOME` (unset, empty, `/`, or a relative path) there is no walk-up at all: the start directory itself is the root (a dotfiles `.git` at the real home can then never make `~/Projects` a binder).
- A non-string cwd keeps returning `missing` instead of throwing.
- `detect.test.mjs` has 47 cases (was 11; class tables j23 HOME kinds, j24 every return statement x normalised/unnormalised start, j25 directory names around `submodules`, j10 every non-string cwd kind), reports PASS, SKIP and FAIL separately, scrubs `GIT_DIR`/`GIT_WORK_TREE`/`GIT_CONFIG*` etc. so it can never write into a foreign repository, and no longer depends on `$TMPDIR` ancestry; test `h` no longer compares a checkout with itself or with another checkout; `detect_mutation.test.mjs` is a paired mutation check (53 distinct mutations incl. reviewer N1-N8 and C8/C13/C14, the four HOME-guard mutants G1-G4 and one scrub mutant per git-env variable of the test file itself; registered as a heavy entry in `config/full_suite_manifest.tsv`; reviewer mutant C5 is equivalent by construction after the HOME guard and is documented in the file). The `plugin.json` version is aligned to 1.1.0.

---

## [1.0.0] — 2026-11-25

### Added

- `pi-constitution` Pi extension (schema `pi.extension.v1`)
- `session_start` hook: audits Constitution submodule, governance files, mandate sections
- `tool_call` hook: peer-gates Constitution-relevant bash commands via typed collab packets
- `pi-constitution-doctor` custom tool: on-demand full governance audit with structured result
- Typed collaboration packets: `pi-constitution.collab_question.v1` / `collab_answer.v1`
- Deterministic triage-error codes:
  - `constitution_submodule_missing`
  - `constitution_governance_file_missing`
  - `constitution_mandate_section_missing`
  - `constitution_pointer_stale` (reserved)
- Shame-compatible status via `ctx.ui.setStatus("constitution", ...)` from validated data
- `pi-constitution.audit` and `pi-constitution.triage` custom messages to session transcript
- `plugin.json` manifest, full documentation suite (README, SPEC, INSTALL, USAGE, GOVERNANCE, TROUBLESHOOTING)

### Changed

- Tool name renamed from `pi-constitution:doctor` to `pi-constitution-doctor` (providers reject colons in tool names)

### Governance

- Plugin maintained inside the Constitution submodule per §11.4.26 / §11.4.28 / §11.4.31
- Initial commits (`6e48cb7c`, `273ee624`) pushed to all 10 Constitution remotes before merge to `main` (`ecfb6339`)
- Consuming project (helix/player) submodule pointer bumped to `ecfb6339` in `cf960b7`

---

## [Unreleased]

Nothing yet.

---

## Upgrade notes

### v1.0.0

- Tool name changed from `pi-constitution:doctor` to `pi-constitution-doctor`. Any scripts or configs referencing the old name must be updated.
- No breaking changes to the audit output format or triage codes.
