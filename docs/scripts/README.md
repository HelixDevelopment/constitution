# Script guides — index (§11.4.18 companion docs)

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
| Gates and pre-build checks | 7 |
| CodeGraph — sanctioned entry points and MCP | 12 |
| CodeGraph — scope, watch, Lumen and owed-work | 6 |
| CodeGraph — version-keyed runner patches | 6 |
| Release and versioning | 4 |
| Documentation sync, exports and badges | 12 |
| DeepWiki badge | 4 |
| Multi-track binding, labels and guard hooks | 7 |
| Reporting and feature scheduling | 2 |
| Agent CLI plugins and prefix commands | 2 |
| HelixCode integration | 3 |
| Token-efficiency and host-safety libraries | 4 |
| Coordination | 1 |
| **Total (existing guides)** | **69** |

(`doc_header_scaffold.md`, in the documentation-sync group below, is the one guide added by this pass,
which brings the tree to 70.)

---

## Gates and pre-build checks

| Guide | What it does |
|---|---|
| [catalog_engine_parse_gate](catalog_engine_parse_gate.md) | Turns a project's pre-build verification script into one test-catalog record per `CM-*` gate, and exposes the same recognition to other tools so that no two consumers can disagree about which gates exist. |
| [cm_covenant_12_9_propagation](cm_covenant_12_9_propagation.md) | Enforces that the DISK axis of §12 travels whole into the governance carriers (`CM-COVENANT-12-9-PROPAGATION`). |
| [cm_docs_composite_sync](cm_docs_composite_sync.md) | The §11.4.60 composite-sync gate: it asserts that every §11.4.60 documentation class instance carries `.html` and `.pdf` siblings no older than its `.md`. |
| [cm_gitlink_on_remote](cm_gitlink_on_remote.md) | Gate `CM-GITLINK-ON-REMOTE`, with its paired mutation test. |
| [cm_storage_floor_and_scratch_budget](cm_storage_floor_and_scratch_budget.md) | Proves that the §12.9 DISK guard — `scripts/lib/storage_budget.sh` — is not only present but actually refuses. |
| [gate_helix_code_home_resolves](gate_helix_code_home_resolves.md) | Pre-build gate `CM-HELIX-CODE-HOME-RESOLVES`: verifies the HelixCode home resolver exists, is parse-clean, and its companion doc is present. |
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

## Release and versioning

| Guide | What it does |
|---|---|
| [release_all](release_all.md) | The ONE command that takes a git work tree from "uncommitted work" to "released, published on every platform we can reach, next version opened". |
| [release_changelog](release_changelog.md) | Generates the change log for one release tag from git history, so the document is verifiable and re-derivable by anyone instead of written from memory. |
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

## DeepWiki badge

| Guide | What it does |
|---|---|
| [deepwiki](deepwiki.md) | Thin shell front end for the DeepWiki "Ask DeepWiki" badge engine. |
| [deepwiki_py](deepwiki_py.md) | The engine behind the badge: a verified indexing oracle plus an idempotent, byte-conservative README writer. |
| [test_deepwiki](test_deepwiki.md) | Entry point for the badge engine's deterministic, hermetic test suite — the command a gate, a reviewer or an operator runs to prove the engine still decides correctly after a change. |
| [mutation_test_deepwiki](mutation_test_deepwiki.md) | The paired mutation test proving the badge engine's own suite can actually fail (§1.1). |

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

## Agent CLI plugins and prefix commands

| Guide | What it does |
|---|---|
| [install_cli_agent_plugins](install_cli_agent_plugins.md) | The one idempotent command that makes the constitution's CLI-agent action directives and Agent Skills load out of the box in a consuming project. |
| [generate_agent_prefix_commands](generate_agent_prefix_commands.md) | Turns `actions/registry.yaml` — the single source of truth — into the LAYER-2 slash commands for every supported CLI agent. |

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

## Coordination

| Guide | What it does |
|---|---|
| [mechanical_tools](mechanical_tools.md) | The task-oriented user guide: how to reach for the right tool, what a correct invocation looks like, and how to read what comes back. |

---

## Adding a guide

A new `scripts/**` tool needs, in the SAME commit (§11.4.18): its in-source documentation block, its
guide here named for the script (`<script-name>.md`), and a row in this index. A guide that exists but
is not listed here is an orphan (§11.4.212) — this index is what makes it reachable.
