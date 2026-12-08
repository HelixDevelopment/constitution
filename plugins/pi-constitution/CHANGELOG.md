# pi-constitution — Changelog

All notable changes to the pi-constitution Pi extension are documented here.

Format: [Keep a Changelog](https://keepachangelog.com/)
Types: `Added`, `Changed`, `Fixed`, `Removed`, `Security`

---

## [1.1.0] — Unreleased (plugin.json version 1.1.0; not tagged)

### Fixed

- Detection: the project root is now resolved by an ownership-anchored walk-up from `ctx.cwd`, specified in SPEC.md section 5.3 "Root resolution contract" (the single source; not restated here). Effect: a subdirectory of a consumer project reports `submodule`/`legacy` for the binding of its repository; a subdirectory of the canon reports `self`; a monorepo package that vendors or registers its own constitution is found before the outer `.git`; `$HOME` is never read and there is no depth cap.
- Behaviour changes (DEFAULT, adjustable, SPEC 5.3.4): a directory holding its own triad no longer stops the walk (D2); when nothing binds, the root is the git anchor (D3); a non-git project with `ctx.cwd` in a subdirectory reports `missing` (D5); an UNOWNED binding at the root (an unregistered clone, e.g. a canon clone beside other folders, or a dotfiles home) reports `missing` instead of `legacy` (D8). The superproject hop (D4) is not implemented. Ownership of a binding is decided by git's facts about its physical path (SPEC 5.3.3 item 5): it is owned only when the anchor itself is its nearest `.git` holder (vendored), or when it holds its own `.git`, sits directly in the anchor's work tree and is registered in `.gitmodules` as git's own parser reads the file (submodule). A binding inside a nested or unregistered repository, reached through a symlink outside the work tree, or inside a `.git` directory reports `missing`; so does a binding vendored inside a registered submodule (D9, pending operator decision). `.gitmodules` text that git rejects as a whole registers nothing. A dangling `.git` symlink is no `.git` entry, as in Pi 1.8.0 and git, both for the anchor and for the `self` check's structural fallback.
- A non-string cwd keeps returning `missing` instead of throwing.
- Tests: `root_resolution.test.mjs` checks a decision table of real git layouts against a git oracle (`root_resolution_oracle.mjs`: `git rev-parse --show-toplevel`, `git config -f .gitmodules`) and the shipped code, with HOME, TMPDIR and `GIT_CEILING_DIRECTORIES` pinned to a sandbox and invariance runs under any HOME/TMPDIR; `root_resolution_differential.test.mjs` generates `.gitmodules` texts and filesystem layouts and compares each with git, failing any case where the shipped code reports a binding git does not own; `detect.test.mjs` is hermetic the same way and records its retired cases with a reason; `detect_mutation.test.mjs` runs every mutant against all three suites and records retired and equivalent mutants with a reason. Every test file scrubs `GIT_DIR`/`GIT_WORK_TREE`/`GIT_CONFIG*` etc. The `plugin.json` version is aligned to 1.1.0.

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
