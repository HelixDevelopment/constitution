# pi-constitution — Changelog

All notable changes to the pi-constitution Pi extension are documented here.

Format: [Keep a Changelog](https://keepachangelog.com/)
Types: `Added`, `Changed`, `Fixed`, `Removed`, `Security`

---

## [1.1.0] — Unreleased (plugin.json version 1.1.0; not tagged)

### Fixed

- Detection: the project root is now resolved by an ownership-anchored walk-up from `ctx.cwd`, specified in SPEC.md section 5.3 "Root resolution contract" (the single source; not restated here). Effect: a subdirectory of a consumer project reports `submodule`/`legacy` for the binding of its repository; a subdirectory of the canon reports `self`; a monorepo package that vendors or registers its own constitution is found before the outer `.git`; `$HOME` is never read and there is no depth cap.
- Behaviour changes (DEFAULT, adjustable, SPEC 5.3.4): a directory holding its own triad no longer stops the walk (D2); when nothing binds, the root is the git anchor (D3); a non-git project with `ctx.cwd` in a subdirectory reports `missing` (D5); an UNOWNED binding at the root (an unregistered clone, e.g. a canon clone beside other folders, or a dotfiles home) reports `missing` instead of `legacy` (D8). The superproject hop (D4) is not implemented. Ownership of a binding is asked of git about its physical path (SPEC 5.3.3 item 5): it is owned when git names the anchor's repository for it (vendored), or when it is its own repository directly below the anchor, the anchor's index holds a gitlink at its path and git's submodule configuration (a port of git's `submodule-config.c`) maps that path (submodule). A binding inside a nested, unregistered or embedded bare repository, reached through a symlink outside the work tree, or inside a `.git` directory reports `missing`; so does a binding vendored inside a registered submodule (D9, kept by operator decision 2026-12-08). The cwd is resolved by realpath(3) before the walk (decision G3, operator decision 2026-12-08; SPEC 5.3.3 item 1): a cwd spelled through a symlink is followed to its physical path, `..` after a symlink names the parent of the link's target, and the reported root and binding paths are physical paths (before, the walk used the spelling and could report a binding of the directory holding the link: test `j6c`). A cwd realpath cannot resolve (it does not exist, a dangling symlink) reports `missing` with evidence `cwdUnresolved`. A cwd that git refuses (a bare repository between the cwd and the anchor, a cwd inside a `.git` directory, dubious ownership, a cwd that is a regular file) reports `missing` (SPEC 5.3.3 item 6). The shipped io adapter resolves paths with `fs.realpathSync.native`: Node's `fs.realpathSync` removes `..` lexically before it follows symlinks (test `k15`). The `self` check reads git's answer, not a `.git` entry, unless git cannot be started.
- A non-string cwd keeps returning `missing` instead of throwing.
- Tests: `root_resolution.test.mjs` checks a decision table of real git layouts against a git oracle (`root_resolution_oracle.mjs`: `git rev-parse --show-toplevel [--absolute-git-dir]`, `git config -f .gitmodules`, `git ls-files --stage`, `git submodule--helper status`) and the shipped code, with HOME, TMPDIR and `GIT_CEILING_DIRECTORIES` pinned to a sandbox and invariance runs under any HOME/TMPDIR; `root_resolution_differential.test.mjs` generates `.gitmodules` texts (parser corpus A1, submodule-semantics corpus A2) and filesystem layouts (corpus B) and compares each with git, failing any case where the shipped code reports a binding or a mapped path git does not; `detect.test.mjs` is hermetic the same way and records its retired cases with a reason; `detect_mutation.test.mjs` runs every mutant against all three suites and records retired and equivalent mutants with a reason. Every test file scrubs `GIT_DIR`/`GIT_WORK_TREE`/`GIT_CONFIG*` etc. The `plugin.json` version is aligned to 1.1.0.

### Security

- Every git process of the detection region runs with `-c safe.bareRepository=explicit -c core.fsmonitor=false` and an environment that keeps only `GIT_CEILING_DIRECTORIES` and `GIT_DISCOVERY_ACROSS_FILESYSTEM` of the `GIT_*` variables (SPEC 5.3.3, "How git is asked"). The audit's bound HEAD is read through the same seam (`HEAD^{commit}`), so a bare repository planted at the binding or an exported `GIT_DIR` can no longer forge the reported HEAD (review r3 F1).
- The git environment also sets `GIT_NO_LAZY_FETCH=1`: in a partial clone, reading the HEAD commit or a sparse index no longer fetches a missing object from the promisor remote, which ran the command the repository's configuration names (`remote.<name>.uploadpack`). Which git versions honour the variable is UNCONFIRMED: git 2.53.0 and a git 2.43.0 build were measured to honour it (review r5 NEW-A; corrected by review r6 DOC-1, which measured the 2.43.0 build).
- A vendored binding is not owned when the anchor's index holds a gitlink at its path or at a parent directory (an uninitialised submodule slot), and a gitlink's path is read exactly (everything after the entry's first tab); before, a plain triad planted in a submodule slot, or a gitlink whose path ended in a tab and the binding path, could bind (review r5 NEW-B, NEW-C). An anchor index git cannot read now makes a vendored binding `missing` (SPEC 5.3.3, known limits).
- The slot question is asked once per slot path and read bounded: the io adapter reads at most the first 64 KiB of git's answer and then stops that git process. Before, one answer listed every index entry below the binding's top-level directory, and with enough tracked files below that directory (the real canon's index holds 13,992 paths) it overflowed the adapter's 1 MiB buffer, so the real canon vendored as a plain directory read `missing` with the advice to run `git submodule update --init` (review r6 NEW-F, a regression of round 5). The question also uses `ls-files --sparse` with `sparse.expectFilesOutsideOfPatterns=true`, and a sparse-index directory that covers the binding counts as a slot; before, with that directory's tree object absent, git printed nothing and the binding bound (review r6 NEW-G). An unmerged gitlink at a slot path is a slot (review r6 NEW-H).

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
