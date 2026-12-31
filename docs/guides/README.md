# Guides — index

**Revision:** 11
**Last modified:** 2026-12-28T01:43:49Z

Index of every Markdown document under `docs/guides/`. This file exists so that no document below is
an orphan: `README.md` links a directory, and a directory link resolves to its `README.md`
(§11.4.212 — no document may be unreachable from the README). Titles are each document's own
H1, read from the file itself; nothing here is invented.

Operator and developer guides: task-oriented walkthroughs for a specific workflow.

**62 documents.** (Counted 2026-12-31: every `.md` under `docs/guides/` except this index — 59 direct children plus 3 under `action_prefix_system/`, measured with `find docs/guides -type f -iname '*.md' ! -path docs/guides/README.md`; each is reachable from this index.)

- [Agent-stack safe defaults — fix fail-open defaults, duplicate authority and unbounded hooks, then verify](agent_stack_safe_defaults_guide.md)
- [The /constitution command family](constitution_command_guide.md)
- [Badge Row Guide — task by task](badge_row_guide.md)
- [CodeGraph Tooling Guide — task by task](codegraph_tooling_guide.md)
- [credscan User Guide - counts-only credential-shape ratchet](credscan_user_guide.md)
- [Context live A/B — the WP8 harness guide](context_live_ab.md)
- [Decisions Wizard Guide](decisions_wizard_guide.md)
- [The "Ask DeepWiki" badge — consumer guide](deepwiki_badge.md)
- [Dependency Manifest User Guide — `helix-deps.yaml` in every own-org repository](dependency_manifest_user_guide.md)
- [Destructive-Path Safeguard — keep an empty variable from deleting a home directory](destructive_path_safeguard.md)
- [Extensions Guide - installing and managing constitution extensions](extensions_guide.md)
- [Feature Research Engine Guide — task by task](feature_research_engine_guide.md)
- [Full-suite retest runner (§11.4.40)](full_suite_runner_guide.md)
- [Full-suite verdict-cache adapter (`--cache shadow` / `verify`)](full_suite_verdict_cache_adapter.md)
- [Governance Anchor Tooling Guide — task by task](governance_anchor_tooling_guide.md)
- [Gate System Guide — task by task](gate_system_guide.md)
- [Guard-hook registration — how the PreToolUse guards actually get wired into a project](guard_hook_registration.md)
- [Hooks Guide — getting a guard to allow your work, and knowing which one blocked you](hooks_guide.md)
- [Installer User Guide - one-command install and update](installer_user_guide.md)
- [Intake lint guide — `intake_lint.py` for a batch of workable items](intake_lint_guide.md)
- [Issue Sync Guide — turning the mirror on, checking drift, and fixing it](issue_sync_guide.md)
- [llm-alias-health Guide — task by task](llm_alias_health_guide.md)
- [Lumen Semantic Index — Task Guide](lumen_guide.md)
- [Multi-forge release guide (scripts/forge/forge.sh)](multiforge_release_guide.md)
- [Multitrack Ruler — Task Guide](multitrack_guide.md)
- [Pull-request delivery engine — operator guide](pr_delivery_engine_guide.md)
- [Pull-Request Delivery Landing Guide](pr_delivery_landing_guide.md)
- [Task guide — deliver a change as a pull request](pr_delivery_task_guide.md)
- [Precheck receipt guide — run the mechanical check before you ask for a review](precheck_receipt_guide.md)
- [Provisional verification lines - User Guide](provisional_verification_line_guide.md)
- [Quick Start - install the constitution in one page](quick_start.md)
- [Release publishing guide](release_publishing_guide.md)
- [Releasing a project that incorporates the Constitution](releasing_a_project.md)
- [Re-mint guide — `remint_ids.py`: land a vehicle's tracker changes, three-way](remint_ids_guide.md)
- [Reporting Guide — file one report and end up with a tracked, synced, evidenced item](reporting_directives_guide.md)
- [Security hardening scripts - branch protection, Actions inventory, history secret scan](security_hardening_scripts.md)
- [Security Scanners Guide — task by task](security_scanners_guide.md)
- [Setup Prompt Versioning Guide](setup_prompt_versioning_guide.md)
- [Setup Script Guide - one-line bootstrap with scripts/setup.sh](setup_script.md)
- [Shell-Instrument Footguns — the §11.4.201(12) control-needle checklist](shell_instrument_footguns.md)
- [Skill Activation Guide — shrink a session's skill surface, and prove it shrank](skill_activation_guide.md)
- [SonarQube registry authentication - User Guide](sonarqube_registry_auth_guide.md)
- [Supported git providers for the release engine](supported_git_providers.md)
- [Sync-all-upstreams user guide — keep a project and every submodule current, fast-forward only](sync_upstreams_user_guide.md)
- [Token Efficiency Guide — task by task](token_efficiency_guide.md)
- [Translation Pipeline Guide — translate a file with the HelixTranslate engine, then prove it](translation_pipeline_guide.md)
- [Troubleshooting Guide - installer, updater, hooks, extensions](troubleshooting_guide.md)
- [update.sh user guide — rebase-based recursive update of the constitution and all its submodules](update_script.md)
- [Validation Guide — running the verification harness and proving it is not a bluff](validation_guide.md)
- [Work-data root and storage floor — task guide](work_data_and_storage_guide.md)
- [Workable-Item Tracker — Task Guide](workable_items_guide.md)
- [D20 jail and exec verifier (companion doc, §11.4.18)](d20_jail_and_verifier.md)
- [How to add a second Claude subscription](msub_user_guide.md)

- [Agent-extension installer — operator guide](agent_extensions_installer.md)
## `action_prefix_system/`

- [Action-Prefix System — Diagrams](action_prefix_system/DIAGRAMS.md)
- [Action-Prefix System — Developer / Maintainer Manual](action_prefix_system/MANUAL.md)
- [Action-Prefix System — User Guide](action_prefix_system/USER_GUIDE.md)
- [Tiered code retrieval policy](TIERED_CODE_RETRIEVAL_POLICY.md)
- [pyrightconfig.json — why it is configured this way](pyrightconfig.md)
- [PR Metrics Guide — measurement events and the frozen speed baseline (WP-S0)](pr_metrics_guide.md)
- [Mutation Smoke Set Guide — enumerated smoke units, runner and verdict record (WP-S9, tooling part)](mutation_smoke_set_guide.md)
- [Review Speed Process Guide — faster reviews and delivery, hard surfaces unchanged](review_speed_process.md)
