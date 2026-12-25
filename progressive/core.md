# Helix Constitution — L0 core

Generated from Constitution.md by scripts/context/build_layers.py; do not edit. Always loaded. It holds the rules that apply on every turn and pointers to the rest.

## Status check

A line starting `HELIX-CTX ACTIVE` must be present in this context. Without it, read the full carrier before any edit and take no high-risk action (push, tag, delete, deploy, credential use).

Any status other than `HELIX-CTX ACTIVE` or `HELIX-CTX MONOLITH` counts as not active. If the line says routing is down, high-risk actions are blocked.

## Always-on rules

- **Anti-bluff evidence** (§11.4): **Operative rule:** the bar for shipping is not "tests pass" but
**"users can use the feature."** Every PASS in this codebase MUST
carry positive evidence captured during execution that the feature
works for the end user. Metadata-only PASS, configuration-only PASS,
"absence-of-error" PASS, and grep-based PASS without runtime
evidence are all critical defects regardless of how green the
summary line looks.
- **No guessing** (§11.4.6): Tests, gates, status reports, closure narratives, commit messages,
and any operator-facing text MUST NOT use words like `likely`,
`probably`, `maybe`, `might`, `possibly`, `presumably`, `seems`,
`appears to`, `guess`, `seemingly`, `apparently`, `perhaps`,
`supposedly`, `conjectured`, or their synonyms when describing
CAUSES of test failures, system behaviour, or fix effectiveness.
- **Credentials** (§11.4.10): All credentials, secrets, API tokens, passwords, phone numbers,
OAuth refresh tokens, signing keys, encryption keys, and any other
authentication-or-authorization-bearing data used by test scripts,
build automation, or any project tooling MUST be handled per the
following rules without exception: […] 1. **No tracked-file storage.** Credentials NEVER live in any file
   that git tracks. Placeholder templates with `<replace ...>` or
   `EXAMPLE_VALUE_DO_NOT_USE` placeholders ARE allowed in `.example`
   files committed to show operators what keys to populate. […] [governed by §11.4.303, §11.4.10.A: where this card and that anchor differ, that anchor governs]
- **No force-push** (§11.4.113): **The mandate — force-push is STRICTLY FORBIDDEN, with NO exception.** Any force-push — `git push --force`, `git push --force-with-lease`, `git push +<ref>`, or any history-rewriting operation that overwrites a remote ref non-fast-forward — is forbidden against every repository this Constitution governs (every consuming project's main repo, this constitution submodule, every owned submodule, every nested submodule, every upstream of each).
- **No silent removal** (§11.4.122): The question MUST be posed through the platform's interactive clarification mechanism per §11.4.66 (`AskUserQuestion` on Claude Code; the documented interactive prompt on other runtimes) — NEVER a free-text "should I remove X?" buried in narrative, NEVER a silent removal justified post-hoc, NEVER an autonomous removal decision.
- **Independent review** (§11.4.142): EVERY change made to ANY repository this Constitution governs — without exception — MUST pass through an INDEPENDENT code-review step BEFORE it is accepted, committed, or built.
- **No CI/CD** (§11.4.156): Every repository this Constitution governs — the main repo, this constitution submodule, and every owned + nested submodule we author and push — MUST ship with ALL server-side CI/CD automation DISABLED.
- **Destructive paths** (§11.4.287): no agent, script, hook, test or subagent may recursively delete, re-permission or sync-delete the filesystem root, a system directory, /home, a home directory, an ancestor of it or a protected child of it
- **Work on main** (§11.4.288): **(A) Scope: all work, current and future, in every own repository, recursively.** Every change to an own repository (code, tests, gates, documents, configuration, governance text, generated artefacts that are tracked) is made on `main` and lands on `main`.
- **Reproduce first** (§11.4.292): **(A) THE RULE — reproduce first, live.** For every issue being fixed (Type `Bug`, and any `Task` or `Feature` whose closure claims that a defect was removed), the FIRST work act is to reproduce the reported symptom LIVE and to record the reproduction (clause (C)).
- **Live evidence only** (§11.4.289): Doubles are forbidden as the source of any PASS, verification or validation claim outside unit tests.
- **Host safety** (§12): Every script, test, helper, and AI agent governed by this
Constitution MUST respect host-session safety.

## Where the rest lives

- L1 index (every anchor id, grouped, with trigger words): `progressive/index.md`.
- L2 cards (one verbatim operative excerpt per anchor): `progressive/cards.json`.
- L3 full rule text: `progressive/rules/<id>.md`, or `load_rule("<id>")` on the local MCP server, or `Constitution.md`.
- A card never satisfies a high-risk check: read the full rule (L3) before a high-risk action.
