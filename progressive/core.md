# Helix Constitution — L0 core

Generated from Constitution.md by scripts/context/build_layers.py; do not edit. Always loaded. It holds the rules that apply on every turn and pointers to the rest.

## Status check

A line starting `HELIX-CTX ACTIVE` or `HELIX-CTX MONOLITH` must be present in this context. Without one of them, read the full carrier before any edit and take no high-risk action (push, tag, delete, deploy, credential use).

Any other status, or a line saying routing is down, counts as not active: high-risk actions are blocked.

## Always-on rules

- **Anti-bluff evidence** (§11.4): **Operative rule:** the bar for shipping is not "tests pass" but
**"users can use the feature."** Every PASS in this codebase MUST
carry positive evidence captured during execution that the feature
works for the end user. Metadata-only PASS, configuration-only PASS,
"absence-of-error" PASS, and grep-based PASS without runtime
evidence are all critical defects regardless of how green the
summary line looks.
- **No guessing** (§11.4.6): MUST NOT use words like `likely`,
`probably`, `maybe`, `might`, `possibly`, `presumably`, `seems`,
`appears to`, `guess`, `seemingly`, `apparently`, `perhaps`,
`supposedly`, `conjectured`, or their synonyms when describing
CAUSES of test failures, system behaviour, or fix effectiveness. […] **Prove the cause** with captured forensic evidence […] **Explicitly mark UNCONFIRMED + PENDING_FORENSICS** with a
   tracked-task ID for follow-up.
- **Credentials (see also §11.4.303)** (§11.4.10): Credentials or any secret and sensitive data MUST NOT leak! […] **No tracked-file storage.** Credentials NEVER live in any file
   that git tracks. […] **No echo / no log.** Test scripts MUST NEVER print, log, or
   include credentials in error paths, stack traces, screen
   recordings, or output artifacts. […] **Rotation on suspected leak.** Rotate at provider, update local
   files, audit captured artifacts.
- **Investigate before fixing** (§11.4.102): the agent MUST activate the structured root-cause-investigation skill […] **Iron Law: NO FIXES WITHOUT ROOT CAUSE INVESTIGATION FIRST.**
- **No force-push** (§11.4.113): **The mandate — force-push is STRICTLY FORBIDDEN, with NO exception.** Any force-push — `git push --force`, `git push --force-with-lease`, `git push +<ref>`, or any history-rewriting operation that overwrites a remote ref non-fast-forward — is forbidden against every repository this Constitution governs (every consuming project's main repo, this constitution submodule, every owned submodule, every nested submodule, every upstream of each).
- **No silent removal** (§11.4.122): No application, system component, service, package, feature, driver, module, library, prebuilt asset, or any other already-existing capability of the existing codebase / shipped System may be removed […] WITHOUT FIRST interactively asking the operator and receiving an EXPLICIT keep-or-remove decision. […] NEVER a silent removal justified post-hoc, NEVER an autonomous removal decision
- **Independent review** (§11.4.142): EVERY change made to ANY repository this Constitution governs — without exception — MUST pass through an INDEPENDENT code-review step BEFORE it is accepted, committed, or built.
- **No CI/CD** (§11.4.156): Every repository this Constitution governs — the main repo, this constitution submodule, and every owned + nested submodule we author and push — MUST ship with ALL server-side CI/CD automation DISABLED.
- **Destructive paths** (§11.4.287): no agent, script, hook, test or subagent may recursively delete, re-permission or sync-delete the filesystem root, a system directory, /home, a home directory, an ancestor of it or a protected child of it
- **Work on main** (§11.4.288): **(A) Scope: all work, current and future, in every own repository, recursively.** Every change to an own repository (code, tests, gates, documents, configuration, governance text, generated artefacts that are tracked) is made on `main` and lands on `main`.
- **Changes land via pull request** (§11.4.302): Every change, a fix or any other, lands on `main` of its own repository through a pull request (§11.4.297 where the project declares pull-request delivery; §11.4.288 otherwise lands it on `main`)
- **Reproduce first** (§11.4.292): **(A) THE RULE — reproduce first, live.** For every issue being fixed (Type `Bug`, and any `Task` or `Feature` whose closure claims that a defect was removed), the FIRST work act is to reproduce the reported symptom LIVE and to record the reproduction (clause (C)).
- **Live evidence only** (§11.4.289): Doubles are forbidden as the source of any PASS, verification or validation claim outside unit tests.
- **Decision layer** (§11.4.284): typed decision (bool/choice/score) MUST be answered by a decision model, not by any ladder rung. […] falls below its §11.4.285 threshold, the decision […] escalates […] §11.4.279
- **Host safety** (§12): Host-session safety — directly OR indirectly signing the user out is FORBIDDEN […] Every script, test, helper, and AI agent governed by this
Constitution MUST respect host-session safety.
- **Forbidden host operations** (§12.1): Forbidden operations — directly OR indirectly […] **Suspending the host** […] **Hibernating / hybrid-sleeping** […] **Logging out the user**: `loginctl terminate-session`,
   `pkill -u <user>`, `systemctl --user --kill`, anything that
   signals `user@<uid>.service`. […] **Unbounded-memory operations** inside `user@<uid>.service`
   cgroup. […] **Programmatic rfkill toggles, lid-switch handlers, or
   power-button handlers** […] **Disabling systemd-logind, GDM, or session managers**

## Where the rest lives

- L1 index (every anchor id, grouped, with trigger words): `progressive/index.md`.
- L2 cards (one verbatim operative excerpt per anchor): `progressive/cards.json`.
- L3 full rule text: `progressive/rules/<id>.md`, or `load_rule("<id>")` on the local MCP server, or `Constitution.md`.
- A card never satisfies a high-risk check: read the full rule (L3) before a high-risk action.
