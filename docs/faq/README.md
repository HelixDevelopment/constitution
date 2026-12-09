# FAQ — index

**Revision:** 6
**Last modified:** 2026-12-09T14:30:21Z

Index of every Markdown document under `docs/faq/`. This file exists so that no document below is an
orphan: `README.md` links a directory, and a directory link resolves to its `README.md`
(§11.4.212 — no document may be unreachable from the README). Titles are each document's own
H1, read from the file itself; nothing here is invented.

Frequently asked questions for a specific subsystem. Each entry sits beside that subsystem's manual
(`docs/manuals/`) and task guide (`docs/guides/`) and carries the same subject in its H1; the FAQ files
themselves cross-reference the pair.

The whole `docs/` tree is mapped in [`../README.md`](../README.md) — the map that makes the document
areas the root `README.md` does not link reachable.

**38 documents.** (Counted 2026-12-09: every `.md` under `docs/faq/` except this index, `find docs/faq -type f -iname '*.md' ! -name README.md | wc -l`; the directory has no subdirectory; each is linked below.)

- [Agent Extensions FAQ — installed Pi extensions, management class, duplicates](agent_extensions_faq.md)
- [Agent-Stack FAQ — safe defaults, the exit-3 wiring defect, and what the checker does not prove](agent_stack_faq.md)
- [Badge Row FAQ — real questions about the computed README badges](badge_row_faq.md)
- [CodeGraph Tooling FAQ](codegraph_tooling_faq.md)
- [Constitution Command FAQ — real questions about `/constitution`](constitution_command_faq.md)
- [credscan FAQ](credscan_faq.md)
- [Decisions Wizard FAQ](decisions_wizard_faq.md)
- [DeepWiki Badge FAQ](deepwiki_badge_faq.md)
- [Dependency Manifest FAQ — `helix-deps.yaml`](dependency_manifest_faq.md)
- [Destructive-Path Safeguard FAQ](destructive_path_safeguard_faq.md)
- [Extensions FAQ](extensions_faq.md)
- [Feature Research Engine FAQ — real questions about §11.4.213 scheduling](feature_research_engine_faq.md)
- [forge tool FAQ](forge_tool_faq.md)
- [Full-Suite Runner FAQ — what exit 8/9/10/11 mean, why a test is not in the census, and why a SKIP is not a failure](full_suite_runner_faq.md)
- [Gate System FAQ](gate_system_faq.md)
- [Governance Anchor Tooling FAQ — real questions about `scripts/anchors/`](governance_anchor_tooling_faq.md)
- [Hooks FAQ — real questions about the PreToolUse guards](hooks_faq.md)
- [Installer FAQ](installer_faq.md)
- [Issue Sync FAQ](issue_sync_faq.md)
- [llm-alias-health FAQ](llm_alias_health_faq.md)
- [Lumen Semantic Index — FAQ](lumen_faq.md)
- [Mechanical Tools FAQ — real questions about `scripts/mechanical/`](mechanical_tools_faq.md)
- [Multitrack Ruler — FAQ](multitrack_faq.md)
- [Pull-Request Delivery Engine FAQ](pr_delivery_faq.md)
- [Release Engine FAQ](release_engine_faq.md)
- [Reporting Directives FAQ — no config, a refused `--kind issue`, why a tracker SKIPs, and why exit 0 is not "everything mirrored"](reporting_directives_faq.md)
- [Security Scanners FAQ](security_scanners_faq.md)
- [Skill Activation FAQ — why a deactivate was refused, why a prune said KEPT ACTIVE, and what exit 3 means](skill_activation_faq.md)
- [SonarQube registry authentication - FAQ](sonarqube_registry_auth_faq.md)
- [Sync-all-upstreams FAQ](sync_upstreams_faq.md)
- [Token Efficiency FAQ](token_efficiency_faq.md)
- [Translation Pipeline FAQ — engine missing, exit 3 in article mode, `ERROR` from the reviewer, and why a green exit is not a translation](translation_pipeline_faq.md)
- [Validation FAQ — questions real users ask about the verification harness](validation_faq.md)
- [Workable-Item Tracker — FAQ](workable_items_faq.md)
- [Guard-hook registration FAQ](guard_hook_registration_faq.md)
- [pi-msub FAQ](msub_faq.md)

## Agent extension wiring
- [Agent extensions wiring FAQ](../faq/agent_extensions_wiring_faq.md)
- [Work-data root and storage floor FAQ — why nothing stopped the disk filling, and why exit 3 is never a pass](work_data_and_storage_faq.md)
