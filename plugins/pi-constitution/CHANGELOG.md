# pi-constitution — Changelog

All notable changes to the pi-constitution Pi extension are documented here.

Format: [Keep a Changelog](https://keepachangelog.com/)
Types: `Added`, `Changed`, `Fixed`, `Removed`, `Security`

---

## [1.1.0] — Unreleased (plugin.json version 1.1.0; not tagged)

### Fixed

- Detection: the project root is resolved by an ownership-anchored walk-up from `ctx.cwd` (see SPEC.md section 5.3 "Root resolution contract"): the anchor is the nearest ancestor-or-self holding a `.git` entry (file or directory, as Pi itself does; `GIT_CEILING_DIRECTORIES` is honoured), and the root is the nearest directory between `ctx.cwd` and that anchor that holds an OWNED binding (`submodules/constitution` or `constitution/` with the full triad, owned = vendored without its own `.git`, or registered in the anchor's `.gitmodules`); when nothing binds, the root is the anchor; with no anchor it is the normalised `ctx.cwd`. `$HOME` is never read and there is no depth cap. A subdirectory of a consumer project now reports `submodule`/`legacy` for the binding of its repository; a subdirectory of the canon reports `self`; a monorepo package that vendors or registers its own constitution is found before the outer `.git`.
- Behaviour changes (DEFAULT, adjustable, SPEC 5.3.4): a directory holding its own triad no longer stops the walk (D2); when nothing binds, the root is the git anchor (D3); a non-git project with `ctx.cwd` in a subdirectory reports `missing` (D5); an UNOWNED binding at the root (an unregistered clone, e.g. a canon clone beside other folders, or a dotfiles home) reports `missing` instead of `legacy` (D8). The superproject hop (D4) is not implemented.
- A non-string cwd keeps returning `missing` instead of throwing.
- Tests: `root_resolution.test.mjs` checks a decision table of real git layouts against a git oracle (`git rev-parse --show-toplevel`, `git config -f .gitmodules`) and the shipped code, with HOME, TMPDIR and `GIT_CEILING_DIRECTORIES` pinned to a sandbox and invariance runs under any HOME/TMPDIR; `detect.test.mjs` is hermetic the same way and records its retired cases with a reason; `detect_mutation.test.mjs` runs every mutant against both suites and records retired and equivalent mutants with a reason. Every test file scrubs `GIT_DIR`/`GIT_WORK_TREE`/`GIT_CONFIG*` etc. The `plugin.json` version is aligned to 1.1.0.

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
