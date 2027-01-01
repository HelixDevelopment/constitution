# Helix Constitution

![Version](https://img.shields.io/badge/version-v74-green) ![Anchors](https://img.shields.io/badge/anchors-317-green) ![Groups](https://img.shields.io/badge/groups-12-green) ![Gates](https://img.shields.io/badge/gates-367%2F367_paired-green) ![Mutation](https://img.shields.io/badge/mutation__tests-382-green) ![Progressive](https://img.shields.io/badge/progressive-332_rules-green) ![Submodules](https://img.shields.io/badge/submodules-29%2F29_linked-green) ![Twins](https://img.shields.io/badge/twins-6%2F7_current-red) ![Readiness](https://img.shields.io/badge/readiness-blocked-red) [![Ask DeepWiki](https://img.shields.io/badge/Ask-DeepWiki-6E4AFF)](https://deepwiki.com/HelixDevelopment/constitution)

<p align="center">
  <img src="assets/helix-seal-512.png" alt="Helix Constitution seal" width="200">
</p>


## Install / update with one command

### Quick install with setup.sh (curl one-liner)

Inside your git project (add `--init-git` to let it run `git init`):

```bash
curl -fsSL https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/setup.sh | bash
```

It adds the constitution as the submodule `submodules/constitution` (or updates it, never overriding an ahead or diverged checkout), initialises the mandatory nested submodules, wires the hooks, creates or extends `CLAUDE.md`, `AGENTS.md`, `QWEN.md` and `GEMINI.md` with an inheritance block at the top (your text is kept), verifies the result and only then runs `codegraph` and `lumen` indexing when installed. It never commits or pushes; a second run changes nothing. Preview with `bash -s -- --dry-run`. Guide, flags, exit codes and rollback: [docs/guides/setup_script.md](docs/guides/setup_script.md). UNCONFIRMED: the raw URL above is derived from `upstreams/github.sh` and serves this script only once the change is merged and pushed; no live fetch was made.

This one-liner downloads from GitHub only. If GitHub raw is blocked for you, use one of the `install_constitution.sh` snippets below (GitLab, GitFlic, GitVerse), or save `setup.sh` and pass `--repo-url <mirror>`. Details, exit codes and troubleshooting: [setup script guide](docs/guides/setup_script.md).


> **Availability.** The raw URLs below and the installer's default `--ref` (newest `helixconstitution-v*` tag) work once the `helixconstitution-v73` release is pushed and tagged (released 2026-10-31). The minimum supported ref is the release-1 tag `helixconstitution-v73`: older tags such as `helixconstitution-v72.2` predate the installer, `latest.md` and the decisions wizard. The only "predates" refusal in `install_constitution.sh` is in the agent step (a run with an agent on a ref without `docs/prompts/setup/latest.md` ends with exit 3 "this constitution version predates it"); a run with `--agent none` does not read `latest.md`, so whether it succeeds on an old ref beyond that is UNCONFIRMED.

Run inside a git project. The installer adds the constitution as a git submodule at `submodules/constitution` (the standard layout; the legacy `./constitution` layout stays supported), never pushes, and backs up every file it changes under `.constitution-install-backup/<timestamp>/`. One snippet per upstream, exactly as `bash scripts/install_constitution.sh --print-snippets` prints them (the first is the default upstream, `github`; the rest are `gitlab`, `gitlab-vasic`, `gitflic`, `gitverse`):

```bash
curl -fsSL 'https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/install_constitution.sh' | bash
curl -fsSL 'https://gitlab.com/helixdevelopment1/helixconstitution/-/raw/main/scripts/install_constitution.sh' | bash
curl -fsSL 'https://gitlab.com/vasic-digital/HelixConstitution/-/raw/main/scripts/install_constitution.sh' | bash
curl -fsSL 'https://gitflic.ru/project/helixdevelopment/helixconstitution/blob/raw?file=scripts/install_constitution.sh&branch=main' | bash
curl -fsSL 'https://gitverse.ru/api/repos/helixdevelopment/HelixConstitution/raw/branch/main/scripts/install_constitution.sh' | bash
```

```bash
# pass flags after "bash -s --"
curl -fsSL 'https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/install_constitution.sh' | bash -s -- --upstream gitlab --ref helixconstitution-v73

# non-interactive, no agent (CI friendly)
curl -fsSL 'https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/install_constitution.sh' | bash -s -- --non-interactive --agent none --report-json install_report.json

# inspect before you run: download, read, preview, then run
curl -fsSL 'https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts/install_constitution.sh' -o install_constitution.sh
less install_constitution.sh
bash install_constitution.sh --dry-run
bash install_constitution.sh

# update an installed constitution (fast-forward only; exit 0 updated or already current, 1 hook or checkout failed, 2 usage, 3 blocked; --check still runs git fetch, it is not offline)
bash submodules/constitution/scripts/update_constitution.sh --check
bash submodules/constitution/scripts/update_constitution.sh

# update an installed constitution WITH local work: recursive, rebase-based, never pushes (exit 0 ok, 1 failed, 2 usage, 3 conflict, 4 locked, 130 interrupted; see the guide)
bash submodules/constitution/scripts/update.sh --root submodules/constitution --dry-run
bash submodules/constitution/scripts/update.sh --root submodules/constitution
```

Requirements: bash 4.4 or newer and git (a core tool missing is exit 3). poppler's `pdftotext` is a setup dependency of the pull and of setup (Debian/Ubuntu `sudo apt-get install poppler-utils`, Fedora/RHEL `sudo dnf install poppler-utils`, Arch `sudo pacman -S poppler`, openSUSE `sudo zypper install poppler-tools`, Alpine `sudo apk add poppler-utils`, macOS (Homebrew) `brew install poppler`): without it `install_constitution.sh` stops with exit 3 before writing anything (`--dry-run` included), the `setup.sh` bootstrap, `install.sh`, `setup.sh` in hook mode and the post-update hook stop with exit 1 before writing anything, `update_constitution.sh` updates and then stops with exit 1 (the update is kept), `update.sh` only warns (exit 0), a `pdftotext` that cannot extract a test PDF counts as missing, and `setup.sh --check-only` runs its drift check and then exits 4 (see [setup guide](docs/guides/setup_script.md#setup-dependency-poppler-pdftotext)). `CONSTITUTION_RULES_SWEEP=rules-only` and `off` are the declared partial and opt-out modes: they are not checked for the tool and its absence is not reported there. The constitution is cloned blobless (full history and tags, file contents on demand; a server without partial-clone support gets a full clone). The installer refuses (exit 3) to install into the constitution repository itself; a project that only USES the constitution and has its own `Constitution.md` passes `--not-constitution-repo`.

Trust model: `curl | bash` runs whatever the URL serves, so read it first (the "inspect before you run" route above). The installer never pushes and never force-pushes, runs git with a sanitised environment (inherited `GIT_*` variables such as `GIT_SSH_COMMAND` are dropped; ssh is always `ssh -o BatchMode=yes -o ConnectTimeout=10`, so keys and ports belong in `~/.ssh/config`), prints URLs with credentials removed and every query value as `REDACTED`, and never uses a URL that carries a password or token. After installation, the git hooks that `setup.sh` installs run the constitution's `scripts/post_update_hook.sh` of the newly checked-out commit automatically (fetched code), but only when that commit is reachable from the submodule's upstream default branch and is not a downgrade. Opt out with `git config constitution.autoPropagate false` or `CONSTITUTION_AUTO_PROPAGATE=off`; `setup.sh` refuses to write into a machine-wide hooks directory unless you pass `--allow-global-hooks-path`. Details: [trust model diagram](docs/diagrams/trust_model.md).

Honest limits (§11.4.6):

- Upstreams: the installer knows six (`github` default, `gitlab`, `gitlab-vasic`, `gitflic`, `gitverse`, `github-vasic`). `github-vasic` has no raw-URL snippet (the raw URL returned 404 when checked; it remains a clone fallback). The `m3w` Gitea (`git.m3w.org`) is a private upstream reached over SSH only; it has no anonymous curl snippet and is not an installer upstream. Release tags that the installer and updater pick by default are `helixconstitution-vN(.N)*` only; pre-release tags such as `-rc1` are never chosen.
- Agents: `claude`, `claudeN` and provider aliases run with `acceptEdits` plus a deny list (web tools, `git push` forms; enforcement by `claude` not checked live: UNCONFIRMED). `kimi`, `opencode` and `pi` run with their own default permissions and need `--allow-unrestricted-agent` when non-interactive (otherwise exit 3).
- Agent driving is only unit-class tested (no live agent run was made for this documentation). Running the setup prompt through a provider alias, `kimi`, `opencode` or `pi` is UNCONFIRMED. For `opencode` and `pi` the installer can only judge success by exit code (it ends with exit 6, "agent ran but its success is UNVERIFIED"); follow-ups need session resume, which only the Claude family supports. `--agent none` (the default) uses no agent.
- The installer and its docs were reconciled against the scripts' `--help` output and source, not against a live end-to-end install on a clean project; treat the first run on a real project as unverified and start with `--dry-run`.

Manual route (no script): give your AI agent the prompt in [`docs/prompts/setup/latest.md`](docs/prompts/setup/latest.md).

Decisions wizard CLI: `bash submodules/constitution/scripts/decisions/constitution_decisions.sh --help` (writes only `.constitution/decisions.yml` and a managed block in existing agent docs; locked rules cannot be weakened). Extensions engine: `submodules/constitution/scripts/constitution_ext/constitution_ext.sh --help` (experimental, dormant, not independently GO'd: rounds 10 and 11 fixes landed, round 11 fixes and the round 12 A3 staging-pid fix (c252eed) pending independent re-review). The `/constitution` command is implemented (`scripts/constitution_cmd/constitution_cmd.sh`, skill `skills/constitution`, registry row `CONSTITUTION`, generated shims for claude, gemini, qwen and codex; `install_cli_agent_plugins.sh` (run by the post-update hook; setup.sh invocation UNCONFIRMED) wires only those four, opencode, kimi and pi are not wired); `/constitution extensions ...` delegates to the engine. Guide: [constitution command](docs/guides/constitution_command_guide.md).

Docs: [quick start](docs/guides/quick_start.md) · [updating with `update.sh` (rebase, recursive)](docs/guides/update_script.md) · [user guide](docs/guides/installer_user_guide.md) · [manual](docs/manuals/installer_manual.md) · [FAQ](docs/faq/installer_faq.md) · [troubleshooting](docs/guides/troubleshooting_guide.md) · [prompt versioning](docs/guides/setup_prompt_versioning_guide.md) · extensions: [guide](docs/guides/extensions_guide.md), [manual](docs/manuals/extensions_manual.md), [FAQ](docs/faq/extensions_faq.md), [tutorial 07](docs/tutorials/07_installing_an_extension.md) · decisions wizard: [guide](docs/guides/decisions_wizard_guide.md), [FAQ](docs/faq/decisions_wizard_faq.md), [tutorial 08](docs/tutorials/08_decisions_wizard.md) · tutorials: [01 new project](docs/tutorials/01_new_project.md), [02 legacy migration](docs/tutorials/02_existing_project_legacy_migration.md), [03 update](docs/tutorials/03_update_to_latest.md), [04 non-interactive CI](docs/tutorials/04_non_interactive_ci.md), [05 agents and aliases](docs/tutorials/05_choosing_agents_and_aliases.md), [06 recovering](docs/tutorials/06_recovering_from_a_failed_run.md) · diagrams: [architecture](docs/diagrams/architecture.md), [installer flow](docs/diagrams/installer_flow.md), [update flow](docs/diagrams/update_flow.md), [trust model](docs/diagrams/trust_model.md), [mode detection](docs/diagrams/mode_detection.md), [agent sequence](docs/diagrams/agent_selection_sequence.md), [layout before/after](docs/diagrams/layout_before_after.md), [prompt rotation](docs/diagrams/prompt_rotation_state.md), [safety and backup](docs/diagrams/safety_backup_model.md), [extension lifecycle](docs/diagrams/extension_lifecycle.md), [decision flow](docs/diagrams/decision_flow.md) · release publishing: [guide](docs/guides/release_publishing_guide.md) · provisional verification lines (§11.4.290): [guide](docs/guides/provisional_verification_line_guide.md) · design plans: [decisions wizard](docs/design/decisions_wizard_plan.md), [extensions](docs/design/constitution_extensions_plan.md), [/constitution command wiring](docs/design/constitution_command_wiring_plan.md) · [known full-suite failures carried into v73](docs/design/known_failures_v73.md) · [full-suite runner](docs/guides/full_suite_runner_guide.md) · [canon self-scan triage](docs/design/canon_self_scan_triage_2026_10_31.md).

| Field | Value |
| --- | --- |
| Revision | 39 |
| Created | 2026-05-14 |
| Last modified | 2026-12-31T23:38:25Z |
| Status | active |
| Status summary | R35 2027-01-01 (unreleased): badge row recomputed with `scripts/badges/compute_badges.sh --print` at main 41de729ff (version v74, gates 367/367, mutation tests 382; Twins 6/7 because the CHANGELOG twins are stale: CHANGELOG.html and CHANGELOG.pdf are outside the docs-only allow-list (GENERATED_PATH_RE) and are a separate open decision (exporter: `DOCS=CHANGELOG bash scripts/render/render-governance-twins.sh`), Readiness blocked); README twins regenerated in the same commit; R34 2026-12-25 (unreleased): context efficiency WP2 (generated L0 core `progressive/core.md`, gate `CM-CONTEXT-FOOTPRINT-BUDGET`); badge row recomputed after merging main (gates 362/362, mutation tests 377); R33 2026-12-21 (unreleased): `main` 7676d1d9 merged in; the badge computer no longer counts a gate's test drivers (`cm_<gate>_*_test.sh`) as unpaired gates (the row stays `357/357 paired`); README.md and its twins regenerated in one commit; R32 2026-12-21 (unreleased): the README twins (README.html, README.pdf) regenerated in the same commit as the row, so the Twins badge reads 1/7 current (the badge counts git commit times: README.md and its twins in one commit are current; the other six root documents stay stale (their tracked twins are older than the Markdown), so Twins stays red and Readiness blocked); R31 2026-12-21 (unreleased): the badge row recomputed with `scripts/badges/compute_badges.sh --print` (it had drifted from the computed row; landing check `badges` failed on main); R30 2026-12-19: poppler probe is content-verified and the installer checks first (review r2). R29 2026-12-18 (unreleased): the curl installer / `install.sh` bootstrap now checks poppler's `pdftotext` before it writes anything (it used to write the project and then fail; review r1 F1), requirement line and install hints made identical in every document, `--check-only` exit 4 documented; R28 2026-12-18 (unreleased): requirement line for poppler's `pdftotext` as a setup dependency added (operator decision 2026-12-18); R27 2026-12-09 (unreleased): Codeberg removed from the Constitution's OWN mirror set (operator decision 2026-12-09; Remotes row, Multi-upstream topology and [forges and mirrors](docs/forges_and_mirrors.md)); Codeberg support for consuming projects kept; the `origin` fan-out sentences now say they hold after `install_upstreams.sh` (review r1 F-9); R26 2026-12-08 (unreleased): the Decisions, findings, research row links the third-party [upstream fork register](docs/third_party/upstream_fork_register.md) (CON-2012; it lands after §11.4.305); R25 2026-11-25 (unreleased): the highest anchor, indexed-anchor, per-group and progressive counts now name §11.4.300 and 311 (they still named §11.4.299 and 309/310), after the issue-sync review fixes and the §11.4.300(H) carve-out from the §11.4.296 scope ruling; R24 2026-11-16 (unreleased): the security hardening scripts link now notes that the history secret scan reads the stored objects and lists replace refs (CON-425, PROVISIONAL); R23 2026-11-11 (unreleased): the relayed operator-decisions record `docs/operator_decisions/2026-11-11_relayed_decisions.md` linked from the Contents table (§11.4.212, no orphan; reachability checked for every file under docs/operator_decisions/); R22 2026-11-03 (unreleased): §11.4.293 scope discipline and image no-worse proof added; facts, group, clause and release tables and the badge row re-measured; R21 2026-11-03 (unreleased): §11.4.292 reproduce first added; facts, group, clause and release tables and the badge row re-measured; R20 2026-10-31 (unreleased): upstream v72.2 merged in (facts and release tables taken from upstream); R19 2026-10-31 (unreleased): examples use the release-1 tag v73, Availability note, release publishing guide linked; R18 2026-10-31 (unreleased): all installer/updater/decisions/rotate/gitea flags re-checked against the scripts' `--help`; design plans linked (link-reachability check: no orphan under docs/); R17 2026-10-30 (unreleased): decisions-wizard docs reconciled with the landed script, unrestricted-agent and no-push facts added, extensions status stated (engine only); R16 2026-10-29 (unreleased): installer section moved to the top and reconciled with the final scripts (snippets as `--print-snippets` prints them, honest limits stated); R13 2026-10-29 (unreleased): added the one-command installer section and installer docs (specified, not yet verified); latest tag fact corrected to v72.1; older entry: R12 2026-10-27 (unreleased): upstream v72 merged on top of the v71 merge; new anchor §11.4.290 (optimistic done with parallel background verification: PROVISIONAL-DONE vs VERIFIED-DONE, automatic non-silent reopen), renumbered from our local 11.4.287 because v72 owns §11.4.287 to §11.4.289; facts table and badge row re-measured; the carriers' Status summary cells moved to docs/amendment-log/ (docs/scripts/status_summary_archive.md). Prior: R9 2026-10-27: new anchor §11.4.290 (optimistic done with parallel background verification: PROVISIONAL-DONE vs VERIFIED-DONE, automatic non-silent reopen, honest release labelling) with its gate `CM-PROVISIONAL-DONE-ANCHOR-WIRED`, a README section and state diagram; the Facts table, group table and badge row re-measured from the index (the old figures were stale). Prior: Merge 2026-10-26: upstream v71 (Jev decision layer §11.4.279–286) merged with the Markdown-only amendment (`formats_export` flag, shipped false; upstream format twins dropped). Prior: R11 refresh (2026-10-26, unreleased, fix round 3 of the v72 change set): the facts table re-measured from the repository (canon revision 81, line and byte counts, shell-script count, submodule count, latest tag `helixconstitution-v71`); §11.4.289(D) restated so that only an imitation of the service, not an incidental property of a live one, disqualifies live evidence. Prior: R10 refresh (2026-10-26, unreleased): §11.4.289 no stubs or mocks for LIVE and deterministic driven testing added (operator mandate 2026-10-26); §11.4.27(A) gains a pointer; index 299 anchors in 12 groups. Prior: R9 refresh (2026-10-26, unreleased): §11.4.288 all work on `main`, recursively, added (operator mandate 2026-10-26); §11.4.167(C) and §11.4.195(B)/(C) amended in place; index 298 anchors in 12 groups; group table re-read from `constitution_index.yaml` (it had fallen 10 anchors behind). Prior: R8 refresh (2026-10-23, unreleased — next tag `helixconstitution-v71`, tag and hash filled at tag time): the decision layer (Jev) added — anchors §11.4.279–§11.4.286, a dedicated README section with a flow diagram, and updated dependency/tooling tables; the badge row is NOT hand-edited and must be recomputed with `scripts/badges/compute_badges.sh`. Earlier: Universal engineering constitution shared by every project that includes this repository as a Git submodule. R7 refresh (2026-10-19, release `helixconstitution-v70`): every figure on this page is computed from the repository, not typed — see "Facts at a glance" and `scripts/badges/compute_badges.sh`. The canon (`Constitution.md`, revision 76) defines anchors through §11.4.278; this release adds the progressive-disclosure layer (`progressive/`), the independent audit + remediation of the optimization packs, the §11.4.141 M2–M9 token-efficiency measures, §11.4.277 / §11.4.278 with the vendored `llmctl`, the SIGPIPE-class gate hardening and the README quality-badge computer (§11.4.259 applied to this repository). The authoritative per-round history stays in `Constitution.md`'s own header and in `CHANGELOG.md`; this page is a point-in-time pointer and the badge row says honestly when it is stale. The rendered twins of the governance files (`.html` / `.pdf` / `.docx`) are NOT regenerated in this release and are declared PENDING upstream regeneration (amber `Twins` badge). |
| Issues | none |
| Issues summary | — |
| Fixed | initial creation (R1, 2026-05-14); README overhaul + recent-additions refresh (R2, 2026-05-20); revision-header + recent-anchor-coverage refresh (R3, 2026-07-23); (R4, 2026-07-23 — §11.4.226/§11.4.227 harvest round); (R5, 2026-10-05 — closing the §11.4.227→§11.4.276 staleness gap); (R6, 2026-10-13 — §11.4.277 / §11.4.278, llmctl vendored); (R7, 2026-10-19 — exhaustive rewrite against the live repository state, badge row, progressive-disclosure layer, dependency table, release process); (R8, 2026-10-21 — §11.4.31 dependency-manifest section, engine, gate and documentation links); (R11, 2026-10-26 — measured facts refresh); (R9, 2026-10-27 — §11.4.290, figures re-measured, badge row recomputed); (R12, 2026-10-27 — v72 merged on top, facts table and badge row re-measured, history entries restored); (R13, 2026-10-28 — §11.4.291, facts re-measured); (R14, 2026-10-30 — release v72.2); (R15, date UNCONFIRMED, landed in a0609ec2 on 2026-10-31 — the clone and installer git environment is scrubbed: global git config and credential helpers are ignored, `SSH_AUTH_SOCK` is kept; FAQ 7 and the troubleshooting table carry it); (R16, 2026-10-29 — installer section moved to the top and reconciled with the final scripts, snippets as `--print-snippets` prints them, honest limits stated); (R17, 2026-10-30 — decisions-wizard docs reconciled with the landed script, unrestricted-agent and no-push facts added, extensions status stated as engine only); (R18, 2026-10-31 — every installer/updater/decisions/rotate/gitea flag re-checked against the scripts' `--help`, design plans linked); (R19, 2026-10-31 — examples use the release-1 tag v73, Availability note, release publishing guide linked); (R20, 2026-10-31 — upstream v72.2 merged in, facts and release tables taken from upstream); (R21, 2026-11-03 — §11.4.292 reproduce first added; facts, group, clause and release tables and the badge row re-measured); (R22, 2026-11-03 — §11.4.293 scope discipline and image no-worse proof added; the same tables and badge row re-measured); (R23, 2026-11-11 — relayed operator-decisions record `docs/operator_decisions/2026-11-11_relayed_decisions.md` linked from the Contents table, no orphan); (R24, 2026-11-16 — the security hardening scripts link notes that the history secret scan reads the stored objects and lists replace refs, CON-425 PROVISIONAL); (R25, 2026-11-25 — the highest anchor, indexed-anchor, per-group and progressive counts now name §11.4.300 and 311, after the issue-sync review fixes and the §11.4.300(H) carve-out from the §11.4.296 scope ruling); (R26, 2026-12-08 — the Decisions, findings, research row links the third-party upstream fork register, CON-2012, no orphan) |
| Fixed summary | — |
| Continuation | — |

> The universal engineering constitution shared by every project that
> includes this repository as a Git submodule.

## What this is

This repository contains the **universal, project-agnostic** rules,
constraints, conventions and tooling that every Helix project (and any
other project that opts in) inherits automatically. Project-specific
rules live in the consuming project's own `Constitution.md` /
`CLAUDE.md` / `AGENTS.md` / `QWEN.md` / `GEMINI.md` and **extend** what
is in here.

The model is three-layer (top-to-bottom evaluation, project overrides
universal when conflicts are explicit):

1. **Base layer (this submodule)** — universal rules: the anti-bluff
   covenant (§11.4), data safety (§9), host safety (§12), test
   coverage, commit/push discipline, credentials handling (§11.4.10),
   documentation discipline (§11.4.65), submodule-catalogue-first
   discovery (§11.4.74), containers-submodule mandate (§11.4.76),
   release/QA gates, and the machinery (gates, validators, engines)
   that makes those rules mechanically checkable.
2. **Project layer** — the project root `Constitution.md` / `CLAUDE.md`
   / `AGENTS.md` / `QWEN.md` / `GEMINI.md`: domain-specific rules,
   hardware-specific constraints, service-specific configuration.
3. **Subdirectory layer (optional)** — `<subdir>/CLAUDE.md` for
   module-local overrides. CLI agents (Claude Code, Codex, Cursor,
   OpenCode, Qwen Code, Kimi CLI, Crush) merge these by walking up from
   the working directory.

## Facts at a glance

Every number below is computed from this repository at the commit this
README ships in, and none of them is hand-typed. Each row names the
command or field that produced it, so the figure can be re-derived in
place: the machine-derived ones come from
`bash scripts/badges/compute_badges.sh --facts`, which prints one
`KEY=VALUE` line per figure (the key is named in the row's Source
column), and the rest from the command given in that same column.

| Fact | Value | Source of truth |
| --- | --- | --- |
| Latest release tag | `helixconstitution-v73.8` (2026-12-04; previous: `helixconstitution-v73.7`, 2026-12-04; `helixconstitution-v73.6`, 2026-12-04; `helixconstitution-v73.5`, 2026-12-04; `helixconstitution-v73.4`, 2026-11-18; `helixconstitution-v73.3`, 2026-11-03) | `git tag --sort=-creatordate`, `VERSION` from `compute_badges.sh --facts`, `CHANGELOG.md` |
| Canon | `Constitution.md`, revision 102, 13,585 lines, 2,426,528 bytes | `wc -l`, `wc -c`, the header `Revision` row |
| Indexed anchors | **317**, in **12** groups | `INDEX_ANCHORS` / `INDEX_GROUPS` from `compute_badges.sh --facts`; `constitution_index.yaml` (its 12 group counts sum to 317) |
| Highest anchor number | §11.4.305 (§11.4.305 upstream fork-fix-contribute-return: a defect in a third-party component is fixed in a fork the project controls (outside the own-org list), pinned to it only while needed, contributed through the upstream's official channel, and the pin returns to mainstream once a re-run of the original reproduction proves the defect gone there, every fork pin tracked with an expiry and a security fix kept private until its disclosure point; §11.4.304 Pi's working spinner is a known CPU sink that makes long sessions appear STUCK, the remedy a declared Pi extension set that every host running Pi for this project must carry; §11.4.303 sensitive data lives only in a private nested git submodule: public repositories hold only the gitlink and the declaration, privacy read back from the hosting platform before and after every push, an absent private submodule makes every dependent build, signing and deployment refuse with no fallback, keys encrypted at rest with an operator-held passphrase, a published secret rotated and never purged by rewriting history; §11.4.302 every spotted issue is fixed, never left behind; §11.4.301 cost-tier default-deny, a pay-as-you-go alias defaults to its cheap model tier and an expensive tier needs the exact `HELIX_ALLOW_EXPENSIVE_MODELS=1` opt-in; §11.4.300 workable items mirrored one way to the Issues of every declared upstream as a default-OFF mechanism, database truth, visibility follows the owning repository, an undetermined or unproven leg UNCONFIRMED, engine-created footer-marked mirror issues carved out of the §11.4.296 scope ruling; §11.4.299 merged is not delivered until fast-forward pushed to every declared upstream and read back per upstream, a partial push is a defect, a blocked push is reported and never bypassed; §11.4.298 release gate per product: a deployable build is deployed or tagged only after a full live run of every existing test on connected hardware of its product and a no-worse comparison, closed gate state RELEASABLE / BLOCKED-NO-HARDWARE / BLOCKED-NO-BASELINE / REFUSED-REGRESSED; §11.4.297 pull-request delivery: a declared mode, one task branch and one pull request per task id at a time, configured reviewers requested and read back and never named in the constitution, a self-review and merge by the author agent unless a human merge gate is configured, landing only by fast-forward or merge commit, read-back and retirement, evidence resolvable from the head tree, submodule pull request before the pin bump with mirror parity, enforcement words; §11.4.296 GitHub Issues as a source of workable items: declared interval, one tracker item per issue, content-hash re-check, guarded status write-back, no issue creation or export, fail-closed evidence gate; §11.4.295 substitute app, same verdict; §11.4.294 reproduction and investigation states as item fields; §11.4.293 scope discipline and image no-worse proof: Roadmap-Item trailers, closed out-of-scope reasons, per-test image comparison; §11.4.292 reproduce first: live reproduction record before any fix, UNREPRODUCED cap; §11.4.291 capacity-aware decision-model placement; §11.4.290 optimistic done with parallel background verification: PROVISIONAL-DONE vs VERIFIED-DONE; §11.4.289 no stubs or mocks as evidence, live testing only; §11.4.288 all work on `main`, recursively; §11.4.287 destructive-path safeguard; §11.4.279–§11.4.286 decision layer (Jev); §11.4.277 llmctl model validation gate; §11.4.278 HelixQA UI QA with Vision eyes — PROPOSED, evidence pending) | `Constitution.md`, highest plain number: `grep -o '§11\.4\.[0-9]\+' Constitution.md` (one match per reference; the maximum is 304) |
| Progressive rules | **332** rule files generated from the canon by `progressive/generate_split.py` (the catalog holds every canon heading, checked by the independent raw-line census `scripts/context/canon_census.py`: the 317 indexed anchors plus the numbered sections `## 1.` to `## 7.`, §8 to §12 and `Appendix.A` to `Appendix.C`, which `constitution_index.yaml` does not index; §1.1, §2.1, §11.4.10.A, §11.4.184(I) and §11.4.184(J) are generated since WP1 of the context-efficiency plan; hand-reviewed verbatim card overrides are in `config/context/card_overrides.json`); the L1 index `progressive/index.md` and the L2 cards `progressive/cards.json` are generated from the same canon by `scripts/context/build_layers.py` (gate `CM-CONTEXT-LAYERS-GENERATED`); earlier recorded discrepancies: `progressive/evidence/DISCREPANCIES.md` | `CATALOG_ANCHORS` from `compute_badges.sh --facts`; `ls progressive/rules` (one `.md` file per rule) |
| Governance mirrors | `CLAUDE.md` rev 99, `AGENTS.md` rev 96, `QWEN.md` rev 93, `GEMINI.md` rev 67 (kept in lockstep per §11.4.157) | the header `Revision` row of each mirror |
| Mechanism gates | **345** `cm_*` gates in `scripts/gates/`, **342** with a paired mutation test or outside self-test (**3** unpaired: `cm_commit_docs_exists`, `cm_doc_color_grouping_discipline`, `cm_extracted_tool_documented_and_tested`); **351** mutation tests in total (a dated measurement taken with the badge row — the fleet grows every wave, so re-derive rather than quote) | `GATES` / `GATES_PAIRED` / `GATES_UNPAIRED_NAMES` / `MUTATION_TESTS` from `compute_badges.sh --facts` |
| Propagation gates | **116** `cm_covenant_114_*_propagation.sh` gates (125 `*propagation*.sh` scripts once the 9 non-`114_` family members are counted) | `ls scripts/gates/cm_covenant_114_*_propagation.sh` (one line per gate; not counted by `compute_badges.sh --facts`) |
| Shell scripts | 1,482 `*.sh` under `scripts/` | `find scripts -name '*.sh'` (one line per file) |
| Submodules | **29** declared, **29** recorded gitlinks (12 own-org — 10 `vasic-digital`, 2 `HelixDevelopment`; 17 third-party), the split taken from the remote organisation; the `third_party:` flags in `helix-deps.yaml` agree in count (17) but not in membership — two flagged entries (`colibri`, `llama.cpp`) are gitlinks nested inside `llmctl`, and two root third-party submodules (`video-quality-mcp`, `wave-dpctf`) carry no manifest entry — so the organisation is the authority here | `SUBMODULES_DECLARED` / `SUBMODULES_LINKED` from `compute_badges.sh --facts`; `git config -f .gitmodules --get-regexp url`; `git ls-files -s` (mode 160000); `helix-deps.yaml` |
| Remotes | 9 push endpoints over 5 hosting services (GitHub ×4, GitLab ×2, GitFlic, GitVerse, m3w); 8 distinct URLs, because `github_helixdevelopment` and `upstream` point at the same repository. No Codeberg: the Constitution project itself has NO Codeberg mirror (operator decision 2026-12-09, [forges and mirrors](docs/forges_and_mirrors.md)); Codeberg support remains for projects that incorporate the Constitution | `git remote -v` (push rows) after `git remote remove codeberg` in a checkout made before 2026-12-09; `upstreams/*.sh`; `scripts/gates/cm_own_mirror_set_excludes.sh` |
| Index freshness | the index and the progressive catalog both carry the canon's SHA-256 (`e248e71e…`, `cm_constitution_index_fresh.sh`, `progressive/generate_split.py --check`); both are regenerated from the canon whenever it changes, never edited by hand | `CANON_SHA` = `INDEX_SHA` = `CATALOG_SHA` from `compute_badges.sh --facts`; `cm_constitution_index_fresh.sh` |

## Anchor catalogue by group

The canon is large (about 596,000 tokens, `tiktoken` `cl100k_base`), so it is also published as
12 topical groups — one Markdown file per group under `groups/`, listed
in `constitution_index.yaml` with an anchor count each. The counts below
are the index's own.

| Group | Anchors | File |
| --- | --- | --- |
| anti-bluff-and-evidence | 35 | `groups/anti-bluff-and-evidence.md` |
| code-review-and-quality | 12 | `groups/code-review-and-quality.md` |
| design-system-and-ui | 11 | `groups/design-system-and-ui.md` |
| documentation-and-export | 27 | `groups/documentation-and-export.md` |
| git-and-data-safety | 27 | `groups/git-and-data-safety.md` |
| governance-and-constitution-meta | 41 | `groups/governance-and-constitution-meta.md` |
| host-and-resource-safety | 26 | `groups/host-and-resource-safety.md` |
| multi-track-and-parallelism | 13 | `groups/multi-track-and-parallelism.md` |
| project-lifecycle-and-release | 54 | `groups/project-lifecycle-and-release.md` |
| testing-and-tdd | 43 | `groups/testing-and-tdd.md` |
| translation-and-localization | 3 | `groups/translation-and-localization.md` |
| workable-items-and-tracking | 24 | `groups/workable-items-and-tracking.md` |
| **Total** | **316** | `constitution_index.yaml` (sum of the 12 group `anchor_count` values) |

Foundational clauses a reader meets first (each carries its verbatim
operator mandate in a forensic-anchor block inside `Constitution.md`):

| Clause | Topic |
| --- | --- |
| §11.4 / §11.4.1–§11.4.16 | Anti-bluff covenant: positive captured evidence, FAIL-bluffs equally forbidden, no-guessing (§11.4.6), credentials (§11.4.10), item status/type tracking |
| §9 / §9.2 | Absolute data safety: hardlinked backup before any destructive operation, rollback never forward |
| §11.4.73 | Main-specification versioning: primary `V<N>` axis plus Revision secondary axis |
| §11.4.74 | Submodule-catalogue-first discovery, extend-don't-reimplement (`submodules-catalogue.md`) |
| §11.4.75 | Mechanical enforcement without exception (five-layer git-hook discipline) |
| §11.4.76 / §11.4.161 | Containers-submodule mandate, rootless container runtime |
| §11.4.78–§11.4.80, §11.4.275 | CodeGraph and Lumen code-index mandates, indexing-efficiency gate, agent/subagent accessibility |
| §11.4.141 | Token-efficiency mandate (extended in place with measures M2–M9 in this release) |
| §11.4.187 / §11.4.196 / §11.4.198 | Automatic multi-track ruler orchestration, native-alias-first priority, always-on default mechanisms |
| §11.4.209 / §11.4.211 / §11.4.231 | Review and merge-conflict substrate pins (Opus `xhigh`, sanctioned Sonnet fallback), nano-precision model-tier selection |
| §11.4.224 | Test-first for all work, with the coverage floor as necessary-never-sufficient |
| §11.4.259 | README quality-badge row — applied to this very page (see the top of it) |
| §11.4.276 | Review-round budget: at most 7 rounds, with a binding structural round at round 3 |
| §11.4.277 / §11.4.278 | llmctl model validation gate; HelixQA UI QA with Vision eyes (PROPOSED) |
| §11.4.290 | Optimistic done with parallel background verification: PROVISIONAL-DONE vs VERIFIED-DONE, automatic non-silent reopen, honest release labelling — see "Optimistic done with background verification" below |
| §11.4.291 | Capacity-aware decision-model placement: a local decision model only when it fits the live host load (with a host reserve), otherwise visible recorded fallback to the hosted endpoint or a reasoned absence; llmctl started and stopped on demand, never enabled by the constitution |
| §11.4.292 | Reproduce first: every issue being fixed is reproduced LIVE before any cause hypothesis is acted on or any fix is written; a closed-vocabulary `Reproduction:` record (exact command, RED evidence, build, target, symptom signature); GREEN on the same command and signature; root cause proven; deterministic live coverage test; under blocked reproduction a fix lands only as PROVISIONAL-DONE labelled UNREPRODUCED |
| §11.4.293 | Scope discipline and image no-worse proof: all work serves main-Roadmap items inside the fixed issue's codebase context; every commit names its item (`Roadmap-Item:`) and every out-of-scope path carries a reason from a closed list of four; every flashing image is LIVE-compared test by test with the previously flashed image on the same board, harness, suite and command; closed verdict `NO-WORSE-PROVEN` / `REGRESSED` / `INCOMPARABLE-BASELINE-MISSING`; a baseline PASS that is INCONCLUSIVE, SKIPPED or absent is a regression; every bug-fixing image is more stable |
| §11.4.279–§11.4.286 | Decision layer (Jev): detection-first, per-agent installation, bootstrap wizard, instance utilization, token-reduction proof, pre-ladder routing (amends §11.4.231), shadow-first auto-tuning, `llmctl` / `claude_toolkit` dependency submodules — see "Decision layer (Jev)" below |
| §12 / §12.6 / §12.12 | Host-session safety: 60 % memory ceiling, thread-limit headroom |

## Progressive-disclosure layer (`progressive/`)

Loading the whole canon into every agent turn is the measured root cause
of repeated token exhaustion in consuming projects. The `progressive/`
tree splits the canon deterministically so an agent loads a lean core
and pulls individual rules on demand. `Constitution.md` itself is
untouched: every existing reader keeps working.

| Piece | Path | Measured |
| --- | --- | --- |
| Lean core (L0, generated) | `progressive/core.md` | 5,913 bytes, about 1,479 tokens (budget 6,144 bytes) |
| Catalog (id, title, one-line description, tags, path) | `progressive/catalog.json` | 23,093 tokens, 3.9 % of the 596,487-token monolith |
| Rule files, one per anchor | `progressive/rules/<id>.md` | 316 files; largest is §11.4.230 (98,554 bytes, 25,653 tokens) |
| Digests and line ranges | `progressive/rules_manifest.json` | read only by `verify` and the validators |
| Splitter | `progressive/generate_split.py` | byte-reproducible |
| MCP server (stdio, local, offline) | `progressive/mcp_server.py` | tools `search_constitution`, `load_rule`, `list_anchors`, `verify_anchor`, with per-call accounting |
| Surfaces | `progressive/surfaces/` | skill and plugin `helix-constitution`, `mcp.json.template`, double-load guard |
| Validators | `progressive/validate_{structure,behavior,tokens,submodule,evidence}.py` | see "Verification" below |
| Mutation matrix | `progressive/mutation_matrix.py` | 20 of 20 mutations killed (`EVIDENCE/MUTATIONS.json`) |
| Token harness | `progressive/token_harness.py` | real provider measurement, below |
| Evidence | `progressive/evidence/` | structure, behavior, tokens, mutations, anchors, risk register, discrepancies |

Real provider measurement (Claude Code 2.1.303, model `sonnet`, 24
frozen prompts, corpus SHA-256 `5566abcc…`): the progressive arm used
1,274,168 tokens against 7,168,066 for the monolithic arm — a ratio of
**0.178** — at a measured cost of 0.6981 USD against 2.2808 USD, with
24 of 24 answers correct on the progressive arm against 22 of 24 on the
monolith (`progressive/evidence/TOKENS_AFTER.json`,
`TOKENS_BEFORE.json`). One host, one model, one corpus: these are
measurements, not guarantees.

`HELIX_CONSTITUTION_MODE` selects the behaviour: `progressive` (default:
core plus on-demand rules), `dual` (core plus full text available) or
`monolith` (the exact pre-optimization behaviour — emergency rollback,
no file needs reverting). `HELIX_CONSTITUTION_PLUGIN=1` makes the skill
defer to the plugin so the tools are never registered twice.

Open items, recorded in `progressive/HANDOFF.md` and
`progressive/evidence/DISCREPANCIES.md` rather than glossed over: the
literal "catalog at most 5,000 tokens" target is not met (the ids plus
one-line descriptions alone measure 6,034 tokens); an AOSP sandbox
comparison needs a real build; an independent fresh-clone sign-off is
not yet committed; twin governance files reference 20 anchors the canon
only cites, never defines (`progressive/twin_exceptions.txt`).

## Decision layer (Jev)

Anchors §11.4.279–§11.4.286 add a typed-decision routing stage in front
of the model ladder. A judgment that fits a typed decision (yes/no,
choice, score) is answered by a small decision model ("Jev": hosted via
TypeSafe/OpenRouter, or the local `llmctl` decide gateway; Kev, Laya,
Verdict and Strands profiles are the other decision profiles) instead
of a chat model, so only generative work spends traditional-LLM tokens.
The §11.4.231 ladder itself is unchanged. The text lives in
`Constitution.md`; the operator documents are under `docs/jev/`.

```mermaid
flowchart TD
    A[Work item or tool call] --> B{Typed decision?}
    B -- no, generative --> L[Model ladder: sonnet, then opus - section 11.4.231]
    B -- yes --> D[Detection record: jev-detection.json - 11.4.279]
    D --> E[Decision endpoints: local llmctl gateway, LAN pins, OpenRouter, TypeSafe - 11.4.282]
    E --> M{Mode for this question type}
    M -- shadow: no calibrated threshold --> S[Log to decisions.jsonl, answer from ladder - 11.4.285]
    M -- enforce: calibrated --> C{Confidence at or above threshold?}
    C -- yes --> R[Decision served, no LLM tokens]
    C -- no --> L
    S --> L
    R --> T[Token-reduction proof: BEFORE/AFTER harness - 11.4.283]
```

```mermaid
stateDiagram-v2
    [*] --> Shadow
    Shadow --> Calibrating: weekly or jev-calibrate --now
    Calibrating --> Enforce: agreement at or above floor and sample at or above minimum
    Calibrating --> Shadow: below floor
    Enforce --> Calibrating: constitution update or decision-model version change
```

| Concern | Anchor | Where it is implemented |
| --- | --- | --- |
| Detect decision models before the first LLM call | §11.4.279 | `jev-detection.json`, gate `CM-JEV-DETECTION` |
| Install per agent (hook, MCP, skill, aliases) | §11.4.280 | `jev-setup.sh`, `skills/jev-decision-layer/`, `mcp/templates/jev-decisions.json.tmpl`, gate `CM-JEV-WIRING` |
| Bootstrap wizard, rerun on every constitution update | §11.4.281 | `scripts/jev/bootstrap.sh`, `scripts/post_update_hook.sh`, gate `CM-JEV-BOOTSTRAP-IDEMPOTENT` |
| Use all decision instances | §11.4.282 | capacity in `jev-detection.json` |
| Prove token reduction | §11.4.283 | BEFORE/AFTER harness extension, gate `CM-JEV-TOKEN-REDUCTION` |
| Pre-ladder routing stage (amends §11.4.231) | §11.4.284 | `CM-JEV-WIRING` (no decision endpoint in a chat config) |
| Shadow-first auto-tuning | §11.4.285 | `jev-calibrate.sh`, `jev-thresholds.json` |
| `llmctl` and `claude_toolkit` as submodules | §11.4.286 | `helix-deps.yaml`, `submodules/` |

Each anchor also has a `CM-COVENANT-114-<N>-PROPAGATION` gate. Whether
each of these files and gates exists in a given checkout is verified
with `ls scripts/jev scripts/gates | grep -i jev`, not by this table.

## Optimistic done with background verification (§11.4.290)

Operator rule of 2026-10-27: mark things done and release ASAP versions,
but always validate and verify against machine evidence in parallel, in the
background; when verification finds a problem, reopen the item; until it is
proved not done, consider it done. §11.4.290 makes that rule explicit
without weakening the anti-bluff covenant: it adds a separately named,
separately labelled state, and the words "fixed", "verified" and "passing"
stay evidence-gated exactly as before (§11.4.123 governs the words, this
anchor governs the planning and release decisions).

```mermaid
stateDiagram-v2
    [*] --> InProgress
    InProgress --> ProvisionalDone: implemented and wired, verification job scheduled
    ProvisionalDone --> VerifiedDone: machine verdict at or above the class floor, matching artifact and target
    ProvisionalDone --> Reopened: contrary evidence (automatic, never silent)
    ProvisionalDone --> ProvisionalDone: job overdue, labelled OVERDUE, neither promoted nor demoted
    VerifiedDone --> Reopened: later contrary evidence
    Reopened --> InProgress
```

| State | Counts as done for planning, roadmap, release scope | May be called verified / fixed / passing | Carried by |
| --- | --- | --- | --- |
| `PROVISIONAL-DONE` | yes | never | Status `Ready for testing` or `In testing` plus a `**Verification:** provisional` line |
| `VERIFIED-DONE` | yes | yes | the §11.4.33 closure value |
| `REOPENED` | no | no | Status `Reopened` plus `Reopened-Details` |

Reports state the two populations separately ("V verified + P provisional
(O overdue)", never a bare "N done"). A release may ship on provisional work
in provisional-eligible classes (data, default dev and pre-release) and its
changelog lists VERIFIED, PROVISIONAL (pending job, target, due, command),
REOPENED and OVERDUE separately. The tracker's Status set is a closed schema
value, which is why the state rides on the `Verification:` line and not on a
new Status word. Gate `CM-PROVISIONAL-DONE-ANCHOR-WIRED`
(`scripts/gates/cm_provisional_done_anchor_wired.sh`, paired mutation test
beside it, run on every pull by `scripts/post_update_hook.sh`) proves the rule
is present and cross-referenced in the canon, the four mirrors, the lifecycle
skill and the generated index and catalog. It does not prove that a consuming
project's tracker carries the line, schedules the job or executes the reopen;
that item-level seam is each consumer's own tracked work.

## Token and speed machinery

| Piece | Path | Purpose |
| --- | --- | --- |
| Token-efficiency library | `scripts/token_efficiency/` | context compactor, scoped reads, shared library (tests in `tests/token_efficiency/`) |
| Action registry | `actions/registry.yaml` | the 19 registered prefix actions (`BACKGROUND`, `REMINDER`, `CRITICAL`, `IMPORTANT`, `NOTE`, `BUG`, `TASK`, `ISSUE`, `FEATURE` and ten sub-system shortcuts) |
| Subagent tiering | `actions/subagent_tiering.yaml`, `scripts/subagent_tier.sh` | lightest-capable model tier per task (§11.4.231) |
| Terse output guidance | `actions/terse_output_guidance.md` | short-form agent output |
| Accounting | `scripts/token_accounting.sh` | per-call token accounting |
| Prompt caching | `scripts/enable_prompt_caching_check.sh` | cache-warm check for the core |
| Fast-cycle machinery | `scripts/fastcycle/` | review-record gates, sampling boundary matrix, timing and golden evidence |

## Credential scanning

The scanner library lives here: `scripts/hooks/credential_scan_lib.sh`
(with its carrier-strip rules, the latest being #36 and #37 — the
synthetic-PEM and reserved-documentation-TLD false positives) and the
suites `test_credential_scan_lib.sh`,
`test_credential_scan_lib_akia_literal_free.sh` and
`test_credential_scan_lib_subsuite_mutation_test.sh`. Whether a consumer
runs the scan on every commit is the consumer's decision: the reference
consumer (ATMOSphere) made it **opt-in** by operator mandate (2026-10-17)
through a shared switch, `ATMOSPHERE_CREDSCAN=1`, which is a consumer
mechanism and not part of this repository. The rule itself is unchanged
and universal: §11.4.10 forbids committing secrets, and a skipped scan
is always announced, never silent.

## Dependency submodules

The constitution is a hub (the §11.4.28(C) depth-1 carve-out): it hosts
27 submodules under `submodules/`. Ten are own-org and are declared in
`helix-deps.yaml` (§11.4.31); seventeen are third-party skill, tool and
reference repositories pinned read-only. Pins below are the recorded
gitlinks.

Own-org (declared in `helix-deps.yaml`):

| Submodule | Remote | Pin | Role |
| --- | --- | --- | --- |
| `docs_chain` | `vasic-digital/docs_chain` | `8e0abe0` (tag `helixcode-v1.1.0` + 12) | §11.4.106 documentation-and-database sync/verify engine |
| `continuum` | `vasic-digital/continuum` | `4639347` | §11.4.207 instant multi-stream resume engine |
| `anti_bluff` | `vasic-digital/anti_bluff` | `d060d08` | shared anti-bluff verification primitives (§11.4) |
| `session_orchestrator` | `vasic-digital/session_orchestrator` | `78b77bb` | §11.4.187 multi-track ruler substrate |
| `token_optimizer` | `vasic-digital/token_optimizer` | `2002db5` | §11.4.141 token-optimization engine |
| `helix_perf_cache` | `HelixDevelopment/helix_perf_cache` | `6adcfb2` | shared build/test result cache with fingerprint invalidation |
| `llmctl` | `vasic-digital/llmctl` | `f42bad6` (main, describe `helixconstitution-v70-68-gf42bad6`) | §11.4.277 model manager and validation gate; §11.4.286 decision-layer dependency — nests no own-org repository (resolves the canon, `containers` and `superspec` via `lib/resolve_deps.sh`); depth-1 only, **never** initialised recursively because it nests third-party `llama.cpp` and `colibri` (`recursive_init: false`, checked by `CM-LLMCTL-SUBMODULE-NONRECURSIVE` and `CM-HUB-ENGINE-NO-OWNORG-NESTING`) |
| `containers` | `vasic-digital/Containers` | `919ad1e` (main, describe `helixcode-v1.1.0-159-g919ad1e`) | §11.4.76 / §11.4.161 rootless container orchestration layer, provided flat so engines resolve it instead of nesting it |
| `claude_toolkit` | `vasic-digital/claude_toolkit` | `adae02d` (tag `claude_toolkit-1.32.0`) | multi-alias / provider toolkit (§11.4.196 / §11.4.198); §11.4.286 decision-layer dependency — nests no own-org repository (resolves the canon, `containers`, `challenges`, `LLMsVerifier` and `claude-code-router` flat via `scripts/resolve_deps.sh`) and ships its own `helix-deps.yaml`; depth-1 only, **never** initialised recursively because it nests the third-party Go toolchain (`submodules/go`) (`recursive_init: false`, checked by `CM-HUB-ENGINE-NO-OWNORG-NESTING`) |
| `design-toolkit` | `vasic-digital/design-toolkit` | `4ddc964` (tag `v0.2.2` + 14) | §11.4.162 OpenDesign design-token and brand-contract engine |

Third-party (pinned, not modified here): `agentic-validation`
(Tyler-R-Kendrick/agentic_validation), `claude-video`
(bradautomates/claude-video, `v0.3.2`), `donespec` (xryv/DoneSpec,
`v1.0.0` + 1), `mcp-audio-tweaker` (DeveloperZo/mcp-audio-tweaker),
`MVT` (rdkcentral/MVT, `v2.9.0` + 177, with its own nested
`js_mse_eme`), `polyscreen-mcp` (Zyzto/polyscreen-mcp, `v0.9.0` + 1),
`repo-proof` (Gary06868/repo-proof), `repo-qa`
(okwinds/skills-runtime-sdk, `v0.1.12` + 9), `skill-doctor`
(KalarisLabs/Skill-Doctor, `v0.1.0` + 16), `verfix`
(verfix-dev/verfix, `v0.2.1` + 78), `verification`
(ArcBlock/agent-skills), `verify` (KeyValueSoftwareSystems/maestro),
`video-quality-mcp` (hlpsxc/video-quality-mcp), `watch-skill`
(oxbshw/watch-skill, `deepwatch-v0.1.4`) and `wave-dpctf`
(cta-wave/device-observation-framework, `v2.1.0` + 9), plus `superspec`
(WangX0111/superspec, `v1.0.2`, MIT) and `open_design` (nexu-io/open-design,
Apache-2.0, the §11.4.162 reference checkout), both declared in
`helix-deps.yaml` with `third_party: true`.

`submodules-catalogue.md` is the separate inventory of every
owned-by-us repository under `vasic-digital` and `HelixDevelopment`
(§11.4.74), categorised into capability groups.

### Dependency manifests (§11.4.31)

Every own-org repository — your project root, every repository under
`<root>/submodules/`, the `constitution` hub and every repository under
`<root>/constitution/submodules/` — carries a tracked `helix-deps.yaml`.
One engine checks and generates them, by reference from this submodule:

```bash
bash submodules/constitution/scripts/deps_manifest/verify_helix_deps_manifests.sh --root .            # check the whole tree (standard layout)
bash submodules/constitution/scripts/deps_manifest/verify_helix_deps_manifests.sh --scaffold . --write # first manifest for a new project
# legacy layout: the same scripts under constitution/scripts/deps_manifest/
```

The gate `CM-HELIX-DEPS-MANIFEST-PRESENT`
(`scripts/gates/cm_helix_deps_manifest_present.sh`) runs it on every pull.
Documentation:
[user guide](docs/guides/dependency_manifest_user_guide.md) ·
[manual](docs/manuals/dependency_manifest_manual.md) ·
[FAQ](docs/faq/dependency_manifest_faq.md).

### Keeping every upstream current

`scripts/sync/sync_all_upstreams.sh` fetches every remote of the project and of every submodule at
every depth, reports ahead / behind / diverged / unreachable state and the pin state of every submodule,
and with `--apply` integrates by fast-forward only (never push, commit, rebase, reset or force). A fetch
never deletes a ref or a tag, no repository hook or fsmonitor runs, and a git call that gives no answer
is never read as "absent" or "clean": the run is `BLIND` (exit 6), or `INCONCLUSIVE` (exit 5) when a call
only ran out of time, and the repository concerned is not written. Every write first re-reads the state it
depends on, a pin you staged is never replaced (`gitlink-staged:<path>`, attention), and a stop signal ends
in a report (`INTERRUPTED`, exit 8). Every run writes JSON and TSV evidence.

```bash
bash submodules/constitution/scripts/sync/sync_all_upstreams.sh --check            # fetch + report, change nothing
bash submodules/constitution/scripts/sync/sync_all_upstreams.sh --apply --interactive  # ask, then fast-forward
bash submodules/constitution/scripts/setup.sh --sync-upstreams=ask                   # during first-time setup
```

The gate `CM-SYNC-UPSTREAMS-FF-ONLY` (`scripts/gates/cm_sync_upstreams_ff_only.sh`) holds the engine to
its allow-list; `post_update_hook.sh` runs a read-only check after every pull. Documentation:
[user guide](docs/guides/sync_upstreams_user_guide.md) ·
[manual](docs/manuals/sync_upstreams_manual.md) ·
[FAQ](docs/faq/sync_upstreams_faq.md) ·
[design](docs/design/sync_all_upstreams_design.md).

## Tooling map

| Path | Contents |
| --- | --- |
| `scripts/gates/` | 170 mechanism gates (measured 2026-10-28 with `compute_badges.sh --facts`), 102 of them anchor-propagation gates, each with a paired mutation test or an outside self-test; the gate ledger, deferral and ratchet data files; `lib_badge_row.sh`, `lib_doc_manifest.sh` and other shared libraries |
| `scripts/anchors/` | anchor library, `constitution_generate.py` (regenerates `constitution_index.yaml` and the groups), link check, wiring audit |
| `scripts/hooks/` | PreToolUse guards (forbidden commands, branch consistency, track labels, work-track binding, evidence-store writes, destructive paths — §11.4.287, shipped but not registered in any user settings) and the credential scanner |
| `scripts/multitrack/` | the §11.4.187 ruler: up/down, claim registry, device lock, fallback monitor, supervisor, host budget |
| `scripts/codegraph/`, `scripts/lumen/` | the single-writer CodeGraph entry, scope renderer and guard, index watchdog; Lumen scope generator and benchmark |
| `scripts/workable-items/`, `scripts/reporting/` | the workable-items engine and the `ISSUE` / `BUG` / `TASK` / `FEATURE` reporting engine |
| `scripts/fastcycle/` | fast-development-cycle gates, review records, timing, sampling |
| `scripts/skill_activation/` | on-demand skill activation (§11.4.272) |
| `scripts/translation/`, `scripts/render/` | the HelixTranslate pipeline wrappers and the governance-twin renderer (`render-governance-twins.sh`) |
| `scripts/jev/` | the decision-layer wizard and tools (§11.4.279–§11.4.286): `bootstrap.sh`, `jev-setup.sh`, `jev-gate.sh`, `jev-calibrate.sh`, `jev-stats.sh` |
| `scripts/badges/` | `compute_badges.sh` — the README badge computer (this page) |
| `scripts/doc_integrity/` | cross-document consistency validator (§11.4.186) |
| `skills/` | `action-prefix-system`, `media-validator`, `multitrack`, `reporting-workable-items`, `scheduled-work-queue`, `session-sync`, `skill-catalog`, `workable-item-lifecycle`, `jev-decision-layer` |
| `plugins/` | `helix` (prefix commands), `scheduled-work` |
| `mcp/` | MCP server definitions (`media-validator-mcp.json`, `scheduled-work-mcp.json`; `templates/jev-decisions.json.tmpl` is a render template, not a live config) |
| `templates/` | templates for project Constitution / CLAUDE / AGENTS / QWEN files and the starting `helix-deps.yaml` (§11.4.31) |
| `docs/` | the documentation tree, grouped by audience in the Documentation Map below: [manuals](docs/manuals/README.md), [guides](docs/guides/README.md), [FAQs](docs/faq/README.md), [diagrams](docs/diagrams/README.md), [script guides](docs/scripts/README.md), [QA evidence](docs/qa/README.md), [changelogs](docs/changelogs/README.md), [research corpora](docs/research/README.md), plus [agent guardrails](docs/AGENT_GUARDRAILS.md), the [owed-gate register](docs/owed_gate_implementations.md) and the [actions manual set](docs/actions/README.md) |
| `scripts/deps_manifest/` | the §11.4.31 manifest verifier + skeleton generator (`verify_helix_deps_manifests.sh`) |
| `scripts/audit/` | the §11.4.261 zero-findings audit sweep ([guide](docs/scripts/zero_findings_sweep.md), checked-in [ledger](docs/findings/zero_findings_ledger.jsonl), [ratchet](docs/findings/zero_findings_ratchet.tsv) and [class-kind registry](docs/findings/zero_findings_class_kinds.tsv); ten closed classes, `--selftest` proves each detector fires, and the summary reports `CODE_TOTAL` (code findings) apart from `UNIMPLEMENTED_GATE_DEBT` (promise-list rows) — each on its own ceiling) |

## How to consume

### 1. Add the submodule

```bash
git submodule add git@github.com:HelixDevelopment/HelixConstitution.git submodules/constitution

# Pin to a release tag for reproducibility (recommended)
cd submodules/constitution
git checkout helixconstitution-v73
cd ../..
git add submodules/constitution
git commit -m "chore: add Helix Constitution submodule pinned to helixconstitution-v73"
```

The `submodules/constitution` path is the standard; an existing `./constitution` layout remains supported. Or use the [one-command installer](#install--update-with-one-command).

When teammates clone your project:

```bash
git clone --recurse-submodules <your-project-url>
# or if already cloned:
git submodule update --init --recursive
```

`submodules/llmctl` and `submodules/claude_toolkit` are the exceptions
(`recursive_init: false` in `helix-deps.yaml`): initialise them one level
deep only (`git submodule update --init submodules/llmctl
submodules/claude_toolkit`), never with `--recursive`. llmctl no longer
vendors this constitution (it resolves it, `containers` and `superspec`
via `lib/resolve_deps.sh`), but it nests the third-party `llama.cpp` and
`colibri`, which are never initialised recursively. claude_toolkit (pin
`1f6dad3`) no longer nests any own-org repository either — it resolves this
constitution and its siblings flat via `scripts/resolve_deps.sh` and ships a
tracked `helix-deps.yaml` — but it nests the third-party Go toolchain
(`submodules/go`), which is never initialised recursively. Measured
2026-10-22: `CM-HUB-ENGINE-NO-OWNORG-NESTING` and
`CM-HELIX-DEPS-MANIFEST-PRESENT` both PASS for every engine.

### 2. Wire the inheritance

Add a clearly-marked pointer at the top of your project's root
`CLAUDE.md` (standard layout: the submodule lives at `submodules/constitution`):

```markdown
## INHERITED FROM submodules/constitution/CLAUDE.md

All rules in `submodules/constitution/CLAUDE.md` (and the
`submodules/constitution/Constitution.md` it references) apply
unconditionally. Project-specific rules below extend them; they never
weaken them.

@submodules/constitution/CLAUDE.md
```

Same for `AGENTS.md` (any AI-agent tooling), `QWEN.md` and `GEMINI.md`:

```markdown
> Base agent rules: `submodules/constitution/AGENTS.md` — READ IT FIRST.
> The base file is authoritative for any topic not covered here.
```

And for your project Constitution:

```markdown
This constitution **extends** the Helix Universal Constitution at
`submodules/constitution/Constitution.md`. All clauses there apply unless
explicitly overridden below with an explicit `Override §X.Y`
section.
```

Projects still on the legacy layout (submodule at `./constitution`) use the same text with `constitution/...` in place of `submodules/constitution/...`.

### 3. Keep always-loaded context small

Do not paste the canon into the files your agents load every turn — the
measured cost of doing so is the reason the progressive layer exists.
Keep the always-loaded files small, point at the rules, and let agents
pull them on demand: `progressive/core.md` plus the MCP server
(`progressive/surfaces/mcp.json.template`), or the
`helix-constitution` skill and plugin. §11.4.141 (M2–M9) states the
budget rules; the consumer enforces its own byte budget.

### 4. Set up the multi-upstream push

From the **constitution submodule's** root directory:

```bash
cd constitution
bash install_upstreams.sh
```

This reads every `upstreams/*.sh` declaration and configures matching
git remotes locally; after it, a single `git push origin` reaches every
provider.

### 5. Verify inheritance with an automated test

Every consuming project should ship a test that verifies the
constitution submodule is present, at the expected pinned revision, and
that the project's `CLAUDE.md` / `AGENTS.md` / `QWEN.md` /
`Constitution.md` all reference it (the reference implementations are
the ATMOSphere project's `test_constitution_inheritance.sh` and the
Herald project's `tests/test_constitution_inheritance.sh`; this
repository's `meta_test_inheritance.sh` proves the gate catches a
deletion of the §11.4 anchor). A consumer that records the pinned
commit in a `.constitution-pin` file must re-record it after every bump
— `progressive/validate_submodule.py` compares that file with this
repository's `HEAD`.

## Multi-upstream topology

This repository declares seven upstreams in `upstreams/*.sh` (the file is
the source of truth; `bash install_upstreams.sh` turns it into remotes).
After `bash install_upstreams.sh`, `origin` has one fetch URL (GitHub) and one
push URL per declared upstream, so `git push origin <branch>` fans out to all of
them. A checkout whose remotes were set up another way (for example one named
remote per upstream and no `origin`) does not fan out through `origin`; push it
with `scripts/sync/push_all_upstreams.sh --repo . --sha <sha> --apply`, which
fast-forward pushes the commit to every push URL of every remote and of every
`upstreams/*.sh` recipe that lacks it (dry run without `--apply`).

| Recipe | URL |
| --- | --- |
| `github.sh` (primary, `origin` fetch) | `git@github.com:HelixDevelopment/HelixConstitution.git` |
| `vasic_digital_github.sh` | `git@github.com:vasic-digital/HelixConstitution.git` |
| `gitlab.sh` | `git@gitlab.com:helixdevelopment1/helixconstitution.git` |
| `vasic_digital_gitlab.sh` | `git@gitlab.com:vasic-digital/HelixConstitution.git` |
| `gitflic.sh` | `git@gitflic.ru:helixdevelopment/helixconstitution.git` |
| `gitverse.sh` | `git@gitverse.ru:helixdevelopment/HelixConstitution.git` |
| `m3w.sh` | `ssh://git@git.m3w.org:2222/Helix/constitution.git` |

**The Constitution project itself has NO Codeberg mirror (operator decision
2026-12-09); Codeberg support remains for projects that incorporate the
Constitution** (opt-in recipe `templates/upstreams/codeberg.sh.example`, the
release engine's `codeberg` platform, the Gitea/Forgejo forge and issue-sync
adapters). Details: [forges and mirrors](docs/forges_and_mirrors.md).

Every commit and every tag MUST reach every declared upstream; never
force-push (§11.4.113).

## Verification

```bash
# Machine-derived facts and badge row (this page)
bash scripts/badges/compute_badges.sh --facts
bash scripts/badges/compute_badges.sh --check      # README badge row == computed row
bash scripts/badges/compute_badges.sh --selftest   # golden-good / golden-bad / negative-control

# README quality-badge family (§11.4.259)
bash scripts/gates/cm_readme_badge_row_at_top.sh --root .
bash scripts/gates/cm_badge_closed_color_vocabulary.sh --root .
bash scripts/gates/cm_badge_machine_derived_source.sh --root .
bash scripts/gates/cm_badge_self_validated.sh --root .

# Index and progressive layer
bash scripts/gates/cm_constitution_index_fresh.sh --root .
python3 -I progressive/validate_structure.py
python3 -I progressive/validate_behavior.py
python3 -I progressive/validate_tokens.py      # UNCONFIRMED (exit 3) without a live provider measurement
python3 -I progressive/validate_submodule.py   # needs the consumer's .constitution-pin
python3 -I progressive/validate_evidence.py
```

Exit codes follow the gate convention: 0 pass, 1 fail, 2 blind (a source
of truth could not be read — never a pass), 3 unconfirmed. The
provenance of every badge is declared in `docs/BADGES.md`.

## Versioning and releases

Releases are tagged `helixconstitution-vNN` (annotated, project-prefixed
per §11.4.151) and published to all six remotes. The release notes live
in `CHANGELOG.md`, newest first; each tag also has a GitHub release on
both GitHub repositories and a GitLab release on both GitLab
repositories. Consuming projects pin a specific tag and upgrade
deliberately. The older `v1.0.0` (2026-07-24) and `helixcode-v1.1.0`
tags are kept for history.

| Tag | Date | Notes |
| --- | --- | --- |
| (unreleased, no tag) | 2026-10-27 | §11.4.290 optimistic done with parallel background verification, merged on top of v72; see the top entry of `CHANGELOG.md` |
| (unreleased, no tag) | 2026-10-28 | §11.4.291 capacity-aware decision-model placement; see the top entry of `CHANGELOG.md` |
| (unreleased, no tag) | 2026-11-03 | §11.4.292 reproduce first; see the top entry of `CHANGELOG.md` |
| (unreleased, no tag) | 2026-11-03 | §11.4.293 scope discipline and image no-worse proof; see the top entry of `CHANGELOG.md` |
| `helixconstitution-v72.2` | 2026-10-30 | §11.4.291 capacity-aware decision-model placement, §11.4.230(F) continuous release train, §11.4.276(G) five-round review cap, llmctl v3.4.0 |
| `helixconstitution-v72.1` | 2026-10-28 | §11.4.290 optimistic done with parallel background verification (merged on top of v72), credscan, hub engine pins, propagation-family fixes |
| `helixconstitution-v72` | 2026-10-27 | destructive-path safeguard §11.4.287, all work on `main` §11.4.288, no stubs or mocks as evidence §11.4.289, Jev hardening |
| `helixconstitution-v71` | 2026-10-23 | decision layer (Jev) §11.4.279–§11.4.286, label-sync, mandatory `helix-deps.yaml`, hub-engine resolution |
| `helixconstitution-v70` | 2026-10-19 | progressive-disclosure layer, optimization audit and remediation, §11.4.141 M2–M9, §11.4.277 / §11.4.278 and llmctl, gate hardening, README badge computer |
| `helixconstitution-v69` | 2026-10-05 | process-safety, release-engineering, anti-slop and review-round-budget round (14 anchors, 19 extensions) |
| `helixconstitution-v68` | 2026-08-18 | monolithic amendment round (22 anchors, 5 extensions) |

Per §11.4.73, consuming projects that maintain a main specification
document follow the two-axis rule: primary `V<N>` for major rewrites,
secondary `Revision N` (in the metadata table) for additive changes
within a primary version.

## Contents

| File or directory | Purpose |
| --- | --- |
| `Constitution.md` | **The canonical universal constitution.** All clauses are project-agnostic. |
| `CLAUDE.md`, `AGENTS.md`, `QWEN.md`, `GEMINI.md` | Per-agent views of the constitution, kept in lockstep (§11.4.157). |
| `CLAUDE_ANCHORS_FULL.md` | Full anchor text for Claude Code. |
| `constitution_index.yaml`, `groups/` | Generated anchor index and the 12 topical group files. |
| `progressive/` | The progressive-disclosure layer (see above). |
| `CHANGELOG.md` | Release notes and version log. |
| `helix-deps.yaml` | Own-org dependency manifest (§11.4.31); every own-org repository carries one, checked by `scripts/deps_manifest/verify_helix_deps_manifests.sh`. |
| `submodules/`, `submodules-catalogue.md` | Dependency submodules and the owned-repository inventory. |
| `scripts/`, `tests/`, `skills/`, `plugins/`, `mcp/`, `actions/`, `config/` | Tooling, tests, skills, plugins, MCP definitions, prefix-action registry, gate configuration. |
| `docs/` | The documentation tree; its Documentation Map below groups every document by audience — [manuals](docs/manuals/README.md), [guides](docs/guides/README.md), [FAQs](docs/faq/README.md), [diagrams](docs/diagrams/README.md), [script guides](docs/scripts/README.md), [QA evidence](docs/qa/README.md), [research corpora](docs/research/README.md), plus [agent guardrails](docs/AGENT_GUARDRAILS.md), the [owed-gate register](docs/owed_gate_implementations.md), the [actions manual set](docs/actions/README.md) and [BADGES.md](docs/BADGES.md). |
| `templates/` | Templates for project-specific Constitution / CLAUDE / AGENTS / QWEN files and `helix-deps.yaml.template` (§11.4.31). |
| `upstreams/`, `install_upstreams.sh` | One `.sh` declaration per upstream remote and the installer (no Codeberg for this repository: [forges and mirrors](docs/forges_and_mirrors.md); consumer opt-in recipe in `templates/upstreams/`). |
| `find_constitution.sh`, `meta_test_inheritance.sh` | Locate this submodule from any nesting depth; sentinel test for the inheritance gate. |
| `docs/jev/` | The decision-layer (Jev) operator documents. |
| `docs/operator_decisions/` | Records of operator decisions relayed to the conductor (not verbatim): [2026-11-11 relayed decisions](docs/operator_decisions/2026-11-11_relayed_decisions.md); [2026-11-16 release landing](docs/operator_decisions/2026-11-16_release_landing.md) (PROVISIONAL); [D15 decision note, 2026-12-05](docs/operator_decisions/2026-12-05_d15_toon_prerequisite_decision.md); the relayed decisions of 2026-12-01 to 2026-12-24 are indexed in [docs/operator_decisions/README.md](docs/operator_decisions/README.md). |
| `docs/requests/` | Change requests to this repository from consuming projects, each with its status and tracker item: [consumer Constitution change requests](docs/requests/constitution_requests.md) (backlog, CON-600). |
| `LICENSE` | Apache License 2.0, governing the constitution text itself. |

Agents work only with Markdown (operator order 2026-10-26): the
`.html` / `.pdf` / `.docx` siblings of the Markdown files are generated
twins, they are never hand-edited, and they are produced only when the
`formats_export` switch (`config/formats_export.conf`, shipped `false`) is
enabled (`DOCS_EXPORT=1`, or `enabled=1` in a consuming repository's
`docs/context/doc_export.policy`), by `scripts/render/render-governance-twins.sh`.
With the switch off the `Twins` badge is gray ("markdown only") and no twin
is produced, demanded or checked; with it on, a stale or missing twin turns
the badge amber (declared pending in the `Constitution.md` header) or red.

## Contributing

Universal status has to be **earned**, not assumed. Project-specific
content does NOT belong here. When in doubt, classify a rule as
project-specific and keep it in the consuming project's own
Constitution.

A rule is **universal** only if ALL are true:

1. It would be true for at least 3 unrelated projects across different
   domains.
2. It does not reference a specific service / schema / port / topic /
   table / vendor / hardware unique to one project.
3. It encodes a *policy* or *principle*, not a *configuration value*.
4. Removing it from any consuming project would be just as wrong as
   removing it from any other.

A rule is **project-specific** if any are true:

- Mentions a specific service, package, topic, table, ML model,
  protocol version, hardware, or vendor.
- Encodes a numeric threshold tuned for one codebase (coverage %,
  latency SLOs, retry counts).
- Describes a workaround for a bug or quirk in a dependency this
  project uses.

A rule that lands without its enforcing seam is, by §11.4.227, a rule
only in words: gate code is a separate work item, and the gate ledger
(`scripts/gates/gate_ledger_baseline.txt`, deferrals in
`gate_ledger_deferrals.tsv`) counts the debt and may only shrink.

## License

Apache License 2.0 — see `LICENSE`.

<!-- doc-link-section:begin -->
## Tracked-Items + Status Documents

Every tracked-items and status document, with the revision literal read out of its own
header (§11.4.44 — never from mtime or the commit log). Generated by
`scripts/testing/update_readme_doc_links.sh` (§11.4.57); do not hand edit these rows.
The HTML/PDF columns show `—` where that sibling has not been produced, rather than
implying it exists (§11.4.60 keeps the three formats in sync when export is enabled).

| Document | Last modified | Revision | Markdown | HTML | PDF |
|---|---|---|---|---|---|
| Issues | 2026-12-09T14:18:29Z | 5 | [md](docs/Issues.md) | [html](docs/Issues.html) | [pdf](docs/Issues.pdf) |
| Issues_Summary | 2026-12-22T02:42:49Z | 13 | [md](docs/Issues_Summary.md) | [html](docs/Issues_Summary.html) | [pdf](docs/Issues_Summary.pdf) |
| Fixed | 2026-12-09T14:18:35Z | 4 | [md](docs/Fixed.md) | [html](docs/Fixed.html) | [pdf](docs/Fixed.pdf) |
| Fixed_Summary | 2026-12-09T14:19:57Z | 6 | [md](docs/Fixed_Summary.md) | [html](docs/Fixed_Summary.html) | [pdf](docs/Fixed_Summary.pdf) |
| CONTINUATION | 2027-01-01T22:31:22Z | 35 | [md](docs/CONTINUATION.md) | [html](docs/CONTINUATION.html) | [pdf](docs/CONTINUATION.pdf) |
| codegraph/Status | 2026-12-05T08:53:42Z | 5 | [md](docs/codegraph/Status.md) | [html](docs/codegraph/Status.html) | [pdf](docs/codegraph/Status.pdf) |
| codegraph/Status_Summary | 2026-12-21T00:34:44Z | 4 | [md](docs/codegraph/Status_Summary.md) | [html](docs/codegraph/Status_Summary.html) | [pdf](docs/codegraph/Status_Summary.pdf) |

<!-- doc-link-section:end -->

## Documentation Map

Every project document is reachable from here (§11.4.212 — no document may be an orphan), grouped by
**audience** rather than by file path (§11.4.59). Start with this map, not with `find`.

This map is **hand maintained**. The `Tracked-Items + Status Documents` table above is **generated**
(§11.4.57) and is the tracker ledger — one row per tracker and status document, with the revision
literal read out of that document's own header — not a general index. Reachability is measured, never
assumed: `python3 scripts/testing/doc_reachability_report.py --check` walks the links out of this file
to a fixpoint and exits non-zero naming every document it cannot reach.

**Mission records (v74 production-readiness).** Every phase artefact — prompt archaeology and item
census, gap analysis and danger zones, the SpecKit lifecycle, build and test-type coverage,
documentation sync, release readiness, and the LLM Catalog live-integration loop — is indexed at
[docs/mission/README.md](docs/mission/README.md). That index is hand maintained and is linked from
here, OUTSIDE the generated `doc-link-section` block, on purpose: an earlier generator run replaced
everything between its markers and silently dropped the only link to it, orphaning 24 documents until
`cm_doc_reachability` caught it (§11.4.212).

### Start here, by audience

| Audience | Start here |
| --- | --- |
| **Governance rules** — everyone, first | [Constitution.md](Constitution.md) (the canonical universal clauses), the lockstep per-agent views [AGENTS](AGENTS.md) / [CLAUDE](CLAUDE.md) / [QWEN](QWEN.md) / [GEMINI](GEMINI.md) (§11.4.157), the [progressive-disclosure layer](progressive/) (§11.4.141), the [anchor groups](groups/) and [constitution_index.yaml](constitution_index.yaml) |
| **End user / operator** — installing, updating, running it | [quick start](docs/guides/quick_start.md) → [installer manual](docs/manuals/installer_manual.md) · [guide](docs/guides/installer_user_guide.md) · [FAQ](docs/faq/installer_faq.md); then [setup.sh](docs/guides/setup_script.md), [update.sh](docs/guides/update_script.md), the [constitution command](docs/guides/constitution_command_guide.md), the [decisions wizard](docs/guides/decisions_wizard_guide.md) and [troubleshooting](docs/jev/troubleshooting.md) |
| **Developer** — building on or extending it | [gate system](docs/manuals/gate_system_manual.md) · [guide](docs/guides/gate_system_guide.md) · [FAQ](docs/faq/gate_system_faq.md), [extensions](docs/manuals/extensions_manual.md), the [extensions catalogue](docs/extensions/EXTENSIONS_CATALOG.md) (§11.4.228(C)), the [agent-extensions inventory manual](docs/manuals/agent_extensions_manual.md) + [FAQ](docs/faq/agent_extensions_faq.md) (§11.4.228/§11.4.280), [workable-items engine](docs/manuals/workable_items_manual.md), [CodeGraph tooling](docs/manuals/codegraph_tooling_manual.md), [Lumen](docs/manuals/lumen_manual.md), the tooling map above, and the [shell-instrument footgun checklist](docs/guides/shell_instrument_footguns.md) (§11.4.201(12)) |
| **QA / reviewer** | [QA evidence index](docs/qa/README.md), [release readiness](docs/qa/release-readiness.md), [gate coverage §11.4.239–§11.4.262](docs/gate_coverage_11_4_239_262.md), [owed gate implementations](docs/owed_gate_implementations.md), the [full-suite runner](docs/guides/full_suite_runner_guide.md) and [intake lint](docs/guides/intake_lint_guide.md) guides, [gate coverage ledger and deferrals](scripts/gates/gate_ledger_deferrals.tsv) |
| **Assurance and records** — what is claimed, on what evidence | [production readiness](docs/PRODUCTION_READINESS.md) (§11.4.260: component × invariant × evidence, the source of truth for the readiness badge), [SLSA level](docs/security/SLSA_LEVEL.md) (§11.4.246: current level, clause-by-clause evidence, target), [capability matrix](docs/services/CAPABILITY_MATRIX.md) (§11.4.254: boot invariants, capabilities offered, capabilities required), [operator request history](docs/requests/history.md) (§11.4.208: the request ledger), [badge provenance](docs/BADGES.md) and the [readiness gauge rules](docs/BADGES.md#readiness) |
| **Agent / conductor** | [AGENT_GUARDRAILS](docs/AGENT_GUARDRAILS.md), [CONTINUATION](docs/CONTINUATION.md), [MASTER_TODO](docs/jev/MASTER_TODO.md), [WORK_LOG](docs/jev/WORK_LOG.md), [multitrack](docs/manuals/multitrack_manual.md), [LLM alias health](docs/manuals/llm_alias_health_manual.md), [token efficiency](docs/manuals/token_efficiency_manual.md), [requests from consumers](docs/requests/) |
| **Releasing** | [releasing a project](docs/guides/releasing_a_project.md) (the task walkthrough), [release publishing](docs/guides/release_publishing_guide.md), [multiforge release](docs/guides/multiforge_release_guide.md), [release runbook](docs/qa/release-runbook.md) (the three operator acts), [release readiness](docs/qa/release-readiness.md) (per-gate evidence), the [release cut procedure](docs/release/), [CHANGELOG](CHANGELOG.md) and its [per-release index](docs/changelogs/README.md) |
| **Resuming a session** | [CONTINUATION](docs/CONTINUATION.md) — the single resumption file (§12.10) — then [MASTER_TODO](docs/jev/MASTER_TODO.md), [WORK_LOG](docs/jev/WORK_LOG.md) and the [recorded decisions](docs/jev/DECISIONS.md) (D17–D27: storage, alias ban, budget history, recorded incidents) |
| **Subscription-end handoff (2027-01-05)** | [handoff README](docs/handoff/2027-01-05/README.md) — resume procedure (type `continue` in a clean clone), operator-only items, the live PR table and the preserved work: 142 `preserve/*` branches on the `github` remote, listed in the [preservation inventory](docs/handoff/2027-01-05/preservation/INVENTORY.md) (re-count with `git ls-remote origin 'refs/heads/preserve/*'`), plus the [follow-up register](docs/handoff/2027-01-05/followup-register/REGISTER.md) |
| **Decisions, findings, research** | [DECISIONS](docs/jev/DECISIONS.md), [operator decisions](docs/operator_decisions/README.md), [findings](docs/findings/), the [prompt-history gap register](docs/audit/prompt_history_gaps_2026_12_27.md), the [§11.4.305 round-2 independent review](docs/reviews/s305/independent_review_r2.md), the CON-446/516/517 [round-3 follow-ups](docs/findings/con446_516_517_round3_followups_2026-12-20.md) and [structural findings](docs/findings/con446_516_517_structural_2026-12-21.md), the [scanner-cluster QA run](docs/qa/scanner_cluster_2026_12_20/README.md), the [discovery-channel ledger](docs/requests/discovery_channel.jsonl), [research](docs/research/README.md), the third-party [upstream fork register](docs/third_party/upstream_fork_register.md), [design](docs/design/), [proposals](docs/proposals/) |

### Per-component documentation (§11.4.257)

Every subsystem carries the manual + guide + FAQ trio. Each class also has its own index:
[manuals](docs/manuals/README.md) · [guides](docs/guides/README.md) · [FAQs](docs/faq/README.md).
Read the **manual** to understand a component, the **guide** to perform a task with it, and the **FAQ**
when it does not behave as documented.

| Component | Manual | Guide | FAQ |
| --- | --- | --- | --- |
| Gate system (pre-build gates, ledger, ratchet) | [manual](docs/manuals/gate_system_manual.md) | [guide](docs/guides/gate_system_guide.md) | [FAQ](docs/faq/gate_system_faq.md) |
| Installer, updater, setup wizard | [manual](docs/manuals/installer_manual.md) | [guide](docs/guides/installer_user_guide.md) | [FAQ](docs/faq/installer_faq.md) |
| CodeGraph tooling and its MCP surface | [manual](docs/manuals/codegraph_tooling_manual.md) | [guide](docs/guides/codegraph_tooling_guide.md) | [FAQ](docs/faq/codegraph_tooling_faq.md) |
| Lumen semantic index | [manual](docs/manuals/lumen_manual.md) | [guide](docs/guides/lumen_guide.md) | [FAQ](docs/faq/lumen_faq.md) |
| Release engine | [manual](docs/manuals/release_engine_manual.md) | [guide](docs/guides/release_publishing_guide.md) | [FAQ](docs/faq/release_engine_faq.md) |
| Pull-request delivery engine (§11.4.297) | [manual](docs/manuals/pr_delivery_engine_manual.md) | [guide](docs/guides/pr_delivery_task_guide.md) | [FAQ](docs/faq/pr_delivery_faq.md) |
| Forge tool and git-host adapters | [manual](docs/manuals/forge_tool_manual.md) | [supported providers](docs/guides/supported_git_providers.md) | [FAQ](docs/faq/forge_tool_faq.md) |
| Issue sync (§11.4.296, GitHub Issues to tracker) | [manual](docs/manuals/issue_sync_manual.md) | [guide](docs/guides/issue_sync_guide.md) | [FAQ](docs/faq/issue_sync_faq.md) |
| Workable-items tracker (§11.4.93) | [manual](docs/manuals/workable_items_manual.md) | [guide](docs/guides/workable_items_guide.md) | [FAQ](docs/faq/workable_items_faq.md) |
| Multitrack ruler (§11.4.187) | [manual](docs/manuals/multitrack_manual.md) | [guide](docs/guides/multitrack_guide.md) | [FAQ](docs/faq/multitrack_faq.md) |
| LLM alias health and native-first priority (§11.4.196) | [manual](docs/manuals/llm_alias_health_manual.md) | [guide](docs/guides/llm_alias_health_guide.md) | [FAQ](docs/faq/llm_alias_health_faq.md) |
| Token efficiency (§11.4.141) | [manual](docs/manuals/token_efficiency_manual.md) | [guide](docs/guides/token_efficiency_guide.md) | [FAQ](docs/faq/token_efficiency_faq.md) |
| Security scanners | [manual](docs/manuals/security_scanners_manual.md) | [guide](docs/guides/security_scanners_guide.md) | [FAQ](docs/faq/security_scanners_faq.md) |
| Credential scanning (§11.4.10) | [manual](docs/manuals/credscan_manual.md) | [guide](docs/guides/credscan_user_guide.md) | [FAQ](docs/faq/credscan_faq.md) |
| SonarQube registry authentication | [manual](docs/manuals/sonarqube_registry_auth_manual.md) | [guide](docs/guides/sonarqube_registry_auth_guide.md) | [FAQ](docs/faq/sonarqube_registry_auth_faq.md) |
| Destructive-path safeguard (§11.4.287) | [manual](docs/manuals/destructive_path_safeguard_manual.md) | [guide](docs/guides/destructive_path_safeguard.md) | [FAQ](docs/faq/destructive_path_safeguard_faq.md) |
| Review speed rules (§11.4.276(J)) | — | [guide](docs/guides/review_speed_process.md) | — |
| PR delivery metrics and speed baseline (WP-S0) | — | [guide](docs/guides/pr_metrics_guide.md) | — |
| Dependency manifests (§11.4.31) | [manual](docs/manuals/dependency_manifest_manual.md) | [guide](docs/guides/dependency_manifest_user_guide.md) | [FAQ](docs/faq/dependency_manifest_faq.md) |
| Upstream sync and parity | [manual](docs/manuals/sync_upstreams_manual.md) | [guide](docs/guides/sync_upstreams_user_guide.md) | [FAQ](docs/faq/sync_upstreams_faq.md) |
| Extensions: skills, MCP, per-platform wiring (§11.4.228) | [manual](docs/manuals/extensions_manual.md) | [guide](docs/guides/extensions_guide.md) | [FAQ](docs/faq/extensions_faq.md) |
| DeepWiki badge and its census | [manual](docs/manuals/deepwiki_badge_manual.md) | [guide](docs/guides/deepwiki_badge.md) | [FAQ](docs/faq/deepwiki_badge_faq.md) |
| Agent-stack posture: fail-open defaults, duplicate authority, unbounded hooks (CON-656) | [manual](docs/manuals/agent_stack_policy_manual.md) | [guide](docs/guides/agent_stack_safe_defaults_guide.md) | [FAQ](docs/faq/agent_stack_faq.md) |

### Diagrams (§11.4.258)

The diagram set lives in [docs/diagrams/](docs/diagrams/README.md) and covers the four canonical
classes: the [architecture](docs/diagrams/architecture.md) (services, ports, deployment topology), the
[data flow](docs/diagrams/data_flow.md) (how information moves between components, stores and outside
systems), the [lifecycles](docs/diagrams/lifecycles.md) (state machines and sequences for workable
items, long-ops, sessions, agents, deploys and builds) and the
[decision flow](docs/diagrams/decision_flow.md) (how a request becomes an action). Supporting views:
[trust model](docs/diagrams/trust_model.md), [safety and backup model](docs/diagrams/safety_backup_model.md),
[extension lifecycle](docs/diagrams/extension_lifecycle.md), [installer flow](docs/diagrams/installer_flow.md),
[update flow](docs/diagrams/update_flow.md), [mode detection](docs/diagrams/mode_detection.md),
[prompt rotation state](docs/diagrams/prompt_rotation_state.md),
[layout before/after](docs/diagrams/layout_before_after.md) and the
[agent selection sequence](docs/diagrams/agent_selection_sequence.md).

### Script guides (§11.4.18)

`docs/scripts/` holds one companion guide per documented `scripts/**` tool — 285 of them at this revision — and
[docs/scripts/README.md](docs/scripts/README.md) is their index, grouped by area. Start there rather
than with `find`. Reached most often directly: [`release_all`](docs/scripts/release_all.md),
[`ensure_release_shim`](docs/scripts/ensure_release_shim.md),
[`update_readme_doc_links`](docs/scripts/update_readme_doc_links.md),
[`compute_badges`](docs/scripts/compute_badges.md),
[`zero_findings_sweep`](docs/scripts/zero_findings_sweep.md) and
[`doc_revision_bump`](docs/scripts/doc_revision_bump.md).

#### Guides the index does not list yet

The index is hand maintained and has fallen behind: the guides below exist and are reachable here, but
none has its row in `docs/scripts/README.md` yet. Each is owed a row (§11.4.18, debt measured with
`python3 scripts/testing/doc_reachability_report.py --report`), and until those rows land this table is
their only path from the entry point.

| Area | Guides |
| --- | --- |
| Upstream sync and parity (`scripts/sync/`) | [`sync_all_upstreams`](docs/scripts/sync_all_upstreams.md), [`push_all_upstreams`](docs/scripts/push_all_upstreams.md), [`verify_upstream_parity`](docs/scripts/verify_upstream_parity.md), [`verify_constitution_latest`](docs/scripts/verify_constitution_latest.md), [`sync_step_lib`](docs/scripts/sync_step_lib.md), [`fixture_lib`](docs/scripts/fixture_lib.md), [`inproc_driver`](docs/scripts/inproc_driver.md), [`race_git_shim`](docs/scripts/race_git_shim.md), [`robustness_checks`](docs/scripts/robustness_checks.md) |
| Agent-stack posture (`scripts/agent_stack/`) | [`agent_stack_lib`](docs/scripts/agent_stack_lib.md), [`verify_agent_stack_policy`](docs/scripts/verify_agent_stack_policy.md), [`apply_agent_stack_policy`](docs/scripts/apply_agent_stack_policy.md), [`cm_agent_stack_no_fail_open`](docs/scripts/cm_agent_stack_no_fail_open.md), [`agent_wiring_verdict`](docs/scripts/agent_wiring_verdict.md) |
| Git-host adapters (`scripts/forge/`) | [`forge`](docs/scripts/forge.md), [`common`](docs/scripts/common.md), [`credentials`](docs/scripts/credentials.md), [`http`](docs/scripts/http.md), [`live_probe`](docs/scripts/live_probe.md), [`github`](docs/scripts/github.md), [`gitlab`](docs/scripts/gitlab.md), [`gitea`](docs/scripts/gitea.md), [`gitflic`](docs/scripts/gitflic.md), [`gitverse`](docs/scripts/gitverse.md) |
| Shared libraries (`scripts/lib/`) | [`constitution_layout`](docs/scripts/constitution_layout.md), [`default_scan_root`](docs/scripts/default_scan_root.md), [`doc_class_set`](docs/scripts/doc_class_set.md), [`gate_env_override`](docs/scripts/gate_env_override.md), [`hook_install`](docs/scripts/hook_install.md), [`protected_paths`](docs/scripts/protected_paths.md), [`safe_rm`](docs/scripts/safe_rm.md), [`setup_prompt_extract`](docs/scripts/setup_prompt_extract.md), [`third_party_prune`](docs/scripts/third_party_prune.md), [`tmp_run_dir`](docs/scripts/tmp_run_dir.md), [`user_bus_env`](docs/scripts/user_bus_env.md) |
| Testing and export tooling (`scripts/testing/`) | [`update_readme_badges`](docs/scripts/update_readme_badges.md), [`validate_export_html`](docs/scripts/validate_export_html.md), [`escape_unknown_html_tags`](docs/scripts/escape_unknown_html_tags.md), [`test_doc_header_scaffold`](docs/scripts/test_doc_header_scaffold.md), [`test_generate_summaries`](docs/scripts/test_generate_summaries.md) |

### Evidence (§11.4.5 / §11.4.262)

Captured run artefacts live under [docs/qa/](docs/qa/README.md), one directory per cycle, each with its
own `VERIFICATION.md`: RED on the pre-fix artefact, GREEN at HEAD, the target it ran on and the scope of
what that run does and does not prove. Recent examples: the [nine-item bug
audit](docs/qa/bug-audit-2026-12-03/VERIFICATION.md), the
[update.sh](docs/qa/update-rev3/VERIFICATION.md) and [setup.sh](docs/qa/setup-rev4/VERIFICATION.md)
reviews, and the [claim-audit review round of 2026-12-04](docs/qa/reviews-2026-12-04/C-claims-audit.md).
Badge provenance is in [docs/BADGES.md](docs/BADGES.md).

### Tracker, status and release documents

The generated `Tracked-Items + Status Documents` table above is the authoritative pointer to the
tracker set — Issues, Issues_Summary, Fixed, Fixed_Summary, CONTINUATION and every per-domain
Status / Status_Summary pair — each row carrying the document's own revision literal and its
`.md` / `.html` / `.pdf` links. The full map of the `docs/` tree is [docs/README.md](docs/README.md).

### Troubleshooting

[troubleshooting](docs/jev/troubleshooting.md) — including the two separate producers of the
`lumen exited with status 1` warning.

