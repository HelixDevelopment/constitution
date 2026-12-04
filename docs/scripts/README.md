# Script guides — index (§11.4.18 companion docs)

**Revision:** 1
**Last modified:** 2026-12-04T18:17:23Z

Index of every `docs/scripts/*.md` companion guide. Each `scripts/**` tool a governed project runs
carries one in-source documentation block **and** one guide here (§11.4.18). This file is the entry
point that makes those guides reachable: `README.md` links the `docs/scripts/` directory, and a
directory link resolves to its `README.md` (§11.4.212 — no document may be an orphan).

Every one-line description below is the tool's own `## Overview` opening, read from the guide it
points at. None is invented. Where a guide opens by naming its gate or its mandate rather than a
verb phrase, the description quotes that opening instead of paraphrasing a purpose the guide does not
state.

| Area | Guides |
|---|---|
| Gates and pre-build checks | 10 |
| CodeGraph — sanctioned entry points and MCP | 12 |
| CodeGraph — scope, watch, Lumen and owed-work | 12 |
| CodeGraph — consumer-project update and sync | 3 |
| Release and versioning | 8 |
| Documentation sync, exports and badges | 14 |
| DeepWiki badge | 6 |
| Multi-track binding, labels and guard hooks | 7 |
| Reporting and feature scheduling | 5 |
| Agent CLI plugins and prefix commands | 3 |
| HelixCode integration | 3 |
| Token-efficiency and host-safety libraries | 8 |
| Installation, update and setup | 7 |
| Coordination | 1 |
| **Total guides indexed** | **99** |

Every guide under `docs/scripts/` is listed below; the audit script
`scripts/testing/doc_reachability_report.py` is what verifies that no guide here is an orphan (§11.4.212).

---

## Gates and pre-build checks

| Guide | What it does |
|---|---|
| [catalog_engine_parse_gate](catalog_engine_parse_gate.md) | Turns a project's pre-build verification script into one test-catalog record per `CM-*` gate, and exposes the same recognition to other tools so that no two consumers can disagree about which gates exist. |
| [cm_covenant_12_9_propagation](cm_covenant_12_9_propagation.md) | Enforces that the DISK axis of §12 travels whole into the governance carriers (`CM-COVENANT-12-9-PROPAGATION`). |
| [cm_doc_reachability](cm_doc_reachability.md) | The §11.4.212 reachability gate: every in-scope document must be reachable from `README.md`, and a blind instrument reports BLIND, never `orphans=0`. |
| [cm_doc_reachability_mutation_test](cm_doc_reachability_mutation_test.md) | The paired §1.1 mutation test for the reachability gate: plants an orphan, empties the corpus, deletes the start document, and mutates the gate itself. |
| [cm_docs_composite_sync](cm_docs_composite_sync.md) | The §11.4.60 composite-sync gate: it asserts that every §11.4.60 documentation class instance carries `.html` and `.pdf` siblings no older than its `.md`. |
| [cm_gitlink_on_remote](cm_gitlink_on_remote.md) | Gate `CM-GITLINK-ON-REMOTE`, with its paired mutation test. |
| [cm_script_docs_ratchet](cm_script_docs_ratchet.md) | The §11.4.18 documentation-debt ratchet: enumerates every `scripts/**` tool, decides whether it carries its in-source block and its `docs/scripts/` guide, and holds the shortfall against a checked-in baseline that may only come down. |
| [cm_script_docs_ratchet_mutation_test](cm_script_docs_ratchet_mutation_test.md) | The paired §1.1 mutation test for `CM-SCRIPT-DOCS-RATCHET`: it proves the ratchet can actually refuse, and that it is genuinely load-bearing rather than decorative. |
| [cm_storage_floor_and_scratch_budget](cm_storage_floor_and_scratch_budget.md) | Proves that the §12.9 DISK guard — `scripts/lib/storage_budget.sh` — is not only present but actually refuses. |
| [gate_helix_code_home_resolves](gate_helix_code_home_resolves.md) | Pre-build gate `CM-HELIX-CODE-HOME-RESOLVES`: verifies the HelixCode home resolver exists, is parse-clean, and its companion doc is present. |
| [run_full_suite](run_full_suite.md) | The §11.4.40 full-suite retest runner: every test entry point of the repository, outside submodule paths, that the manifest `config/full_suite_manifest.tsv` declares. |
| [zero_findings_sweep](zero_findings_sweep.md) | The §11.4.261 mechanical zero-findings audit sweep, iterating the closed ten-class finding vocabulary over the repository. |

## CodeGraph — sanctioned entry points and MCP

| Guide | What it does |
|---|---|
| [codegraph_safe](codegraph_safe.md) | The ONLY sanctioned entry point for CodeGraph `init`, `index` and `sync`. |
| [codegraph_safe_helper](codegraph_safe_helper.md) | Read-only, deterministic measurements that the launcher `codegraph_safe.sh` needs and that are awkward in POSIX shell. |
| [codegraph_guard](codegraph_guard.md) | Mechanical gate `CM-CODEGRAPH-SAFE-INDEX-PATH`. |
| [codegraph_launch_class](codegraph_launch_class.md) | Decides, from the `command` and `args` of an MCP server entry, what the entry LAUNCHES. |
| [codegraph_mcp](codegraph_mcp.md) | The only sanctioned way to start a CodeGraph MCP server. |
| [codegraph_mcp_health](codegraph_mcp_health.md) | A dependency-free probe answering, with captured evidence and never from configuration alone, whether an agent platform that spawns this project's declared `codegraph` MCP server will work. |
| [codegraph_mcp_preflight](codegraph_mcp_preflight.md) | A pre-flight check answering, with evidence and without touching the project's index, "can an agent safely use the CodeGraph MCP server here?". |
| [codegraph_mcp_probe](codegraph_mcp_probe.md) | A minimal, dependency-free MCP client. |
| [codegraph_scope_guard](codegraph_scope_guard.md) | Proves that the file set a CodeGraph index would contain is the mandated scope: third-party submodules out, own-organisation submodules in, first-party source indexed. |
| [scope_render](scope_render.md) | Renders a project's CodeGraph index scope from ONE declarative `scope.yaml` plus the project's `.gitmodules`. |
| [scope_enumerate](scope_enumerate.md) | A read-only bridge into an installed CodeGraph runner's own file-discovery code. |
| [index_watch](index_watch.md) | Progress-proven monitor for a running `codegraph index` / `init` / `sync` bulk job — every reading is a measurement from the live process, never inferred. |

## CodeGraph — scope, watch, Lumen and owed-work

| Guide | What it does |
|---|---|
| [disk_tripwire](disk_tripwire.md) | Companion to the bulk index's unbounded SQLite growth — the disk-safety tripwire. |
| [fk_index_patch](fk_index_patch.md) | Builds a private, version-keyed, PATCHED copy of the CodeGraph platform package. |
| [fk_cascade_probe](fk_cascade_probe.md) | A read-only decision tool for one installed CodeGraph build: can its bulk-index windows fall into the FK-cascade full-scan trap? |
| [lumen_verify](lumen_verify.md) | Golden-query verification of a real Lumen semantic-search index. |
| [gen_lumenignore](gen_lumenignore.md) | Turns an ALLOW-list ("these directories are first-party") into an explicit `.lumenignore` DENY list. |
| [owed_report](owed_report.md) | A generated, read-only report of which governed indexing tools still lack tests or a §11.4.18 companion guide. |

### CodeGraph — version-keyed runner patches

Each of these patches a private copy of one CodeGraph release; none edits the shared install.

| Guide | What it does |
|---|---|
| [datafrag1](datafrag1.md) | Stops stock CodeGraph handing raw number-fragment C headers to tree-sitter, where each burns three 20 s hard-kill windows plus a retry. |
| [fkidx1](fkidx1.md) | Restores the secondary indexes that stock CodeGraph 1.6.0 drops before a bulk window. |
| [lockfix1](lockfix1.md) | Fixes stock `FileLock.acquire` treating a lock file older than two minutes as stale whatever the recorded PID is. |
| [mcpro1](mcpro1.md) | Builds a READ-ONLY CodeGraph runner for MCP serving. |
| [resolve1](resolve1.md) | Removes the per-call `SELECT path FROM files ORDER BY path` full-table read in the reference resolver. |
| [resolve2](resolve2.md) | Fixes the Swift/ObjC framework stage doing an unbounded `getNodesByKind('method')` filter. |

## CodeGraph — consumer-project update and sync

| Guide | What it does |
|---|---|
| [codegraph_update](codegraph_update.md) | The §11.4.80 regular-update automation: compares the locally-installed `@colbymchenry/codegraph` against npm's latest and installs the newer one, on the host, not in the project. |
| [codegraph_sync](codegraph_sync.md) | The §11.4.80 sync automation for a consuming project: runs the canonical sync sequence after an update and writes an evidence ledger. |
| [codegraph_update_and_resync](codegraph_update_and_resync.md) | The operator's one-shot: pull, refresh the CodeGraph index, commit, push — the whole local cycle in one command. |

## Release and versioning

| Guide | What it does |
|---|---|
| [release_all](release_all.md) | The ONE command that takes a git work tree from "uncommitted work" to "released, published on every platform we can reach, next version opened". |
| [release](release.md) | The one command that releases a project — any project that incorporates the Helix Constitution, and the Constitution itself: it commits pending work, prepares and validates the release, and publishes it. |
| [release_changelog](release_changelog.md) | Generates the change log for one release tag from git history, so the document is verifiable and re-derivable by anyone instead of written from memory. |
| [release_prefix](release_prefix.md) | Resolves the project's release and tag prefix — the `<PREFIX>` in `<PREFIX>-<version>` (§11.4.151) — as the single source of truth for that naming. |
| [release_tag](release_tag.md) | Creates one annotated tag named `<PREFIX>-<version>`, with the prefix taken only from `release_prefix.sh`; no prefix literal lives in this file. |
| [release_publish_gitea](release_publish_gitea.md) | Publishes (creates or updates) a Gitea/Forgejo release for an existing git tag, through the Gitea REST API. |
| [ensure_release_shim](ensure_release_shim.md) | Gives a project its `scripts/release.sh` — a symlink to the Constitution's release engine, which forwards every argument. |
| [sync_governance_twins](sync_governance_twins.md) | Regenerates the `.html` + `.pdf` twins of the six root governance documents. |

## Documentation sync, exports and badges

| Guide | What it does |
|---|---|
| [doc_revision_bump](doc_revision_bump.md) | The ONLY authorised way to change a document's §11.4.44 revision header. |
| [doc_header_scaffold](doc_header_scaffold.md) | Creates the §11.4.44 header in a document that has none, and normalises an offset timestamp to the equivalent `Z` instant. |
| [export_docs_formats](export_docs_formats.md) | The ONE exporter of the §11.4.60 documentation classes. |
| [generate_summaries](generate_summaries.md) | Regenerates `docs/Issues_Summary.md` and `docs/Fixed_Summary.md` from the workable-items SQLite source of truth. |
| [sync_issues_docs](sync_issues_docs.md) | The single doc-sync entry point for the workable-items document set. |
| [sync_readme_export](sync_readme_export.md) | Regenerates the `.html` and `.pdf` exports of the project `README.md`, and can answer without writing anything whether those exports are current. |
| [update_readme_doc_links](update_readme_doc_links.md) | Keeps the `Tracked-Items + Status Documents` table in `README.md` truthful. |
| [status_summary_archive](status_summary_archive.md) | Maintains §11.4.61(A)'s one-line `Status summary` hook in a governance file's metadata table. |
| [compute_badges](compute_badges.md) | The canonical README quality-badge computer. |
| [verify_readme_badge_images](verify_readme_badge_images.md) | Verifies that every badge image referenced by `README.md` is something a browser can actually render. |
| [verify_readme_logo](verify_readme_logo.md) | Deterministic visual validation of the README seal. |
| [post_update_hook](post_update_hook.md) | The §11.4.164 auto-propagation seam that runs after a constitution pull. |
| [formats_export_lib](formats_export_lib.md) | One shared reader of the "formats export" switch, so every exporter and every sibling-parity gate in a consuming repository agree on whether the Markdown exports are on. |
| [doc_reachability_report](doc_reachability_report.md) | Measures §11.4.212 reachability: walks the Markdown links outward from `README.md` to a fixpoint and reports every in-scope document no chain of links reaches. |

## DeepWiki badge

| Guide | What it does |
|---|---|
| [deepwiki](deepwiki.md) | Thin shell front end for the DeepWiki "Ask DeepWiki" badge engine. |
| [deepwiki_py](deepwiki_py.md) | The engine behind the badge: a verified indexing oracle plus an idempotent, byte-conservative README writer. |
| [test_deepwiki](test_deepwiki.md) | Entry point for the badge engine's deterministic, hermetic test suite — the command a gate, a reviewer or an operator runs to prove the engine still decides correctly after a change. |
| [mutation_test_deepwiki](mutation_test_deepwiki.md) | The paired mutation test proving the badge engine's own suite can actually fail (§1.1). |
| [test_deepwiki_hook_wiring](test_deepwiki_hook_wiring.md) | Proves the DeepWiki badge sync is wired into the constitution-pull seam, not merely present as an engine nobody invokes, and that the wiring is safe for a consumer project. |
| [mutation_test_deepwiki_hook_wiring](mutation_test_deepwiki_hook_wiring.md) | The paired mutation for the hook wiring: three single-point mutations to a copy of `post_update_hook.sh`, each of which the wiring test must catch. |

## Multi-track binding, labels and guard hooks

| Guide | What it does |
|---|---|
| [track_branch_label](track_branch_label.md) | The reference §11.4.182 work-stream labeler — the single source of truth for the work-stream identity label. |
| [guard-track-branch-label](guard-track-branch-label.md) | PreToolUse guard hook enforcing that every agent-dispatching tool call carries a §11.4.182 work-stream label. |
| [multitrack_work_binding](multitrack_work_binding.md) | The shared, project-agnostic resolver answering whether a changed-file set or ticket belongs to a logic-group whose canonical branch differs from the current one. |
| [guard-work-track-binding](guard-work-track-binding.md) | The PREVENTIVE layer of §11.4.191 — a PreToolUse guard hook. |
| [gen_agent_label_defs](gen_agent_label_defs.md) | Generates the agent-type definitions that carry the §11.4.182 label in the type name, because the agents list renders only the type and its progress. |
| [install_agent_label_defs](install_agent_label_defs.md) | Derives the project's (track, branch) set and runs the generator for each into `<project>/.claude/agents/`. |
| [guard-forbidden-commands](guard-forbidden-commands.md) | A Claude Code PreToolUse guard hook — the anti-forgetting mechanical enforcement floor of §11.4.109. |

## Reporting and feature scheduling

| Guide | What it does |
|---|---|
| [report_item](report_item.md) | Turns a plain-language `ISSUE` / `BUG` / `TASK` report into a real, fully-populated, fully-synced workable item (§11.4.202). |
| [schedule_feature_research](schedule_feature_research.md) | Turns a plain-language FEATURE description into a SCHEDULED — never synchronously executed — deep research and planning item (§11.4.213). |
| [issue_sync](issue_sync.md) | The entry point of the workable-items Issues mirror (§11.4.300): mirrors items from the project's SQLite database into the Issues of the declared tracker repositories, one issue per item. |
| [issues_sync_pipeline](issues_sync_pipeline.md) | The facade of the bidirectional workable-items and Issues pipeline (§11.4.300), bound to the Docs Chain context `issues-sync`. |
| [verify_issues_sync](verify_issues_sync.md) | The read-only verifier of the workable-items Issues mirror (§11.4.300(E)): whether the tracker mirror actually matches the database. |

## Agent CLI plugins and prefix commands

| Guide | What it does |
|---|---|
| [install_cli_agent_plugins](install_cli_agent_plugins.md) | The one idempotent command that makes the constitution's CLI-agent action directives and Agent Skills load out of the box in a consuming project. |
| [generate_agent_prefix_commands](generate_agent_prefix_commands.md) | Turns `actions/registry.yaml` — the single source of truth — into the LAYER-2 slash commands for every supported CLI agent. |
| [action_prefix_lib](action_prefix_lib.md) | The shared library of the universal `ACTION_NAME ::` prompt-prefix system (§11.4.140): the pure, agent-agnostic engine three consumers reuse. |

## HelixCode integration

| Guide | What it does |
|---|---|
| [helix_code_home](helix_code_home.md) | Sourced library that resolves `HELIX_CODE_HOME` using the 3-case contract of `docs/helix_code/INTEGRATION_PLAN.md §2.1`. |
| [helix_code_services](helix_code_services.md) | HelixCode service management wrappers: install, boot, stop, health-check and status for the HelixCode / HelixLLM / HelixAgent service fleet. |
| [helix_work_dir](helix_work_dir.md) | Resolves where agent scratch, transcripts, logs and temp dirs live, after the host root filesystem filled to 100% (§12.9). |

## Token-efficiency and host-safety libraries

| Guide | What it does |
|---|---|
| [storage_budget](storage_budget.md) | Companion to §12's four independent host-exhaustion axes — the DISK budget implementation. |
| [token_efficiency_lib](token_efficiency_lib.md) | §11.4.141 M5+M6 implementation. |
| [scoped_read](scoped_read.md) | §11.4.141 M4 implementation. |
| [context_compactor](context_compactor.md) | §11.4.141 M7 implementation. |
| [enable_prompt_caching_check](enable_prompt_caching_check.md) | §11.4.141 Measure M1: confirms the governance-prefix prompt cache is warm, from `cache_read_input_tokens` on the governance-bearing turns. |
| [filter_prompt_history](filter_prompt_history.md) | Searches every Claude Code prompt executed for the project and saves the matches, as full multi-line prompts, to a Markdown report. |
| [subagent_tier](subagent_tier.md) | §11.4.141 Measure M2: reads `actions/subagent_tiering.yaml`, prints a task class's model tier, and enforces the bright line. |
| [token_accounting](token_accounting.md) | The §11.4.141 token-efficiency measurement harness: reads the authoritative Anthropic `usage` object rather than estimating. |

## Installation, update and setup

| Guide | What it does |
|---|---|
| [install](install.md) | A ~90-line forwarder, so the "pipe the download into bash" install convention keeps working; not an installer in its own right. |
| [install_constitution](install_constitution.md) | The full installer: adds or updates the Helix Constitution in a project as a git submodule at `submodules/constitution`. |
| [install_action_prefix](install_action_prefix.md) | Idempotent installer that wires the universal `ACTION_NAME ::` prompt-prefix system (§11.4.140) into a consuming project. |
| [setup](setup.md) | Two programs in one file, chosen by where it runs: hook mode inside an installed constitution checkout, and the one-line project bootstrap. |
| [portable_symlink_lib](portable_symlink_lib.md) | Relocation-proof symlink creation: the stored target is relative to the link's own location, so a link committed on one machine keeps resolving on every other. |
| [update](update.md) | The rebase-based, recursive update of a constitution checkout and every submodule below it, at every depth. |
| [update_constitution](update_constitution.md) | The risk-free, fast-forward-only update of the constitution submodule inside a consuming project. |

## Coordination

| Guide | What it does |
|---|---|
| [mechanical_tools](mechanical_tools.md) | The task-oriented user guide: how to reach for the right tool, what a correct invocation looks like, and how to read what comes back. |

---

## Adding a guide

A new `scripts/**` tool needs, in the SAME commit (§11.4.18): its in-source documentation block, its
guide here named for the script (`<script-name>.md`), and a row in this index. A guide that exists but
is not listed here is an orphan (§11.4.212) — this index is what makes it reachable.

- [adapters/install_adapters.sh](install_adapters.md)
- [adapters/lib/adapter_lib.sh](adapter_lib.md)
- [adapters/lib/label-adapter-event.sh](label-adapter-event.md)
- [affected_set.py](affected_set.md)
- [backstop.sh](backstop.md)
- [baseline_replay.sh](baseline_replay.md)
- [bincache.sh](bincache.md)
- [cli.py](cli.md)
- [cm_anchor_detects_tail_truncation.sh](cm_anchor_detects_tail_truncation.md)
- [cm_anchor_record_complete.sh](cm_anchor_record_complete.md)
- [cm_badge_self_validated.sh](cm_badge_self_validated.md)
- [cm_build_on_source_proven_not_test_side.sh](cm_build_on_source_proven_not_test_side.md)
- [cm_chain_entry_union_rule.sh](cm_chain_entry_union_rule.md)
- [cm_chain_integrity_detects_alteration.sh](cm_chain_integrity_detects_alteration.md)
- [cm_control_needle_required.sh](cm_control_needle_required.md)
- [cm_escape_ratchet.sh](cm_escape_ratchet.md)
- [cm_every_finding_closed_or_tracked.sh](cm_every_finding_closed_or_tracked.md)
- [cm_first_refusal_observed.sh](cm_first_refusal_observed.md)
- [cm_full_suite_manifest_complete.sh](cm_full_suite_manifest_complete.md)
- [cm_gate_env_reads_allowlisted.sh](cm_gate_env_reads_allowlisted.md)
- [cm_gate_ledger_ratchet.sh](cm_gate_ledger_ratchet.md)
- [cm_guard_class_p_not_overridable.sh](cm_guard_class_p_not_overridable.md)
- [cm_helix_deps_manifest_present.sh](cm_helix_deps_manifest_present.md)
- [cm_helix_deps_ref_matches_gitlink.sh](cm_helix_deps_ref_matches_gitlink.md)
- [cm_hub_engine_no_ownorg_nesting.sh](cm_hub_engine_no_ownorg_nesting.md)
- [cm_instrument_trap_scan.sh](cm_instrument_trap_scan.md)
- [cm_issue_sync_verifier_proof.sh](cm_issue_sync_verifier_proof.md)
- [cm_jev_bootstrap_idempotent.sh](cm_jev_bootstrap_idempotent.md)
- [cm_jev_detection.sh](cm_jev_detection.md)
- [cm_jev_token_reduction.sh](cm_jev_token_reduction.md)
- [cm_jev_wiring.sh](cm_jev_wiring.md)
- [cm_label_sync_core.sh](cm_label_sync_core.md)
- [cm_llmctl_submodule_nonrecursive.sh](cm_llmctl_submodule_nonrecursive.md)
- [cm_mechanism_observed_refusing.sh](cm_mechanism_observed_refusing.md)
- [cm_mutation_score_on_diff.sh](cm_mutation_score_on_diff.md)
- [cm_no_narrative_only_pass.sh](cm_no_narrative_only_pass.md)
- [cm_readme_badge_row_at_top.sh](cm_readme_badge_row_at_top.md)
- [cm_release_tag_carry.sh](cm_release_tag_carry.md)
- [cm_rule_binds_to_seam.sh](cm_rule_binds_to_seam.md)
- [cm_submodule_pin_not_downgraded.sh](cm_submodule_pin_not_downgraded.md)
- [cm_unreferenced_gate_bound_or_retired.sh](cm_unreferenced_gate_bound_or_retired.md)
- [cm_version_increment_on_deploy.sh](cm_version_increment_on_deploy.md)
- [cm_zero_findings_audit_sweep.sh](cm_zero_findings_audit_sweep.md)
- [cm_zero_findings_monotone_ratchet.sh](cm_zero_findings_monotone_ratchet.md)
- [collect_baseline.py](collect_baseline.md)
- [common.sh (scripts/forge/lib)](common.md)
- [completion_probe.sh](completion_probe.md)
- [config.py](config.md)
- [constitution_layout.sh](constitution_layout.md)
- [credentials.sh (scripts/forge/lib)](credentials.md)
- [cycle_report.py](cycle_report.md)
- [dec23_key_ref.py](dec23_key_ref.md)
- [default_scan_root.sh](default_scan_root.md)
- [dispatch_stamp.sh](dispatch_stamp.md)
- [doc_class_set.sh](doc_class_set.md)
- [engine.py](engine.md)
- [enumerate.sh](enumerate.md)
- [escape_unknown_html_tags.py](escape_unknown_html_tags.md)
- [fc_common.sh / fc_common.py](fc_common.md)
- [fc_entry.py](fc_entry.md)
- [fc_timer.sh](fc_timer.md)
- [fixture_lib.sh](fixture_lib.md)
- [forge.sh](forge.md)
- [gate_determinism_sweep.py](gate_determinism_sweep.md)
- [gate_env_override.sh](gate_env_override.md)
- [gate_runner.sh](gate_runner.md)
- [gitea.md (scripts/forge/providers)](gitea.md)
- [gitflic.md (scripts/forge/providers)](gitflic.md)
- [github.md (scripts/forge/providers)](github.md)
- [gitlab.md (scripts/forge/providers)](gitlab.md)
- [gitverse.md (scripts/forge/providers)](gitverse.md)
- [handoff.py](handoff.md)
- [heartbeat.sh](heartbeat.md)
- [hook_install.sh](hook_install.md)
- [hooks/label-sync-lib.sh](label-sync-lib.md)
- [hooks/label-sync-prompt.sh](label-sync-prompt.md)
- [hooks/label-sync-session-start.sh](label-sync-session-start.md)
- [hooks/label-sync-stop.sh](label-sync-stop.md)
- [hooks/request_history_append.sh](request_history_append.md)
- [host_guard.sh](host_guard.md)
- [host_report.py](host_report.md)
- [http.sh (scripts/forge/lib)](http.md)
- [inbound.py](inbound.md)
- [inproc_driver.py](inproc_driver.md)
- [install_label_sync.sh](install_label_sync.md)
- [io_trace.sh](io_trace.md)
- [labelctl.sh](labelctl.md)
- [live_probe.sh](live_probe.md)
- [mcp/label-mcp.sh](label-mcp.md)
- [migrate.sh](migrate.md)
- [mode.py](mode.md)
- [offline_status.py](offline_status.md)
- [payload.py](payload.md)
- [pipeline.py](pipeline.md)
- [precheck_pack.sh](precheck_pack.md)
- [precheck_pack_build.sh](precheck_pack_build.md)
- [protected_paths.list](protected_paths.md)
- [prove_mutations.sh](prove_mutations.md)
- [push_all_upstreams.sh](push_all_upstreams.md)
- [race_git_shim.py](race_git_shim.md)
- [redact.py](redact.md)
- [registry.py](registry.md)
- [render/lib.sh](lib.md)
- [render/statusline.sh](statusline.md)
- [render/title.sh](title.md)
- [repo_verify.py](repo_verify.md)
- [review_record.py](review_record.md)
- [robustness_checks.py](robustness_checks.md)
- [safe_rm.sh](safe_rm.md)
- [select_sample.py](select_sample.md)
- [setup_prompt_extract.sh](setup_prompt_extract.md)
- [store.py](store.md)
- [sync_all_upstreams.sh / sync_all_upstreams.py](sync_all_upstreams.md)
- [sync_step_lib.sh](sync_step_lib.md)
- [tce_normalize_ref.py](tce_normalize_ref.md)
- [test_doc_header_scaffold.sh](test_doc_header_scaffold.md)
- [test_generate_summaries.sh](test_generate_summaries.md)
- [third_party_prune.sh](third_party_prune.md)
- [tmp_run_dir.sh](tmp_run_dir.md)
- [tower_detector.sh](tower_detector.md)
- [transcript_ingest.py](transcript_ingest.md)
- [update_readme_badges.sh](update_readme_badges.md)
- [user_bus_env.sh](user_bus_env.md)
- [validate_export_html.py](validate_export_html.md)
- [verdict_cache.py](verdict_cache.md)
- [verify_constitution_latest.sh](verify_constitution_latest.md)
- [verify_upstream_parity.sh](verify_upstream_parity.md)
- [visibility.py](visibility.md)