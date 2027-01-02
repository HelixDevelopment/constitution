# Script guides — index (§11.4.18 companion docs)

**Revision:** 48
**Last modified:** 2027-01-02T01:54:47Z

Index of every `docs/scripts/*.md` companion guide. Each `scripts/**` tool a governed project runs
carries one in-source documentation block **and** one guide here (§11.4.18). This file is the entry
point that makes those guides reachable: `README.md` links the `docs/scripts/` directory, and a
directory link resolves to its `README.md` (§11.4.212 — no document may be an orphan).

Every one-line description below is the tool's own `## Overview` opening, read from the guide it
points at. None is invented. Where a guide opens by naming its gate or its mandate rather than a
verb phrase, the description quotes that opening instead of paraphrasing a purpose the guide does not
state.

| Area | Guides |
| --- | --- |
| Gates and pre-build checks | 11 |
| CodeGraph — sanctioned entry points and MCP | 12 |
| CodeGraph — scope, watch, Lumen and owed-work | 12 |
| CodeGraph — consumer-project update and sync | 3 |
| Release and versioning | 8 |
| Documentation sync, exports and badges | 14 |
| DeepWiki badge | 6 |
| Multi-track binding, labels and guard hooks | 7 |
| Multi-track engine — aliases, sessions, locks and configuration | 21 |
| Multi-track engine — RED/GREEN guards and suites | 25 |
| Reporting and feature scheduling | 5 |
| Agent CLI plugins and prefix commands | 3 |
| HelixCode integration | 3 |
| Token-efficiency and host-safety libraries | 12 |
| Installation, update and setup | 10 |
| Coordination | 1 |
| Pull-request delivery engine (§11.4.297) | 10 |
| Third-party scanner and engine connectors | 35 |
| Mechanical-work tools (§11.4.274) | 16 |
| Test-catalog engine | 12 |
| Dependency-manifest verification (§11.4.31) | 6 |
| Agent-stack posture (§11.4.252, CON-656) | 5 |
| Context-efficiency measurement (WP0) | 3 |

The area sections below are a hand-curated navigation aid, so the per-area counts above are not
exhaustive and are not the completeness guarantee. Completeness is guaranteed instead by the generated
**Complete index** at the end of this file — `scripts/testing/gen_scripts_docs_index.py` emits one row for
every guide the curated sections do not link — and verified by the
`CM-README-DOC-ENTRYPOINT-COMPLETE` gate (§11.4.212) and `scripts/testing/doc_reachability_report.py`.

---

## Agent-stack posture (§11.4.252, CON-656)

The tooling behind the three defect classes the 2026-12-05 stack-conflict audit found — fail-open
defaults, duplicate config authority and unbounded hooks — plus the SC-09 wiring classifier the
post-update hook uses to stop reporting a failed wiring as success.

- [`agent_stack_lib`](agent_stack_lib.md) — the one analyzer/loader implementation behind the verifier, the applier and the gate
- [`verify_agent_stack_policy`](verify_agent_stack_policy.md) — read-only posture verifier with golden-good / golden-bad / negative-control self-test
- [`apply_agent_stack_policy`](apply_agent_stack_policy.md) — the applier: safe defaults, dry-run by default, backup-first, never deletes
- [`cm_agent_stack_no_fail_open`](cm_agent_stack_no_fail_open.md) — the class gate (fail-open, duplicate authority, unbounded hook, dangling MCP grant)
- [`agent_wiring_verdict`](agent_wiring_verdict.md) — the PASS / EXTERNAL / DEFECT classifier the post-update hook uses

## Gates and pre-build checks

| Guide | What it does |
| --- | --- |
| [cm_anchor_seam_coverage](cm_anchor_seam_coverage.md) | The ANCHOR layer of the §11.4.227(A) custody regime: every anchor in `scripts/gates/anchor_seam_coverage.tsv` must resolve to a seam that really exists — an implemented gate site, a registered deferral token, a tracked enforcement path, or a registered+documented `OWED-GATE-NNN`. |
| [cm_anchor_seam_coverage_mutation_test](cm_anchor_seam_coverage_mutation_test.md) | The paired §1.1 mutation test for `CM-ANCHOR-SEAM-COVERAGE` (15 cases), including the no-op-mutant and `grep -E` dialect guards. |
| [cm_exported_doc_visually_validated](cm_exported_doc_visually_validated.md) | The §11.4.168 exported-document gate: every `.html` / `.pdf` twin is opened and must carry its source's H1; one verdict function and one expected-verdict table. |
| [cm_exported_doc_visually_validated_mutation_test](cm_exported_doc_visually_validated_mutation_test.md) | The paired §1.1 test: named cases, the extractor-state x HTML x PDF x pair-count matrix, and table-derived mutants. |
| [cm_exported_doc_visually_validated_reviewer_mutants_test](cm_exported_doc_visually_validated_reviewer_mutants_test.md) | Replays 74 mutants (the index.tsv rows; the nine HTML-awk mutants were retired and five gate-glue mutants added in round 7) from files, each with a probe that must change outcome, plus a cross-pair matrix over the real documents. |
| [cm_exported_doc_visually_validated_html_identity](cm_exported_doc_visually_validated_html_identity.md) | The HTML-identity helper (`lib/html_first_h1.py`), its 99-row oracle, the oracle test and the helper test with 19 helper mutants. |
| [cm_qa_evidence_present_nonempty](cm_qa_evidence_present_nonempty.md) | The §11.4.83 gate: the `docs/qa` tree exists, every run directory carries non-zero evidence, no run directory is hollow, run-ids are greppable, and a declared absence is SKIP rather than PASS. |
| [cm_qa_evidence_present_nonempty_mutation_test](cm_qa_evidence_present_nonempty_mutation_test.md) | The paired §1.1 mutation test for `CM-QA-EVIDENCE-PRESENT-NONEMPTY` (10 cases), including the zero-byte-companion false-positive guard. |
| [catalog_engine_parse_gate](catalog_engine_parse_gate.md) | Turns a project's pre-build verification script into one test-catalog record per `CM-*` gate, and exposes the same recognition to other tools so that no two consumers can disagree about which gates exist. |
| [cm_covenant_114_302_propagation](cm_covenant_114_302_propagation.md) | The §11.4.302 propagation gate — every owned carrier must carry exactly one byte-identical §11.4.302 (spotted-issue mandate) block. |
| [cm_covenant_114_302_propagation_mutation_test](cm_covenant_114_302_propagation_mutation_test.md) | The paired §1.1 mutation test for `CM-COVENANT-114-302-PROPAGATION`. |
| [cm_covenant_114_304_propagation](cm_covenant_114_304_propagation.md) | The §11.4.304 propagation gate — every owned carrier must carry exactly one byte-identical §11.4.304 (Pi spinner + required extension surface) block. |
| [cm_covenant_114_304_propagation_mutation_test](cm_covenant_114_304_propagation_mutation_test.md) | The paired §1.1 mutation test for `CM-COVENANT-114-304-PROPAGATION`. |
| [cm_covenant_114_305_propagation](cm_covenant_114_305_propagation.md) | The §11.4.305 propagation gate — every owned carrier must carry exactly one byte-identical §11.4.305 (upstream fork-fix-contribute-return) block. |
| [cm_covenant_114_305_propagation_mutation_test](cm_covenant_114_305_propagation_mutation_test.md) | The paired §1.1 mutation test for `CM-COVENANT-114-305-PROPAGATION`. |
| [cm_covenant_12_9_propagation](cm_covenant_12_9_propagation.md) | Enforces that the DISK axis of §12 travels whole into the governance carriers (`CM-COVENANT-12-9-PROPAGATION`). |
| [cm_pi_required_extensions_present](cm_pi_required_extensions_present.md) | The §11.4.304 gate: every Pi extension this project declares must be genuinely installed, verified by re-reading BOTH settings.json and `pi list` rather than trusting an installer's exit status. |
| [cm_readme_badges_match_computed](cm_readme_badges_match_computed.md) | The §11.4.259 gate: the README badge row must equal what `compute_badges.sh` computes, so a stale or hand-edited badge — including a false `readiness: ready` — cannot pass silently. |
| [cm_readme_badges_match_computed_mutation_test](cm_readme_badges_match_computed_mutation_test.md) | The paired §1.1 mutation test for `CM-README-BADGES-MATCH-COMPUTED`. |
| [cm_release_badge_settle](cm_release_badge_settle.md) | Guards the release ordering bug where the badge row was written BEFORE the release commit: `compute_badges.sh` judges twins by git commit time, so pre-commit `--check` passed and post-commit failed, and the tagger refused on exactly that check. |
| [cm_release_badge_settle_mutation_test](cm_release_badge_settle_mutation_test.md) | The paired §1.1 mutation test for `CM-RELEASE-BADGE-SETTLE`, including an ordering discriminator. |
| [install_pi_required_packages](install_pi_required_packages.md) | Installs the declared Pi extension set idempotently: detects what is missing, installs, then re-reads settings.json and `pi list` to verify. A failed fetch is SKIP-with-reason, never fatal; no `pi` binary is `unsupported`, never PASS. |
| [make_fixture_tracker](make_fixture_tracker.md) | Builds a real workable-items SQLite tracker inside a throw-away consumer-shaped fixture project, for fastcycle tests that read `<ROOT>/docs/workable_items.db`. |
| [cm_doc_reachability](cm_doc_reachability.md) | The §11.4.212 reachability gate: every in-scope document must be reachable from `README.md`, and a blind instrument reports BLIND, never `orphans=0`. |
| [cm_doc_reachability_mutation_test](cm_doc_reachability_mutation_test.md) | The paired §1.1 mutation test for the reachability gate: plants an orphan, empties the corpus, deletes the start document, and mutates the gate itself. |
| [cm_docs_composite_sync](cm_docs_composite_sync.md) | The §11.4.60 composite-sync gate: it asserts that every §11.4.60 documentation class instance carries `.html` and `.pdf` siblings no older than its `.md`. |
| [cm_gitlink_on_remote](cm_gitlink_on_remote.md) | Gate `CM-GITLINK-ON-REMOTE`, with its paired mutation test. |
| [cm_script_docs_ratchet](cm_script_docs_ratchet.md) | The §11.4.18 documentation-debt ratchet: enumerates every `scripts/**` tool, decides whether it carries its in-source block and its `docs/scripts/` guide, and holds the shortfall against a checked-in baseline that may only come down. |
| [cm_script_docs_ratchet_mutation_test](cm_script_docs_ratchet_mutation_test.md) | The paired §1.1 mutation test for `CM-SCRIPT-DOCS-RATCHET`: it proves the ratchet can actually refuse, and that it is genuinely load-bearing rather than decorative. |
| [cm_skill_name_grammar](cm_skill_name_grammar.md) | The §11.4.29/§11.4.201 gate on skill frontmatter: every `SKILL.md` must declare a `name:` matching `^[a-z0-9-]+$`, because Pi reports a capitalised or spaced name only as a one-time startup warning and four of this project's own skills carried one until it was gated. Exits 2 BLIND rather than 0 when it finds no skill tree or a nameless `SKILL.md`. |
| [cm_storage_floor_and_scratch_budget](cm_storage_floor_and_scratch_budget.md) | Proves that the §12.9 DISK guard — `scripts/lib/storage_budget.sh` — is not only present but actually refuses. |
| [gate_helix_code_home_resolves](gate_helix_code_home_resolves.md) | Pre-build gate `CM-HELIX-CODE-HOME-RESOLVES`: verifies the HelixCode home resolver exists, is parse-clean, and its companion doc is present. |
| [run_full_suite](run_full_suite.md) | The §11.4.40 full-suite retest runner: every test entry point of the repository, outside submodule paths, that the manifest `config/full_suite_manifest.tsv` declares. |
| [verdict_cache_adapter](verdict_cache_adapter.md) | The shadow/verify verdict-cache observer wired into the §11.4.40 full-suite runner (`--cache off\|shadow\|verify`): computes a per-unit input-hash key, records would-hit/would-miss beside the fresh result in a hash-chained store, and never supplies a result. |
| [zero_findings_sweep](zero_findings_sweep.md) | The §11.4.261 mechanical zero-findings audit sweep, iterating the closed ten-class finding vocabulary over the repository. |

## CodeGraph — sanctioned entry points and MCP

| Guide | What it does |
| --- | --- |
| [codegraph_safe](codegraph_safe.md) | The ONLY sanctioned entry point for CodeGraph `init`, `index` and `sync`. |
| [codegraph_safe_helper](codegraph_safe_helper.md) | Read-only, deterministic measurements that the launcher `codegraph_safe.sh` needs and that are awkward in POSIX shell. |
| [codegraph_guard](codegraph_guard.md) | Mechanical gate `CM-CODEGRAPH-SAFE-INDEX-PATH`. |
| [codegraph_launch_class](codegraph_launch_class.md) | Decides, from the `command` and `args` of an MCP server entry, what the entry LAUNCHES. |
| [repoint_mcp_registrations](repoint_mcp_registrations.md) | Moves every LIVE agent-platform codegraph MCP registration onto the read-only wrapper (dry run by default; `--apply` writes). |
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
| --- | --- |
| [disk_tripwire](disk_tripwire.md) | Companion to the bulk index's unbounded SQLite growth — the disk-safety tripwire. |
| [fk_index_patch](fk_index_patch.md) | Builds a private, version-keyed, PATCHED copy of the CodeGraph platform package. |
| [fk_cascade_probe](fk_cascade_probe.md) | A read-only decision tool for one installed CodeGraph build: can its bulk-index windows fall into the FK-cascade full-scan trap? |
| [lumen_verify](lumen_verify.md) | Golden-query verification of a real Lumen semantic-search index. |
| [gen_lumenignore](gen_lumenignore.md) | Turns an ALLOW-list ("these directories are first-party") into an explicit `.lumenignore` DENY list. |
| [owed_report](owed_report.md) | A generated, read-only report of which governed indexing tools still lack tests or a §11.4.18 companion guide. |

### CodeGraph — version-keyed runner patches

Each of these patches a private copy of one CodeGraph release; none edits the shared install.

| Guide | What it does |
| --- | --- |
| [datafrag1](datafrag1.md) | Stops stock CodeGraph handing raw number-fragment C headers to tree-sitter, where each burns three 20 s hard-kill windows plus a retry. |
| [fkidx1](fkidx1.md) | Restores the secondary indexes that stock CodeGraph 1.6.0 drops before a bulk window. |
| [lockfix1](lockfix1.md) | Fixes stock `FileLock.acquire` treating a lock file older than two minutes as stale whatever the recorded PID is. |
| [mcpro1](mcpro1.md) | Builds a READ-ONLY CodeGraph runner for MCP serving. |
| [resolve1](resolve1.md) | Removes the per-call `SELECT path FROM files ORDER BY path` full-table read in the reference resolver. |
| [resolve2](resolve2.md) | Fixes the Swift/ObjC framework stage doing an unbounded `getNodesByKind('method')` filter. |

## CodeGraph — consumer-project update and sync

| Guide | What it does |
| --- | --- |
| [codegraph_update](codegraph_update.md) | The §11.4.80 regular-update automation: compares the locally-installed `@colbymchenry/codegraph` against npm's latest and installs the newer one, on the host, not in the project. |
| [codegraph_sync](codegraph_sync.md) | **RETIRED 2026-12-05 (CON-654)** — the script was DELETED: it was a second writer of the CodeGraph index beside `codegraph_safe.sh`. This page only redirects to the sanctioned path and records how the class stays closed. |
| [codegraph_update_and_resync](codegraph_update_and_resync.md) | The operator's one-shot: pull, refresh the CodeGraph index, commit, push — the whole local cycle in one command. |

## Release and versioning

| Guide | What it does |
| --- | --- |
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
| --- | --- |
| [doc_revision_bump](doc_revision_bump.md) | The ONLY authorised way to change a document's §11.4.44 revision header. |
| [doc_header_scaffold](doc_header_scaffold.md) | Creates the §11.4.44 header in a document that has none, and normalises an offset timestamp to the equivalent `Z` instant. |
| [pi_frontmatter](pi_frontmatter.md) | The one Python implementation of "where does pi's YAML frontmatter start and end". |
| [backfill_md_metadata](backfill_md_metadata.md) | Backfills the §11.4.61 metadata table and table of contents, migrating a bold-line header into the table; leaves a file with header content inside its frontmatter alone and reports it. |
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
| --- | --- |
| [deepwiki](deepwiki.md) | Thin shell front end for the DeepWiki "Ask DeepWiki" badge engine. |
| [deepwiki_py](deepwiki_py.md) | The engine behind the badge: a verified indexing oracle plus an idempotent, byte-conservative README writer. |
| [test_deepwiki](test_deepwiki.md) | Entry point for the badge engine's deterministic, hermetic test suite — the command a gate, a reviewer or an operator runs to prove the engine still decides correctly after a change. |
| [mutation_test_deepwiki](mutation_test_deepwiki.md) | The paired mutation test proving the badge engine's own suite can actually fail (§1.1). |
| [test_deepwiki_hook_wiring](test_deepwiki_hook_wiring.md) | Proves the DeepWiki badge sync is wired into the constitution-pull seam, not merely present as an engine nobody invokes, and that the wiring is safe for a consumer project. |
| [mutation_test_deepwiki_hook_wiring](mutation_test_deepwiki_hook_wiring.md) | The paired mutation for the hook wiring: three single-point mutations to a copy of `post_update_hook.sh`, each of which the wiring test must catch. |

## Multi-track binding, labels and guard hooks

| Guide | What it does |
| --- | --- |
| [track_branch_label](track_branch_label.md) | The reference §11.4.182 work-stream labeler — the single source of truth for the work-stream identity label. |
| [guard-review-precheck](guard-review-precheck.md) | A PreToolUse guard that refuses a reviewer dispatch unless its prompt cites a receipt that verifies green for the head (shipped, not registered). |
| [guard-track-branch-label](guard-track-branch-label.md) | PreToolUse guard hook enforcing that every agent-dispatching tool call carries a §11.4.182 work-stream label. |
| [multitrack_work_binding](multitrack_work_binding.md) | The shared, project-agnostic resolver answering whether a changed-file set or ticket belongs to a logic-group whose canonical branch differs from the current one. |
| [guard-work-track-binding](guard-work-track-binding.md) | The PREVENTIVE layer of §11.4.191 — a PreToolUse guard hook. |
| [gen_agent_label_defs](gen_agent_label_defs.md) | Generates the agent-type definitions that carry the §11.4.182 label in the type name, because the agents list renders only the type and its progress. |
| [install_agent_extensions](install_agent_extensions.md) | The one idempotent seam that wires this repository's extensions into every detected coding agent; refuses to clobber a real file, idempotent, --dry-run/--off. |
| [install_agent_label_defs](install_agent_label_defs.md) | Derives the project's (track, branch) set and runs the generator for each into `<project>/.claude/agents/`. |
| [guard-forbidden-commands](guard-forbidden-commands.md) | A Claude Code PreToolUse guard hook — the anti-forgetting mechanical enforcement floor of §11.4.109. |

## Multi-track engine — aliases, sessions, locks and configuration

| Guide | What it does |
| --- | --- |
| [agent_label_frontmatter_check](agent_label_frontmatter_check.md) | A strict, generator-independent validator for agent-type label definitions (T`<N>`-`<branch>`-`<model>`-`<effort>`.md). It exists so the test suite can judge the generator's output with a parser that shares no code with the generator — the §11.4.245 oracle-independence discipline applied to a config generator. |
| [multitrack](multitrack.md) | multitrack.sh is the top-level entry point of the multi-track engine. It deliberately implements no mechanism of its own: it binds three already-built siblings into one command surface — multitrack_config.sh (host/config resolution + track enumeration), multitrack_registry.sh (the .ws_state/streams.tsv accessor) and multitrack_device_lock.sh (the device arbiter). |
| [multitrack_alias_orchestrator](multitrack_alias_orchestrator.md) | The alias ↔ track orchestration layer. It binds each track to exactly one Claude Toolkit alias (each alias is a distinct account/subscription), records the binding durably, and falls a track over to another alias when its own hits a limit — without losing its device leases. |
| [multitrack_balance](multitrack_balance.md) | A sourced library, not a CLI — the caller-side route policy for the worker pool. The spawner takes a first-class auth selector and hardcodes no alias; this file decides WHICH route each spawn uses. |
| [multitrack_bootstrap](multitrack_bootstrap.md) | The ONE idempotent command that wires the multi-track engine into a consuming project out of the box — run when a project first adds the constitution submodule, and on every later constitution pull (auto-fired from the §11.4.164 post-update seam). |
| [multitrack_build](multitrack_build.md) | A single-builder FIFO build queue. Tracks enqueue a rebuild request; one run-next worker pops the FIFO head under an flock, so at most ONE heavy build runs at a time (the §12.7/§12.8 "never two concurrent heavy builds" invariant, made mechanical). |
| [multitrack_checkout_owner_lock](multitrack_checkout_owner_lock.md) | The §11.4.119 single-resource-owner lock for the track checkout — the third resource class, alongside work items and devices. It guarantees that at most ONE writing agent owns a given checkout at a time, across every launch path: the headless supervisor, the interactive cwd-hook session, an operator shell, or any future launcher. |
| [multitrack_claim](multitrack_claim.md) | The exactly-once work-ITEM claim registry for parallel tracks: it guarantees that a workable item (any stable id — ATM-NNN, JIRA-123, a logical work group) is assigned to at most ONE track at a time, so two tracks can never both grab the same item and duplicate or clobber each other's work (§9.2). |
| [multitrack_conductor_monitor_autoarm](multitrack_conductor_monitor_autoarm.md) | multitrack-up auto-arms a rate-limit fallback monitor for every track worker it launches. The conductor session is never launched by multitrack-up (the operator starts it directly in the main checkout), so it used to get no monitor at all — the fallback simply did not fire for the conductor's own alias. This helper closes that gap. |
| [multitrack_config](multitrack_config.md) | This is a sourced library, not a CLI. source it and call its functions; it is read-only by design — every destructive drive operation lives in a different script, behind --apply + root + confirmation. |
| [multitrack_constitution_sync](multitrack_constitution_sync.md) | Keeps a consuming project's constitution/ checkout current with its upstream main — but only in the one direction that cannot lose work. It fetches and fast-forwards, and it refuses every other situation with a logged SKIPPED- decision. |
| [multitrack_cwd_hook](multitrack_cwd_hook.md) | The thin adapter that a Claude Toolkit cma_run wrapper invokes on every alias session start to learn which directory this session should work in. Given the alias label it prints the alias's bound track worktree, or prints nothing (the toolkit then leaves the session in its current checkout). |
| [multitrack_device_lock](multitrack_device_lock.md) | The capability-aware device arbiter: it hands out exclusive use of a shared, scarce pool of test devices (D1/D2 Orange Pi boards plus future nano_kvm devices) across N tracks that outnumber the M devices. A track leases devices selected by required capability, not just identity — the nano_kvm track asks for nano_kvm, the main track leases both boards for maximal coverage. |
| [multitrack_fallback_monitor](multitrack_fallback_monitor.md) | A side-effect-free background monitor that tails one Claude Code session transcript (JSONL) for a rate-limit signature and, only on a genuine quota-exhausted limit, invokes multitrack_alias_orchestrator.sh fallback --track T so that alias's track moves to a healthy alias. |
| [multitrack_host_budget](multitrack_host_budget.md) | A sourced library, not a CLI. It answers one question — "is it safe to start one more worker right now?" — by requiring ALL of three conditions: 1. pool cap — live workers < MT_MAX_WORKERS (default 4). There is no --force and no cap-bypass anywhere in the file. 2. build-quiet — no heavy build in flight (m -j, gradle, build_maxres, the JVM compile-daemon family). 3. §12.6 budget — the projected aggregate RSS of (live workers + one more) stays inside the host-safety lib's 60%-of-RAM ceiling, using the same arithmetic the AOSP build path already uses. |
| [multitrack_persistent_launch](multitrack_persistent_launch.md) | A sourced library, not a CLI — one function, mt_persistent_launch, that launches a background command into its own systemd user scope so it survives the teardown of the session or cron job that started it. |
| [multitrack_registry](multitrack_registry.md) | A small, dependency-light accessor for the multi-track stream registry .ws_state/streams.tsv — the §11.4.167(K) single source of truth for "is this track owed / what state is it in". It reads and writes individual columns under an flock so concurrent tracks cannot corrupt the file. |
| [multitrack_resolve_worktree](multitrack_resolve_worktree.md) | Deterministic resolver: given an alias name it prints the absolute path of the git worktree that alias should work in. It is the CORE of the "permanent multi-track switch" — the cwd-hook is merely its toolkit-facing adapter. |
| [multitrack_sessions](multitrack_sessions.md) | The headless spawn / drive / resume / status / stop primitive: the piece that lets a conductor (Track-1) drive an autonomous per-track worker with no human at a terminal. |
| [multitrack_supervisor](multitrack_supervisor.md) | The ruler self-supervisor + durable handoff. It closes a specific gap: the spawn registry (multitrack_sessions.sh) is tmpfs by design, so if the conductor dies at the same moment the tmpfs area is lost, every track's alias/session_id/worktree binding is gone with no way to know which track was talking to which alias, from where, with what session. |
| [track_label_audit](track_label_audit.md) | Audits a documentation tree for stale toolkit-alias work-stream labels of the form (T`<N>`/`<branch>` - `<alias>`). A label whose `<alias>` field disagrees with the LIVE alias (the toolkit currently driving this checkout) is stale — a §11.4.182 correctness defect that an alias switch would otherwise leave behind unnoticed. It reports each file:line so a switch never silently leaves wrong labels. |


## Multi-track engine — RED/GREEN guards and suites

| Guide | What it does |
| --- | --- |
| [test_gen_agent_label_defs](test_gen_agent_label_defs.md) | Hermetic test suite for gen_agent_label_defs.sh and the independent checker agent_label_frontmatter_check.py. |
| [test_install_agent_label_defs](test_install_agent_label_defs.md) | Hermetic test suite for install_agent_label_defs.sh and its wiring into scripts/post_update_hook.sh — the §11.4.164 seam that must regenerate the label definitions on every constitution pull. |
| [test_multitrack_alias_priority_limits](test_multitrack_alias_priority_limits.md) | Proves three §11.4.196 behaviours of multitrack_alias_orchestrator.sh at once: 1. native-first priority rank — a native alias outranks every provider; 2. per-alias reason-CLASS limit tracking — session, weekly and subscription limits carry materially different operational-again windows, and the class is recorded, never assumed; 3. auto-rebind on recovery — promote returns a track to a recovered higher-priority native. |
| [test_multitrack_bootstrap](test_multitrack_bootstrap.md) | The RED/GREEN proof for the out-of-the-box bootstrap seam — multitrack_bootstrap.sh plus constitution/skills/multitrack/register.sh. It proves the mechanism is load-bearing rather than aspirational. |
| [test_multitrack_conductor_autoarm](test_multitrack_conductor_autoarm.md) | Hermetic test of multitrack_conductor_monitor_autoarm.sh: does the conductor-session helper resolve alias/track/transcript, arm exactly ONE monitor, stay idempotent, and degrade gracefully when there is no transcript yet?. |
| [test_multitrack_cwd_hook_consumer_root](test_multitrack_cwd_hook_consumer_root.md) | Pins the consumer-root resolution precedence for multitrack_cwd_hook.sh, the one engine entry point that runs from outside any consumer checkout. |
| [test_multitrack_cwd_hook_owner_guard](test_multitrack_cwd_hook_owner_guard.md) | Proves two things about the checkout-owner advisory check inside multitrack_cwd_hook.sh: - (A) it can never break a session. The toolkit invokes the hook as cd "$(hook `<alias>`)" 2>/dev/null || true, so the only harm modes are a wrong path, a hang, or failing to print the worktree when it should. The suite drives every constructible failure — tool absent, unreadable, crashing, unexpected exit code, hanging, lock dir unwritable, owner dead, owner alive, resolver missing, resolver silent, malformed policy — and asserts the hook always exits 0 and behaves as it did before the check existed, except in the deliberate enforce-on-contention case. - (B) it is not decorative. The golden-bad case (a REAL live owner holding the REAL checkout-owner lock, including via the symlink alias) must produce the warning, and under enforce must withhold the worktree. The negative control (a genuinely free checkout) must stay silent — a warn-everything hook cannot pass. |
| [test_multitrack_excluded_aliases](test_multitrack_excluded_aliases.md) | Proves the machine-readable excluded_aliases: engine key. Before it existed, the engine read exactly one alias-policy scalar (conductor:); a consumer that wanted to exclude further aliases could say so only in prose comments, which the engine cannot read — so a documented-as-excluded alias was still positionally mapped onto a track. Policy must be READ, never inferred. |
| [test_multitrack_host_budget_jvm_daemons](test_multitrack_host_budget_jvm_daemons.md) | A permanent regression guard for the JVM-daemon tokens in multitrack_host_budget.sh's MT_HOST_BUDGET_BUILD_PGREP_PATTERN default. The four new tokens (gradle-launcher, ScalaCompileDaemon, GroovyCompileDaemon, kotlin-compiler-embeddable) were added, but the pre-existing test never exercised any of them — it only proved the six older tokens fired. A GREEN suite that never touches the new code is coverage theatre. |
| [test_multitrack_host_budget_rb02_pgrep](test_multitrack_host_budget_rb02_pgrep.md) | Proves the two related fixes in multitrack_host_budget.sh's build detection: - pattern-CARRIER immunity — a process that merely mentions a build token (a claude worker whose prompt quotes the pgrep pattern, the multitrack engine itself, the guard's own process) must not count as a heavy build; - vanished-PID liveness — a matched PID that has already died (the pgrep -f → /proc read race) must not count either, while a LIVE process with an unreadable cmdline still conservatively REFUSES. |
| [test_multitrack_monday_dryrun](test_multitrack_monday_dryrun.md) | The end-to-end chain proof for the whole ruler bridge. It chains spawn → fallback/reuse → ruler self-supervisor → bootstrap → auto-conductor into ONE scratch-environment run, so that "Monday activation" is a config flip (swap the mock claude for the real binary plus real tokens) rather than a first run. |
| [test_multitrack_native_first_fallback](test_multitrack_native_first_fallback.md) | Proves that _next_available_alias in multitrack_alias_orchestrator.sh selects a native alias whenever ANY non-cooled native exists — regardless of roster file order — and drops to a provider only when every native is cooled or excluded. |
| [test_multitrack_orchestrator_reconcile](test_multitrack_orchestrator_reconcile.md) | Permanent regression guard for a gawk built-in name collision. The cmd_reconcile awk program used the scalar exp (built from the JSON key expires); exp is a gawk built-in function, and gawk 5.1.0 fatal-errors the moment a built-in name is assigned as a scalar. reconcile was therefore silently broken: the awk program never completed, the snapshot was never rebuilt, yet the command printed "reconcile: bindings snapshot rebuilt" and exited 0. |
| [test_multitrack_orchestrator_reconcile_rc](test_multitrack_orchestrator_reconcile_rc.md) | The exit-status sibling of test_multitrack_orchestrator_reconcile.sh. That suite's own docstring honestly flags the second defect as out of its scope: cmd_reconcile ran awk '...' > tmp && mv -f tmp BIND and then an unconditional echo "reconcile: ..." as the subshell's last command. On a genuine awk failure the && correctly skipped the mv (no data loss) but the echo still ran, so cmd_reconcile always returned 0. |
| [test_multitrack_owner_lock_probe_race](test_multitrack_owner_lock_probe_race.md) | Guards the probe-vs-acquire race in multitrack_checkout_owner_lock.sh. check transiently acquires the exclusive flock for the fork+exec window of true. run used single-shot flock -n, so a would-be owner whose acquire landed inside a concurrent probe's held window was permanently refused — quoting the stale .holder metadata (a dead pid) as its "owner". Measured on the pre-fix tool: 2/30 stress iterations plus 1/3 full suite runs. The fix is flock -w 2. |
| [test_multitrack_persistent_launch_survives_session_teardown](test_multitrack_persistent_launch_survives_session_teardown.md) | The RED/GREEN proof for multitrack_persistent_launch.sh: does a daemon launched by that helper actually survive the teardown of the session that launched it, where a plain nohup ... & disown does not?. |
| [test_multitrack_redpin_mutations](test_multitrack_redpin_mutations.md) | The paired §1.1 mutations for the five multitrack regression guards whose RED artifact is PINNED to a pre-fix commit (the "redpin" class): - test_multitrack_orchestrator_reconcile.sh (awk exp → xp) - test_multitrack_orchestrator_reconcile_rc.sh (awk rc captured) - test_multitrack_sessions_argparse.sh (missing-value guard) - test_multitrack_sessions_pid_status.sh (no wrapper pid recorded) - test_multitrack_supervisor_wiring.sh (supervisor snapshot wired). |
| [test_multitrack_ruler_suite](test_multitrack_ruler_suite.md) | The test-suite aggregator for the ruler bridge. It auto-enumerates every test_multitrack_.sh under constitution/scripts/multitrack/ and under device/rockchip/rk3588/tests/, runs each at RED_MODE=0 (the GREEN-guard polarity), and emits a real-time append-only JSONL verdict stream — one line per test: name, verdict, evidence path, exit code — plus a plain-text summary. |
| [test_multitrack_sessions_argparse](test_multitrack_sessions_argparse.md) | Permanent regression guard for a genuine unbounded busy-loop in multitrack_sessions.sh's cmd_spawn / cmd_resume argument loops. |
| [test_multitrack_sessions_balance_autoselect](test_multitrack_sessions_balance_autoselect.md) | A wiring regression guard for multitrack_sessions.sh's opt-in balance integration. |
| [test_multitrack_sessions_pid_status](test_multitrack_sessions_pid_status.md) | Two permanent regression guards for multitrack_sessions.sh: - C2 — pid-reuse kill hazard. _spawn_pid=$$ recorded the wrapper's own pid (the synchronous -p worker had already exited by that line) as if it were a live, killable worker handle. A later cmd_stop kill "$_pid" could signal an arbitrary unrelated process once the kernel recycled that pid — a real §11.4.133 host-safety hazard. - C3 — dishonest terminal status. Spawn completion hardcoded status="running" regardless of outcome and never demoted it, so the live-count helper counted every already-finished spawn as permanently "live" — falsely refusing a re-spawn of the SAME track as "pool at cap" once all tracks had been spawned once (a self-inflicted permanent DoS on the spawn pool). |
| [test_multitrack_supervisor](test_multitrack_supervisor.md) | The RED/GREEN proof for multitrack_supervisor.sh — durable ruler state plus crash re-hydration. |
| [test_multitrack_supervisor_wiring](test_multitrack_supervisor_wiring.md) | Proves the supervisor is wired, not merely built. An independent review found multitrack_supervisor.sh's snapshot/watch reachable from nothing except its own test — no wrapper, orchestrator, bootstrap step or doc ever called them. In production nothing populated ruler_state.json and no watchdog ever ran, so the "crash-resilient ruler" claim was aspirational. |
| [test_multitrack_work_binding_submodule_db](test_multitrack_work_binding_submodule_db.md) | A permanent regression guard for multitrack_work_binding.sh's OWN superproject-walk registry discovery. |
| [test_ruler_suite_discovery](test_ruler_suite_discovery.md) | The meta-test of the aggregator test_multitrack_ruler_suite.sh: which members it discovers, which repository root it picks, and its exit and SKIP-reason semantics. |
@@SPLIT@@

## Reporting and feature scheduling

| Guide | What it does |
| --- | --- |
| [report_item](report_item.md) | Turns a plain-language `ISSUE` / `BUG` / `TASK` report into a real, fully-populated, fully-synced workable item (§11.4.202). |
| [schedule_feature_research](schedule_feature_research.md) | Turns a plain-language FEATURE description into a SCHEDULED — never synchronously executed — deep research and planning item (§11.4.213). |
| [issue_sync](issue_sync.md) | The entry point of the workable-items Issues mirror (§11.4.300): mirrors items from the project's SQLite database into the Issues of the declared tracker repositories, one issue per item. |
| [issues_sync_pipeline](issues_sync_pipeline.md) | The facade of the bidirectional workable-items and Issues pipeline (§11.4.300), bound to the Docs Chain context `issues-sync`. |
| [verify_issues_sync](verify_issues_sync.md) | The read-only verifier of the workable-items Issues mirror (§11.4.300(E)): whether the tracker mirror actually matches the database. |

## Agent CLI plugins and prefix commands

| Guide | What it does |
| --- | --- |
| [install_cli_agent_plugins](install_cli_agent_plugins.md) | The one idempotent command that makes the constitution's CLI-agent action directives and Agent Skills load out of the box in a consuming project. |
| [generate_agent_prefix_commands](generate_agent_prefix_commands.md) | Turns `actions/registry.yaml` — the single source of truth — into the LAYER-2 slash commands for every supported CLI agent. |
| [action_prefix_lib](action_prefix_lib.md) | The shared library of the universal `ACTION_NAME ::` prompt-prefix system (§11.4.140): the pure, agent-agnostic engine three consumers reuse. |

## HelixCode integration

| Guide | What it does |
| --- | --- |
| [helix_code_home](helix_code_home.md) | Sourced library that resolves `HELIX_CODE_HOME` using the 3-case contract of `docs/helix_code/INTEGRATION_PLAN.md §2.1`. |
| [helix_code_services](helix_code_services.md) | HelixCode service management wrappers: install, boot, stop, health-check and status for the HelixCode / HelixLLM / HelixAgent service fleet. |
| [helix_work_dir](helix_work_dir.md) | Resolves where agent scratch, transcripts, logs and temp dirs live, after the host root filesystem filled to 100% (§12.9). |

## Token-efficiency and host-safety libraries

| Guide | What it does |
| --- | --- |
| [storage_budget](storage_budget.md) | Companion to §12's four independent host-exhaustion axes — the DISK budget implementation. |
| [token_efficiency_lib](token_efficiency_lib.md) | §11.4.141 M5+M6 implementation. |
| [scoped_read](scoped_read.md) | §11.4.141 M4 implementation. |
| [scratch_root](scratch_root.md) | Companion to `scratch_root.sh` / `scratch_root.py`: a private scratch base chosen by a declared rule, with cleanup, and the signal-guarded mutation runner. |
| [context_compactor](context_compactor.md) | §11.4.141 M7 implementation. |
| [enable_prompt_caching_check](enable_prompt_caching_check.md) | §11.4.141 Measure M1: confirms the governance-prefix prompt cache is warm, from `cache_read_input_tokens` on the governance-bearing turns. |
| [filter_prompt_history](filter_prompt_history.md) | Searches every Claude Code prompt executed for the project and saves the matches, as full multi-line prompts, to a Markdown report. |
| [subagent_tier](subagent_tier.md) | §11.4.141 Measure M2: reads `actions/subagent_tiering.yaml`, prints a task class's model tier, and enforces the bright line. |
| [token_accounting](token_accounting.md) | The §11.4.141 token-efficiency measurement harness: reads the authoritative Anthropic `usage` object rather than estimating. |
| [jev-token-proof](jev-token-proof.md) | The §11.4.283 measured BEFORE/AFTER decision-layer token proof: one frozen workload, two arms, the providers' own `usage` fields, and evidence in the shape gate `CM-JEV-TOKEN-REDUCTION` reads. |

## Installation, update and setup

| Guide | What it does |
| --- | --- |
| [install](install.md) | A ~90-line forwarder, so the "pipe the download into bash" install convention keeps working; not an installer in its own right. |
| [install_constitution](install_constitution.md) | The full installer: adds or updates the Helix Constitution in a project as a git submodule at `submodules/constitution`. |
| [install_action_prefix](install_action_prefix.md) | Idempotent installer that wires the universal `ACTION_NAME ::` prompt-prefix system (§11.4.140) into a consuming project. |
| [setup](setup.md) | Two programs in one file, chosen by where it runs: hook mode inside an installed constitution checkout, and the one-line project bootstrap. |
| [portable_symlink_lib](portable_symlink_lib.md) | Relocation-proof symlink creation: the stored target is relative to the link's own location, so a link committed on one machine keeps resolving on every other. |
| [update](update.md) | The rebase-based, recursive update of a constitution checkout and every submodule below it, at every depth. |
| [update_constitution](update_constitution.md) | The risk-free, fast-forward-only update of the constitution submodule inside a consuming project. |

## Coordination

| Guide | What it does |
| --- | --- |
| [mechanical_tools](mechanical_tools.md) | The task-oriented user guide: how to reach for the right tool, what a correct invocation looks like, and how to read what comes back. |

## Pull-request delivery engine (§11.4.297, §11.4.288, §11.4.299)

One task branch, one pull request per task id, an independent review, a merge that keeps every reviewed commit
reachable, a read-back, then retirement. Start with the engine's own guide; the seven library guides below
cover one sourced file each, and the manual carries the phase table, the exit codes, the closed reason
inventory and the configuration reference.

| Guide | What it does |
| --- | --- |
| [pr_deliver](pr_deliver.md) | Deliver one unit of work through a pull request and never leave one stuck: the CLI surface, the state machine, every exit code and the full refusal inventory. |
| [steps](steps.md) | One closed state machine, S1–S12, in which every step is idempotent, resumable, and READS ITS EFFECT BACK from the provider or from git. |
| [precheck_run](precheck_run.md) | The implementation behind `precheck.sh`: the checks and the receipt. |
| [precheck](precheck.md) | Run the mechanical checks a reviewer should never have to find by eye, for one head, and write a receipt bound to that head. |
| [preflight](preflight.md) | This is the check the operator's absolute constraint depends on: the flow may be used only if a pull request can genuinely be created, reviewed AND merged. |
| [provider](provider.md) | Decide WHICH forge answers for the configured remote, WHICH credential may be used for it, and route every provider read and write to one adapter. |
| [provider_github](provider_github.md) | Implement the provider-neutral verb surface of `lib/provider.sh` over the `gh` CLI. |
| [provider_rest](provider_rest.md) | Implement the provider-neutral verb surface over the GitLab and Gitea REST APIs, because the GitLab CLI is unusable on this host. |
| [journal](journal.md) | Make an interrupted pull-request delivery RESUMABLE, and make "what did this run actually do" answerable without asking the provider. |
| [lock](lock.md) | One exclusive lock per `(repository slug, task id)`, taken BEFORE the engine mutates anything. |
| [selftest](selftest.md) | Runs every test suite of the pull-request delivery engine and prints one summary line per suite plus a total. |
| [selftest_mutations](selftest_mutations.md) | The paired mutation test (§1.1) of the delivery engine: every mutant must be killed, or the assertion it targets is decoration. |

The component's manual, task guide and FAQ sit beside these script guides:
[manual](../manuals/pr_delivery_engine_manual.md) ·
[task guide](../guides/pr_delivery_task_guide.md) ·
[FAQ](../faq/pr_delivery_faq.md) ·
[operator guide](../guides/pr_delivery_engine_guide.md) ·
[policy steps](../guides/pr_delivery_landing_guide.md).

---

## Third-party scanner and engine connectors

The external-tool and engine CONNECTOR directories, taken whole: the security-scanner
integrations (`trivy`, `zap`, `hawkscan`, `gitleaks`, `sonarqube`), the security scripts that
mutate forge state or scan a whole repository (`security`), the translation engines
(`translation`) and the semantic-index engine and its tests (`lumen`). Each description below is
the guide's own `## Overview` opening.

| Guide | What it does |
| --- | --- |
| [trivy_lib](trivy_lib.md) | Shared helpers for the Trivy (filesystem vulnerability scanner) integration. |
| [trivy_run_scan](trivy_run_scan.md) | Runs a real `trivy <type>` scan against the invocation project and captures the REAL findings as sink-side evidence: `findings.json` (Trivy's own JSON) plus a Markdown report, both under `<root>/qa-results/trivy/<UTC stamp>/`. |
| [trivy_install_check](trivy_install_check.md) | Proves the Trivy CLI is installed and runnable BEFORE any scan is attempted, and records the observed version as evidence. |
| [zap_lib](zap_lib.md) | Shared helpers for the OWASP ZAP integration. |
| [zap_run_scan](zap_run_scan.md) | Runs ZAP's own `zap-baseline.py` inside the official container image against `ZAP_TARGET` — a one-shot rootless-podman run with `--network host` — and captures the real alerts as evidence (`zap-report.json`, `zap-report.html`, `zap.log`, plus a Markdown report). |
| [zap_install_check](zap_install_check.md) | Proves the LOCAL prerequisites for the ZAP integration are met before any scan: rootless podman on `PATH` and the ZAP image present or pullable. |
| [hawkscan_lib](hawkscan_lib.md) | Shared helpers for the HawkScan (StackHawk DAST) integration. |
| [hawkscan_run_scan](hawkscan_run_scan.md) | Runs a real HawkScan (StackHawk) DAST scan through StackHawk's backend, or FAILS OPEN with a loud warning when the operator-only account setup is incomplete. |
| [hawkscan_install_check](hawkscan_install_check.md) | Reports whether the LOCAL prerequisites for HawkScan are met (a container runtime, and the image cached or pullable) and then reports — WITHOUT failing — the state of the operator-only StackHawk account setup. |
| [gitleaks_lib](gitleaks_lib.md) | Shared helpers for the gitleaks (secrets-in-history) integration. |
| [scan_engine](scan_engine.md) | The structural secret-scan engine behind `gitleaks_run_scan.sh` and `history_secret_scan.sh`: scans every object through a scanner-owned mirror with control needles. |
| [gitleaks_run_scan](gitleaks_run_scan.md) | Scans the invocation project's FULL git history for secrets with `gitleaks detect`, and captures the real findings as evidence. |
| [gitleaks_install_check](gitleaks_install_check.md) | Proves the gitleaks CLI is installed and answers before any scan is attempted, and records the observed version as evidence. |
| [sonarqube_lib](sonarqube_lib.md) | Shared helpers for the SonarQube integration: config resolvers, a host-readiness preflight, tool presence, server-status probes, the evidence-directory layout, and the automatic registry login that must happen before the compose stack pulls its images. |
| [sonarqube_container](sonarqube_container.md) | Controls the singleton SonarQube Community Build + PostgreSQL stack through rootless `podman-compose` on the declarative compose file in `./compose`. |
| [sonarqube_run_scan](sonarqube_run_scan.md) | Analyses the invocation project with `sonar-scanner`, waits for the server-side Compute-Engine task to finish, then pulls the ACTUAL findings (issues, measures, quality gate) back from the SonarQube Web API into a captured-evidence directory. |
| [sonarqube_install_check](sonarqube_install_check.md) | Proves the SonarScanner CLI is installed and runnable before any analysis is attempted, and additionally reports the supporting toolchain (podman, a compose runtime, curl) and the host Elasticsearch readiness. |
| [registry_login](registry_login.md) | Non-interactive container-registry authentication for scans that pull images, for either podman or docker, without a human and without a secret reaching argv, stdout, stderr or a log. |
| [test_registry_login](test_registry_login.md) | UNIT-CLASS gate-logic test of `registry_login.sh`: it proves the script's own DECISIONS, not that a real registry login works. |
| [test_registry_login_mutation_test](test_registry_login_mutation_test.md) | The paired mutation test that proves the registry-login suites are load-bearing rather than decorative. |
| [test_registry_login_wiring](test_registry_login_wiring.md) | UNIT-CLASS test of the CALL SITE rather than the login script: it proves that `sonarqube_container.sh up` runs the registry login BEFORE the compose pull (the only image pull in `scripts/sonarqube/`), and that a refused or rejected login stops the command instead of letting an unauthenticated pull proceed. |
| [translate-pipeline](translate-pipeline.md) | Translates one Markdown file into Russian (`ru`) or Serbian (`sr`) with the HelixTranslate `unified-translator` engine, in one of two modes: **plain** (translate the whole file) or **article** (`--article`: keep the YAML frontmatter BYTE-IDENTICAL and translate only the body after the closing `---`). |
| [review_translation](review_translation.md) | An INDEPENDENT per-language translation reviewer. |
| [review-translations](review-translations.md) | Batch driver for the independent translation reviewer: for each translated article under `<site-root>/_article_src/<lang>/`, it runs `review_translation.py` against the English source of the same slug and appends one row per article to a Markdown report, then prints a PASS/FAIL/ERROR total. |
| [render-articles](render-articles.md) | Renders article Markdown sources into standalone HTML fragments for a site's "Read more" modal. |
| [fake_ollama](fake_ollama.md) | A minimal Ollama stand-in for the Lumen tests. |
| [test_gen_lumenignore](test_gen_lumenignore.md) | Black-box test of `gen_lumenignore.py` that validates the generator THROUGH THE REAL LUMEN WALKER: it builds a fixture repository, generates a `.lumenignore` from a scope file, runs `lumen index` against the stub embedder, and then asserts the EXACT set of files Lumen actually indexed. |
| [test_lumen_verify](test_lumen_verify.md) | Hermetic test of `lumen_verify.sh` using a STUB `lumen` binary, so no real index, no embedder and no network are involved. |
| [credscan](credscan.md) | A COUNTS-ONLY credential-shape scanner with a baseline ratchet. |
| [credscan_hook](credscan_hook.md) | A counts-only Claude Code hook that inspects an event's text for credential shapes and either BLOCKS the prompt (high-confidence classes, `UserPromptSubmit`, `block` mode) or adds a warning as `additionalContext`. |
| [credscan_check_timer](credscan_check_timer.md) | The unattended, low-priority ratchet check. |
| [install_timer](install_timer.md) | Idempotent installer for the credscan `systemd --user` timer. |
| [test_credscan](test_credscan.md) | The test-first suite for `credscan.py` and `credscan_hook.py`, driven through the REAL CLI invocation path (`subprocess.run([sys.executable, "-I", …])` for the scanner, the hook fed JSON on stdin) rather than by importing internals — so argument parsing, exit codes, stdin handling and file permissions are all under test. |
| [forge_branch_protect](forge_branch_protect.md) | Blocks force-push and deletion of ONE branch (default `main`) on the forges that host this project, and nothing else. |
| [github_actions_inventory_disable](github_actions_inventory_disable.md) | Inventories GitHub Actions across the own orgs and — only on an explicit, heavily guarded request — disables Actions for an EXPLICIT, PINNED list of 9 repositories. |
| [history_secret_scan](history_secret_scan.md) | A read-only full-history secret scan of ONE repository across ALL of its remotes, with control needles planted INSIDE the scanned mirror. |

## Mechanical-work tools (§11.4.274)

The deterministic, decision-free loops an agent would otherwise perform one tool call at a time. Each
shares the same three-fact exit vocabulary (`0` ran and matched / `1` ran and found something / `2`
could not run), and each refuses to let "could not look" read as "found nothing".

| Guide | Summary |
| --- | --- |
| [anchor_census](anchor_census.md) | Counts governance anchors across N carrier files, verifies each id opens exactly one block per carrier, and verifies the carriers hold the same set. |
| [await_condition](await_condition.md) | Waits until a condition holds, with a hard ceiling, and reports WHICH outcome the wait ended on — a timeout can never read as success. |
| [census_query](census_query.md) | Runs a counting query that proves it can see: a positive needle it MUST find and a negative needle it MUST NOT, both mandatory, or no count is emitted. |
| [mech_common](mech_common.md) | The shared shell library every mechanical tool sources: exit-code vocabulary, ANSI stripping, order-independent summary parsing, and tree fingerprinting. |
| [mutation_harness](mutation_harness.md) | Applies one named mutation to a scratch copy of a tree, runs one suite, reports the counts, restores, and proves the source tree is byte-identical. |
| [residue_scan](residue_scan.md) | Scans a tree for paired-mutation residue without drowning in the self-references that make a naive scan useless. |
| [suite_fanout](suite_fanout.md) | Runs N named test suites, tabulates exit code and pass/fail counts, and reports only the deltas against a recorded baseline. |
| [assert](assert.md) | The assertion helpers used by the mechanical test suites — deliberately self-contained so the tools' tests depend on no consumer harness. |
| [run_all](run_all.md) | Runs every mechanical test suite and aggregates the counts in the shape the tools themselves parse (also covers the same-basename `scripts/anchors/tests/run_all.sh`). |
| [test_anchor_census](test_anchor_census.md) | Tests for `anchor_census.sh`, carrying both control needles and a dedicated false-null case. |
| [test_await_condition](test_await_condition.md) | Tests for `await_condition.sh`, organised around the property that a TIMEOUT can never be read as success. |
| [test_census_query](test_census_query.md) | Tests for `census_query.sh`, pinning the out-of-scope positive control and the single-needle-for-a-set traps. |
| [test_mech_common](test_mech_common.md) | Tests for `lib/mech_common.sh`, including the two REAL sed/locale defects that left the ANSI strip a silent no-op. |
| [test_mutation_harness](test_mutation_harness.md) | Tests for `mutation_harness.sh`, organised around the failure paths where a mutation loop bluffs. |
| [test_residue_scan](test_residue_scan.md) | Tests for `residue_scan.sh`; control needles are the point, and the self-reference case runs against the real tool directory. |
| [test_suite_fanout](test_suite_fanout.md) | Tests for `suite_fanout.sh`, covering the cases where a fan-out lies — unmeasurable and vanished suites. |

## Test-catalog engine

The universal catalog engine and its derivation modules. Every field is DERIVED from source text or git
history, never authored; roots and taxonomy are injected at runtime, so the engine carries no
consumer-project literal (§11.4.28).

| Guide | Summary |
| --- | --- |
| [generate_catalog](generate_catalog.md) | The universal TEST CATALOG engine entry point: scans injected test roots and emits `catalog.json` plus a hierarchical Markdown catalog and a self-contained HTML page. |
| [scan](scan.md) | Walks the injected test roots, dispatches each file to its per-type parser, and annotates dates, version, cluster and component. |
| [parse_gate](parse_gate.md) | Parses a pre-build gate file into one record per `CM-*` gate, recognising all three gate-registration forms structurally rather than only the literal banner. |
| [parse_mutation](parse_mutation.md) | Parses the §1.1 paired-mutation file into one record per mutation block, carrying the gate each mutation pairs with. |
| [parse_shell](parse_shell.md) | Parses a shell test script into a structured record — name, description, step list and source markers — every field derived, never authored. |
| [parse_helixqa](parse_helixqa.md) | Parses a HelixQA test-bank YAML into one record per test_case, scoped to the project-owned banks only. |
| [derive](derive.md) | Derives cluster and component from a PROJECT-injected taxonomy; the engine knows no clusters, and an unmatched record becomes `uncategorised` rather than a guess. |
| [gitmeta](gitmeta.md) | Derives created/updated dates per file from ONE `git log --name-status` pass, rather than a per-file `--follow` walk. |
| [render](render.md) | Renders records into a hierarchical Markdown catalog and a self-contained offline HTML page with no CDN and no server. |
| [validate_catalog](validate_catalog.md) | Self-validation of the catalog deriver against both golden fixtures, so a deriver that passes its golden-bad is caught rather than trusted. |
| [test_parse_gate_wrappers](test_parse_gate_wrappers.md) | Behaviour plus paired-mutation test of the three gate-registration forms, with an optional mode that asserts coverage against a real gate file. |
| [test_parse_mutation](test_parse_mutation.md) | Behaviour plus paired-mutation test of `parse_mutation.py`, added because a manifest row claimed a coverage that did not exist. |

## Dependency-manifest verification (§11.4.31)

Every own-org repository must carry a tracked, well-formed `helix-deps.yaml`. These tools verify that, and
give bash consumers ONE structural reader instead of hand-written line parsers that duplicate keys, quoted
keys and `key :` spacing all fooled.

| Guide | Summary |
| --- | --- |
| [verify_helix_deps_manifests](verify_helix_deps_manifests.md) | The canonical verifier and skeleton generator: walks the root, its submodules and the hub's, and reports one verdict per repository. |
| [helix_deps_manifest](helix_deps_manifest.md) | The engine behind the verifier — the tree walk, the schema rules and the scaffold heuristics — so exactly one implementation exists. |
| [helix_deps_tsv](helix_deps_tsv.md) | The ONE structural manifest reader for bash consumers, emitting one US-separated record per dep (also covers the sourced `helix_deps_tsv.sh` wrapper). |
| [helix_deps_field](helix_deps_field.md) | Reads named fields of one named dep through the same strict loader, including fields the TSV reader does not emit. |
| [override_guard](override_guard.md) | Production-safe test-override resolution: an override is honoured only in test mode AND only under the temp root, so a stray variable cannot swap the parser. |

## Adding a guide

A new `scripts/**` tool needs, in the SAME commit (§11.4.18): its in-source documentation block, its
guide here named for the script (`<script-name>.md`), and a row in this index. A guide that exists but
is not listed here is an orphan (§11.4.212) — this index is what makes it reachable.

**The guide's filename is the script's basename with its extension REPLACED, not appended.**
`scripts/lib/sync_wizard_ui_block.sh` → `sync_wizard_ui_block.md`, never
`sync_wizard_ui_block.sh.md`. The §11.4.18 checker looks for `<basename-without-extension>.md`, so a
`.sh.md` guide counts as **missing** for its script *and* is an orphan here — the work looks done
while two gates report it undone. (This happened: the guide was committed as `.sh.md` and the script
stayed in the ratchet's unguided set.)

### Do data files get a guide?

The rule is *is it generated, or is it data a human is expected to maintain and a companion gate must
stay aligned with?*

- **Hand-maintained DATA that is load-bearing gets its own guide.** `scripts/lib/protected_paths.list`
  is the precedent: it is the protected-path set `safe_rm.sh` reads, and editing it is only half a
  change because the PreToolUse guard carries its own separate set. That coupling is exactly what a
  reader cannot guess, so it gets a guide (`protected_paths.md`).
- **A GENERATED artefact does not get its own guide.** It is documented inside its generator's guide,
  which is the thing a reader can actually act on. `scripts/lib/logo_ascii.txt` is the precedent: its
  own header says `GENERATED FILE, DO NOT EDIT BY HAND` and names its regenerator, so a reader who
  wants to change it needs `gen_logo_ascii.md`, and a second guide could only drift from it.

A data file that is neither generated nor load-bearing needs no guide; state that decision when you
add it, rather than leaving the question open.

- [__init__.py — the issue_sync package initialiser (scripts/issue_sync)](__init__.md)
- [_paths.py — location-independent paths for the anchors tests](_paths.md)
- [adapters/lib/adapter_lib.sh](adapter_lib.md)
- [affected_set.py](affected_set.md)
- [anchor_lib.py — the single anchor parser and group classifier](anchor_lib.md)
- [backstop.sh](backstop.md)
- [adapters/base.py — the adapter contract and the HTTPS transport](base.md)
- [baseline_replay.sh](baseline_replay.md)
- [bincache.sh](bincache.md)
- [check_deps.sh — the PyYAML prerequisite check](check_deps.md)
- [cli.py](cli.md)
- [cm_agent_extension_surface_complete.sh](cm_agent_extension_surface_complete.md)
- [cm_agent_extension_surface_complete_mutation_test.sh](cm_agent_extension_surface_complete_mutation_test.md)
- [cm_agent_type_label.sh](cm_agent_type_label.md)
- [cm_anchor_detects_tail_truncation.sh](cm_anchor_detects_tail_truncation.md)
- [cm_anchor_record_complete.sh](cm_anchor_record_complete.md)
- [cm_badge_closed_color_vocabulary.sh](cm_badge_closed_color_vocabulary.md)
- [cm_badge_machine_derived_source.sh](cm_badge_machine_derived_source.md)
- [cm_badge_self_validated.sh](cm_badge_self_validated.md)
- [cm_bridge_layer_presence.sh](cm_bridge_layer_presence.md)
- [cm_build_on_source_proven_not_test_side.sh](cm_build_on_source_proven_not_test_side.md)
- [cm_canonical_root_clarity.sh](cm_canonical_root_clarity.md)
- [cm_chain_entry_union_rule.sh](cm_chain_entry_union_rule.md)
- [cm_chain_integrity_detects_alteration.sh](cm_chain_integrity_detects_alteration.md)
- [cm_cli_agent_plugins_wired.sh](cm_cli_agent_plugins_wired.md)
- [cm_codegraph_mcp_health.sh](cm_codegraph_mcp_health.md)
- [cm_codegraph_single_writer.sh](cm_codegraph_single_writer.md)
- [cm_constitution_auto_propagation.sh](cm_constitution_auto_propagation.md)
- [cm_constitution_auto_propagation_mutation_test.sh](cm_constitution_auto_propagation_mutation_test.md)
- [cm_constitution_index_fresh.sh](cm_constitution_index_fresh.md)
- [cm_continuum_resume_engine_present.sh](cm_continuum_resume_engine_present.md)
- [cm_control_needle_required.sh](cm_control_needle_required.md)
- [cm_dangerous_combination_fail_closed.sh](cm_dangerous_combination_fail_closed.md)
- [cm_decisions_override_valid.sh](cm_decisions_override_valid.md)
- [cm_decisions_wizard_safety.sh](cm_decisions_wizard_safety.md)
- [cm_dependency_adoption_admitted.sh](cm_dependency_adoption_admitted.md)
- [cm_dependency_register_verdicts.sh](cm_dependency_register_verdicts.md)
- [cm_architecture_diagram_present_accurate.sh](cm_architecture_diagram_present_accurate.md)
- [cm_dataflow_diagram_per_service.sh](cm_dataflow_diagram_per_service.md)
- [cm_diagram_embedded_not_orphan.sh](cm_diagram_embedded_not_orphan.md)
- [cm_sequence_diagram_per_critical_workflow.sh](cm_sequence_diagram_per_critical_workflow.md)
- [cm_statemachine_diagram_per_stateful_entity.sh](cm_statemachine_diagram_per_stateful_entity.md)
- [cm_escape_ratchet.sh](cm_escape_ratchet.md)
- [cm_escape_ratchet_selftest.sh](cm_escape_ratchet_selftest.md)
- [cm_every_finding_closed_or_tracked.sh](cm_every_finding_closed_or_tracked.md)
- [cm_evidence_analyzer_self_validated.sh](cm_evidence_analyzer_self_validated.md)
- [cm_faq_from_real_questions.sh](cm_faq_from_real_questions.md)
- [cm_feature_directive.sh](cm_feature_directive.md)
- [cm_firebase_review_cadence.sh](cm_firebase_review_cadence.md)
- [cm_firebase_review_cadence_mutation_test.sh](cm_firebase_review_cadence_mutation_test.md)
- [cm_first_refusal_observed.sh](cm_first_refusal_observed.md)
- [cm_full_suite_manifest_complete.sh](cm_full_suite_manifest_complete.md)
- [cm_gate_env_reads_allowlisted.sh](cm_gate_env_reads_allowlisted.md)
- [cm_gate_ledger_ratchet.sh](cm_gate_ledger_ratchet.md)
- [cm_geo_substitute_anchor_wired.sh](cm_geo_substitute_anchor_wired.md)
- [cm_git_hooks_installed.sh](cm_git_hooks_installed.md)
- [cm_github_issues_source_anchor_wired.sh](cm_github_issues_source_anchor_wired.md)
- [cm_guard_class_p_not_overridable.sh](cm_guard_class_p_not_overridable.md)
- [cm_guide_per_user_workflow.sh](cm_guide_per_user_workflow.md)
- [cm_healthcheck_covers_served_ports.sh](cm_healthcheck_covers_served_ports.md)
- [cm_helix_deps_manifest_present.sh](cm_helix_deps_manifest_present.md)
- [cm_helix_deps_ref_matches_gitlink.sh](cm_helix_deps_ref_matches_gitlink.md)
- [cm_hub_engine_no_ownorg_nesting.sh](cm_hub_engine_no_ownorg_nesting.md)
- [cm_installer_no_push_no_force.sh](cm_installer_no_push_no_force.md)
- [cm_installer_script_modes.sh](cm_installer_script_modes.md)
- [cm_installer_snippets_consistent.sh](cm_installer_snippets_consistent.md)
- [cm_installer_truncation_safe.sh](cm_installer_truncation_safe.md)
- [cm_instrument_trap_scan.sh](cm_instrument_trap_scan.md)
- [cm_issue_sync_template_default_off.sh](cm_issue_sync_template_default_off.md)
- [cm_issue_sync_verifier_proof.sh](cm_issue_sync_verifier_proof.md)
- [cm_issues_sync_pipeline_proof.sh](cm_issues_sync_pipeline_proof.md)
- [cm_jev_bootstrap_idempotent.sh](cm_jev_bootstrap_idempotent.md)
- [cm_jev_detection.sh](cm_jev_detection.md)
- [cm_jev_token_reduction.sh](cm_jev_token_reduction.md)
- [cm_jev_wiring.sh](cm_jev_wiring.md)
- [cm_killpg_pgid_guard.sh](cm_killpg_pgid_guard.md)
- [cm_killpg_pgid_guard_scope_selftest.sh](cm_killpg_pgid_guard_scope_selftest.md)
- [cm_label_sync_adapters.sh](cm_label_sync_adapters.md)
- [cm_label_sync_core.sh](cm_label_sync_core.md)
- [cm_label_sync_hooks.sh](cm_label_sync_hooks.md)
- [cm_label_sync_mcp.sh](cm_label_sync_mcp.md)
- [cm_label_sync_render.sh](cm_label_sync_render.md)
- [cm_ledger_row_typed_from_closed_vocabulary.sh](cm_ledger_row_typed_from_closed_vocabulary.md)
- [cm_llmctl_submodule_nonrecursive.sh](cm_llmctl_submodule_nonrecursive.md)
- [cm_machine_evidence_at_every_gate.sh](cm_machine_evidence_at_every_gate.md)
- [cm_mechanism_observed_refusing.sh](cm_mechanism_observed_refusing.md)
- [cm_mermaid_renders.sh](cm_mermaid_renders.md)
- [cm_multitrack_engine_in_constitution.sh](cm_multitrack_engine_in_constitution.md)
- [cm_mutation_score_on_diff.sh](cm_mutation_score_on_diff.md)
- [cm_no_narrative_only_pass.sh](cm_no_narrative_only_pass.md)
- [cm_no_nested_markdown_fence_leak.sh](cm_no_nested_markdown_fence_leak.md)
- [cm_opendesign_ui_system.sh](cm_opendesign_ui_system.md)
- [cm_oracle_strategy_named_and_independent.sh](cm_oracle_strategy_named_and_independent.md)
- [cm_pr_delivery_account_name_free.sh](cm_pr_delivery_account_name_free.md)
- [cm_pr_delivery_anchor_wired.sh](cm_pr_delivery_anchor_wired.md)
- [cm_provisional_done_anchor_wired.sh](cm_provisional_done_anchor_wired.md)
- [cm_readme_badge_row_at_top.sh](cm_readme_badge_row_at_top.md)
- [cm_readme_doc_link_section_present.sh](cm_readme_doc_link_section_present.md)
- [cm_readme_doc_link_section_present_mutation_test.sh](cm_readme_doc_link_section_present_mutation_test.md)
- [cm_release_gate_anchor_wired.sh](cm_release_gate_anchor_wired.md)
- [cm_release_tag_carry.sh](cm_release_tag_carry.md)
- [cm_reporting_directives.sh](cm_reporting_directives.md)
- [cm_repro_first_anchor_wired.sh](cm_repro_first_anchor_wired.md)
- [cm_rule_binds_to_seam.sh](cm_rule_binds_to_seam.md)
- [cm_scope_and_image_noworse_anchor_wired.sh](cm_scope_and_image_noworse_anchor_wired.md)
- [cm_setup_prompt_latest_present.sh](cm_setup_prompt_latest_present.md)
- [cm_state_fields_anchor_wired.sh](cm_state_fields_anchor_wired.md)
- [cm_submodule_pin_not_downgraded.sh](cm_submodule_pin_not_downgraded.md)
- [cm_submodule_pin_not_downgraded_confusables.tsv](cm_submodule_pin_not_downgraded_confusables.md)
- [cm_submodule_pin_not_downgraded_inventory.tsv](cm_submodule_pin_not_downgraded_inventory.md)
- [cm_submodule_pin_not_downgraded_members.py](cm_submodule_pin_not_downgraded_members.md)
- [cm_submodule_pin_not_downgraded_sites.py](cm_submodule_pin_not_downgraded_sites.md)
- [cm_unreferenced_gate_bound_or_retired.sh](cm_unreferenced_gate_bound_or_retired.md)
- [cm_workable_items_db_present.sh](cm_workable_items_db_present.md)
- [cm_workable_items_db_present_mutation_test.sh](cm_workable_items_db_present_mutation_test.md)
- [cm_workable_items_db_tracked.sh](cm_workable_items_db_tracked.md)
- [cm_workable_items_db_tracked_mutation_test.sh](cm_workable_items_db_tracked_mutation_test.md)
- [cm_version_increment_on_deploy.sh](cm_version_increment_on_deploy.md)
- [cm_waiver_rostered_expiry_tracked.sh](cm_waiver_rostered_expiry_tracked.md)
- [cm_waiver_rostered_expiry_tracked_mutation_test.sh](cm_waiver_rostered_expiry_tracked_mutation_test.md)
- [cm_wizard_ui_block_consistent.sh — the gate that runs `sync_wizard_ui_block.sh --check`](cm_wizard_ui_block_consistent.md)
- [cm_zero_findings_audit_sweep.sh](cm_zero_findings_audit_sweep.md)
- [cm_zero_findings_monotone_ratchet.sh](cm_zero_findings_monotone_ratchet.md)
- [collect_baseline.py](collect_baseline.md)
- [common.sh (scripts/forge/lib)](common.md)
- [completion_probe.sh](completion_probe.md)
- [config.py](config.md)
- [constitution_generate.py — generate and verify the index](constitution_generate.md)
- [constitution_layout.sh](constitution_layout.md)
- [constitution_link_check.py — verify every §-citation resolves](constitution_link_check.md)
- [constitution_wiring_audit.py — the per-anchor wiring-gap report](constitution_wiring_audit.md)
- [credentials.sh (scripts/forge/lib)](credentials.md)
- [critical_blocker_gate.sh — the §11.4.271 waiver classifier](critical_blocker_gate.md)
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
- [gen_logo_ascii.py — the generated logo ASCII art and its provenance header](gen_logo_ascii.md)
- [gitea.md (scripts/forge/providers)](gitea.md)
- [gitflic.md (scripts/forge/providers)](gitflic.md)
- [github.md (scripts/forge/providers)](github.md)
- [gitlab.md (scripts/forge/providers)](gitlab.md)
- [gitverse.md (scripts/forge/providers)](gitverse.md)
- [handoff.py](handoff.md)
- [heartbeat.sh](heartbeat.md)
- [hook_install.sh](hook_install.md)
- [host_guard.sh](host_guard.md)
- [host_report.py](host_report.md)
- [http.sh (scripts/forge/lib)](http.md)
- [inbound.py](inbound.md)
- [inproc_driver.py](inproc_driver.md)
- [adapters/install_adapters.sh](install_adapters.md)
- [install_label_sync.sh](install_label_sync.md)
- [io_trace.sh](io_trace.md)
- [adapters/lib/label-adapter-event.sh](label-adapter-event.md)
- [mcp/label-mcp.sh](label-mcp.md)
- [hooks/label-sync-lib.sh](label-sync-lib.md)
- [hooks/label-sync-prompt.sh](label-sync-prompt.md)
- [hooks/label-sync-session-start.sh](label-sync-session-start.md)
- [hooks/label-sync-stop.sh](label-sync-stop.md)
- [labelctl.sh](labelctl.md)
- [measure_toon_savings.py](measure_toon_savings.md)
- [render/lib.sh](lib.md)
- [live_probe.sh](live_probe.md)
- [migrate.sh](migrate.md)
- [mode.py](mode.md)
- [offline_status.py](offline_status.md)
- [payload.py](payload.md)
- [pipeline.py](pipeline.md)
- [pr_deliver.sh](pr_deliver.md)
- [pr_deliver.sh](pr_deliver.md)
- [pr_selftest.sh](pr_selftest.md)
- [pr_selftest.sh](pr_selftest.md)
- [pr_selftest_mutations.sh](pr_selftest_mutations.md)
- [pr_selftest_mutations.sh](pr_selftest_mutations.md)
- [precheck_pack.sh](precheck_pack.md)
- [precheck_pack_build.sh](precheck_pack_build.md)
- [protected_paths.list](protected_paths.md)
- [prove_failure.py — the §1.1 mutation proof of the verifier](prove_failure.md)
- [prove_mutations.sh](prove_mutations.md)
- [prove_pipeline.py — the §1.1 mutation proof of the facade and inbound](prove_pipeline.md)
- [push_all_upstreams.sh](push_all_upstreams.md)
- [race_git_shim.py](race_git_shim.md)
- [redact.py](redact.md)
- [registry.py](registry.md)
- [repo_verify.py](repo_verify.md)
- [hooks/request_history_append.sh](request_history_append.md)
- [review_record.py](review_record.md)
- [review_round.sh — the §11.4.47 Firebase review pass](review_round.md)
- [robustness_checks.py](robustness_checks.md)
- [run_all_toon_tests.sh (tests/toon/run_all.sh)](run_all_toon_tests.md)
- [tests/run_all.sh — run every anchors test in one pass](run_all.md)
- [safe_rm.sh](safe_rm.md)
- [select_sample.py](select_sample.md)
- [setup_prompt_extract.sh](setup_prompt_extract.md)
- [render/statusline.sh](statusline.md)
- [store.py](store.md)
- [sync_all_upstreams.sh / sync_all_upstreams.py](sync_all_upstreams.md)
- [sync_step_lib.sh](sync_step_lib.md)
- [sync_wizard_ui_block.sh — keeps setup.sh's embedded output-convention block byte-identical to wizard_ui.sh](sync_wizard_ui_block.md)
- [tce_normalize_ref.py](tce_normalize_ref.md)
- [tests/test_adapters.py — offline adapter request-shape tests](test_adapters.md)
- [tests/test_anchor_lib.py — the anchor parser and metadata tests](test_anchor_lib.md)
- [tests/test_bare_numbered_heading_form.py — the `### N.M` anchor form](test_bare_numbered_heading_form.md)
- [tests/test_config.py — the fail-closed config loader tests](test_config.md)
- [tests/test_cwd_independence.py — the tests must not depend on the cwd](test_cwd_independence.md)
- [test_doc_header_scaffold.sh](test_doc_header_scaffold.md)
- [tests/test_engine_cli.py — engine and CLI logic tests](test_engine_cli.md)
- [tests/test_generate_minors.py — regression pins for N-1, N-2, N-5](test_generate_minors.md)
- [test_generate_summaries.sh](test_generate_summaries.md)
- [test_transport_chaos.py](test_transport_chaos.md)
- [test_transport_chaos_mutation.py](test_transport_chaos_mutation.md)
- [tests/test_generate_us1.py — the sample-anchor round-trip](test_generate_us1.md)
- [tests/test_generate_us1_full.py — the round-trip over ALL anchors](test_generate_us1_full.md)
- [tests/test_generate_us3.py — the generator's behaviour and failure contracts](test_generate_us3.md)
- [tests/test_link_check.py — the citation-resolution tests](test_link_check.md)
- [tests_pipeline/test_pipeline.py — facade, inbound and reconcile tests](test_pipeline.md)
- [tests/test_query_us2.py — the queryable-metadata tests](test_query_us2.md)
- [tests/test_redact.py — the redaction gate and field-allowlist tests](test_redact.md)
- [tests/test_regeneration_matches_committed.py — committed output vs a fresh regeneration](test_regeneration_matches_committed.md)
- [tests/test_review_fixes.py — independent-review regression pins](test_review_fixes.md)
- [test_safe_rm.sh — the safe_rm.sh suite, and the fake-rm sandbox that makes testing a delete helper safe](test_safe_rm.md)
- [tests/test_status.py — offline pending-change report tests](test_status.md)
- [test_tmp_run_dir.sh — the tmp_run_dir.sh suite: real signals, signal re-raise, and paired mutations](test_tmp_run_dir.md)
- [tests/test_translation_anchor_citations.py — stale translation-sense 140/141 citations](test_translation_anchor_citations.md)
- [test_user_bus_env.sh — the user_bus_env.sh suite, with a lib-under-test argument for RED proofs](test_user_bus_env.md)
- [tests/test_visibility.py — routing and visibility rule tests](test_visibility.md)
- [tests/test_wiring_audit_us4.py — the wiring-gap report tests](test_wiring_audit_us4.md)
- [tests_support.py — the shared test doubles and fixtures](tests_support.md)
- [tests_support_inbound.py — the inbound (comments/assignees) test double](tests_support_inbound.md)
- [third_party_prune.sh](third_party_prune.md)
- [render/title.sh](title.md)
- [tmp_run_dir.sh](tmp_run_dir.md)
- [toon_payload.py](toon_payload.md)
- [tower_detector.sh](tower_detector.md)
- [transcript_ingest.py](transcript_ingest.md)
- [update_readme_badges.sh](update_readme_badges.md)
- [user_bus_env.sh](user_bus_env.md)
- [validate_export_html.py](validate_export_html.md)
- [verdict_cache.py](verdict_cache.md)
- [verify_constitution_latest.sh](verify_constitution_latest.md)
- [verify_upstream_parity.sh](verify_upstream_parity.md)
- [visibility.py](visibility.md)
- [wizard_ui.sh — the canonical logging + banner convention, and the block sync_wizard_ui_block.sh copies from](wizard_ui.md)

## Transport chaos tests

- [test_transport_chaos](test_transport_chaos.md)
- [test_transport_chaos mutation](test_transport_chaos_mutation.md)

## Transport and encoding

- [capability_matrix](capability_matrix.md)
- [h3_probe](h3_probe.md)
- [lib_encoding](lib_encoding.md)
- [py_encoding](py_encoding.md)

## Setup/update wizard (CON-651)

- [cm_wizard_ui_block_consistent](cm_wizard_ui_block_consistent.md)
- [gen_logo_ascii](gen_logo_ascii.md)
- [sync_wizard_ui_block](sync_wizard_ui_block.md)
- [wizard_ui](wizard_ui.md)
- [cm_wizard_ui_block_consistent_mutation_test](cm_wizard_ui_block_consistent_mutation_test.md)
## CodeGraph MCP registration (CON-652/CON-654)
- [agent_ext_mcp_config](agent_ext_mcp_config.md)
- [codegraph_mcp_serve](codegraph_mcp_serve.md)
- [cm_codegraph_single_writer](cm_codegraph_single_writer.md)
- [repoint_mcp_registrations](repoint_mcp_registrations.md)
- [cm_codegraph_single_writer_mutation_test](cm_codegraph_single_writer_mutation_test.md)
- [scope_enumerate](scope_enumerate.md)
- [test_mcp_serve_readonly_argv](test_mcp_serve_readonly_argv.md)
## Gates — anchor-block propagation family (§11.4.227(B))
One guide per `cm_covenant_114_<N>_propagation.sh` wrapper: 110 generated thin
wrappers, each carrying only its own gate name and delegating to
`lib/covenant_propagation_engine.sh`. Read
[covenant_propagation_suite](covenant_propagation_suite.md) first for the family
contract, and [lib/covenant_propagation_engine](lib_covenant_propagation_engine.md)
for the one real check. The wrappers are generated by
[covenant_propagation_wrappers_generate](covenant_propagation_wrappers_generate.md);
edit the engine or the data pack, never a wrapper.
| Guide | What it does |
| --- | --- |
| [cm_covenant_114_162_propagation](cm_covenant_114_162_propagation.md) | Asserts that anchor **§11.4.162** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_176_propagation](cm_covenant_114_176_propagation.md) | Asserts that anchor **§11.4.176** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_187_propagation](cm_covenant_114_187_propagation.md) | Asserts that anchor **§11.4.187** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_190_propagation](cm_covenant_114_190_propagation.md) | Asserts that anchor **§11.4.190** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_191_propagation](cm_covenant_114_191_propagation.md) | Asserts that anchor **§11.4.191** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_192_propagation](cm_covenant_114_192_propagation.md) | Asserts that anchor **§11.4.192** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_193_propagation](cm_covenant_114_193_propagation.md) | Asserts that anchor **§11.4.193** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_195_propagation](cm_covenant_114_195_propagation.md) | Asserts that anchor **§11.4.195** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_196_propagation](cm_covenant_114_196_propagation.md) | Asserts that anchor **§11.4.196** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_197_propagation](cm_covenant_114_197_propagation.md) | Asserts that anchor **§11.4.197** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_198_propagation](cm_covenant_114_198_propagation.md) | Asserts that anchor **§11.4.198** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_199_propagation](cm_covenant_114_199_propagation.md) | Asserts that anchor **§11.4.199** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_200_propagation](cm_covenant_114_200_propagation.md) | Asserts that anchor **§11.4.200** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_201_propagation](cm_covenant_114_201_propagation.md) | Asserts that anchor **§11.4.201** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_202_propagation](cm_covenant_114_202_propagation.md) | Asserts that anchor **§11.4.202** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_207_propagation](cm_covenant_114_207_propagation.md) | Asserts that anchor **§11.4.207** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_208_propagation](cm_covenant_114_208_propagation.md) | Asserts that anchor **§11.4.208** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_209_propagation](cm_covenant_114_209_propagation.md) | Asserts that anchor **§11.4.209** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_210_propagation](cm_covenant_114_210_propagation.md) | Asserts that anchor **§11.4.210** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_211_propagation](cm_covenant_114_211_propagation.md) | Asserts that anchor **§11.4.211** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_212_propagation](cm_covenant_114_212_propagation.md) | Asserts that anchor **§11.4.212** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_213_propagation](cm_covenant_114_213_propagation.md) | Asserts that anchor **§11.4.213** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_214_propagation](cm_covenant_114_214_propagation.md) | Asserts that anchor **§11.4.214** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_215_propagation](cm_covenant_114_215_propagation.md) | Asserts that anchor **§11.4.215** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_216_propagation](cm_covenant_114_216_propagation.md) | Asserts that anchor **§11.4.216** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_217_propagation](cm_covenant_114_217_propagation.md) | Asserts that anchor **§11.4.217** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_218_propagation](cm_covenant_114_218_propagation.md) | Asserts that anchor **§11.4.218** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_219_propagation](cm_covenant_114_219_propagation.md) | Asserts that anchor **§11.4.219** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_220_propagation](cm_covenant_114_220_propagation.md) | Asserts that anchor **§11.4.220** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_221_propagation](cm_covenant_114_221_propagation.md) | Asserts that anchor **§11.4.221** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_222_propagation](cm_covenant_114_222_propagation.md) | Asserts that anchor **§11.4.222** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_223_propagation](cm_covenant_114_223_propagation.md) | Asserts that anchor **§11.4.223** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_224_propagation](cm_covenant_114_224_propagation.md) | Asserts that anchor **§11.4.224** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_225_propagation](cm_covenant_114_225_propagation.md) | Asserts that anchor **§11.4.225** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_226_propagation](cm_covenant_114_226_propagation.md) | Asserts that anchor **§11.4.226** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_227_propagation](cm_covenant_114_227_propagation.md) | Asserts that anchor **§11.4.227** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_228_propagation](cm_covenant_114_228_propagation.md) | Asserts that anchor **§11.4.228** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_229_propagation](cm_covenant_114_229_propagation.md) | Asserts that anchor **§11.4.229** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_230_propagation](cm_covenant_114_230_propagation.md) | Asserts that anchor **§11.4.230** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_231_propagation](cm_covenant_114_231_propagation.md) | Asserts that anchor **§11.4.231** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_232_propagation](cm_covenant_114_232_propagation.md) | Asserts that anchor **§11.4.232** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_233_propagation](cm_covenant_114_233_propagation.md) | Asserts that anchor **§11.4.233** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_234_propagation](cm_covenant_114_234_propagation.md) | Asserts that anchor **§11.4.234** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_235_propagation](cm_covenant_114_235_propagation.md) | Asserts that anchor **§11.4.235** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_236_propagation](cm_covenant_114_236_propagation.md) | Asserts that anchor **§11.4.236** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_237_propagation](cm_covenant_114_237_propagation.md) | Asserts that anchor **§11.4.237** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_238_propagation](cm_covenant_114_238_propagation.md) | Asserts that anchor **§11.4.238** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_239_propagation](cm_covenant_114_239_propagation.md) | Asserts that anchor **§11.4.239** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_240_propagation](cm_covenant_114_240_propagation.md) | Asserts that anchor **§11.4.240** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_241_propagation](cm_covenant_114_241_propagation.md) | Asserts that anchor **§11.4.241** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_242_propagation](cm_covenant_114_242_propagation.md) | Asserts that anchor **§11.4.242** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_243_propagation](cm_covenant_114_243_propagation.md) | Asserts that anchor **§11.4.243** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_244_propagation](cm_covenant_114_244_propagation.md) | Asserts that anchor **§11.4.244** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_245_propagation](cm_covenant_114_245_propagation.md) | Asserts that anchor **§11.4.245** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_246_propagation](cm_covenant_114_246_propagation.md) | Asserts that anchor **§11.4.246** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_247_propagation](cm_covenant_114_247_propagation.md) | Asserts that anchor **§11.4.247** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_248_propagation](cm_covenant_114_248_propagation.md) | Asserts that anchor **§11.4.248** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_249_propagation](cm_covenant_114_249_propagation.md) | Asserts that anchor **§11.4.249** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_250_propagation](cm_covenant_114_250_propagation.md) | Asserts that anchor **§11.4.250** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_251_propagation](cm_covenant_114_251_propagation.md) | Asserts that anchor **§11.4.251** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_252_propagation](cm_covenant_114_252_propagation.md) | Asserts that anchor **§11.4.252** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_253_propagation](cm_covenant_114_253_propagation.md) | Asserts that anchor **§11.4.253** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_254_propagation](cm_covenant_114_254_propagation.md) | Asserts that anchor **§11.4.254** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_255_propagation](cm_covenant_114_255_propagation.md) | Asserts that anchor **§11.4.255** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_256_propagation](cm_covenant_114_256_propagation.md) | Asserts that anchor **§11.4.256** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_257_propagation](cm_covenant_114_257_propagation.md) | Asserts that anchor **§11.4.257** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_258_propagation](cm_covenant_114_258_propagation.md) | Asserts that anchor **§11.4.258** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_259_propagation](cm_covenant_114_259_propagation.md) | Asserts that anchor **§11.4.259** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_260_propagation](cm_covenant_114_260_propagation.md) | Asserts that anchor **§11.4.260** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_261_propagation](cm_covenant_114_261_propagation.md) | Asserts that anchor **§11.4.261** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_262_propagation](cm_covenant_114_262_propagation.md) | Asserts that anchor **§11.4.262** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_263_propagation](cm_covenant_114_263_propagation.md) | Asserts that anchor **§11.4.263** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_264_propagation](cm_covenant_114_264_propagation.md) | Asserts that anchor **§11.4.264** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_265_propagation](cm_covenant_114_265_propagation.md) | Asserts that anchor **§11.4.265** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_266_propagation](cm_covenant_114_266_propagation.md) | Asserts that anchor **§11.4.266** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_267_propagation](cm_covenant_114_267_propagation.md) | Asserts that anchor **§11.4.267** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_268_propagation](cm_covenant_114_268_propagation.md) | Asserts that anchor **§11.4.268** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_269_propagation](cm_covenant_114_269_propagation.md) | Asserts that anchor **§11.4.269** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_270_propagation](cm_covenant_114_270_propagation.md) | Asserts that anchor **§11.4.270** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_271_propagation](cm_covenant_114_271_propagation.md) | Asserts that anchor **§11.4.271** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_272_propagation](cm_covenant_114_272_propagation.md) | Asserts that anchor **§11.4.272** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_273_propagation](cm_covenant_114_273_propagation.md) | Asserts that anchor **§11.4.273** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_274_propagation](cm_covenant_114_274_propagation.md) | Asserts that anchor **§11.4.274** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_275_propagation](cm_covenant_114_275_propagation.md) | Asserts that anchor **§11.4.275** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_276_propagation](cm_covenant_114_276_propagation.md) | Asserts that anchor **§11.4.276** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_277_propagation](cm_covenant_114_277_propagation.md) | Asserts that anchor **§11.4.277** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_278_propagation](cm_covenant_114_278_propagation.md) | Asserts that anchor **§11.4.278** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_279_propagation](cm_covenant_114_279_propagation.md) | Asserts that anchor **§11.4.279** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_27_propagation](cm_covenant_114_27_propagation.md) | Asserts that anchor **§11.4.27** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_280_propagation](cm_covenant_114_280_propagation.md) | Asserts that anchor **§11.4.280** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_281_propagation](cm_covenant_114_281_propagation.md) | Asserts that anchor **§11.4.281** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_282_propagation](cm_covenant_114_282_propagation.md) | Asserts that anchor **§11.4.282** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_283_propagation](cm_covenant_114_283_propagation.md) | Asserts that anchor **§11.4.283** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_284_propagation](cm_covenant_114_284_propagation.md) | Asserts that anchor **§11.4.284** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_285_propagation](cm_covenant_114_285_propagation.md) | Asserts that anchor **§11.4.285** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_286_propagation](cm_covenant_114_286_propagation.md) | Asserts that anchor **§11.4.286** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_287_propagation](cm_covenant_114_287_propagation.md) | Asserts that anchor **§11.4.287** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_288_propagation](cm_covenant_114_288_propagation.md) | Asserts that anchor **§11.4.288** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_289_propagation](cm_covenant_114_289_propagation.md) | Asserts that anchor **§11.4.289** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_290_propagation](cm_covenant_114_290_propagation.md) | Asserts that anchor **§11.4.290** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_291_propagation](cm_covenant_114_291_propagation.md) | Asserts that anchor **§11.4.291** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_292_propagation](cm_covenant_114_292_propagation.md) | Asserts that anchor **§11.4.292** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_293_propagation](cm_covenant_114_293_propagation.md) | Asserts that anchor **§11.4.293** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_294_propagation](cm_covenant_114_294_propagation.md) | Asserts that anchor **§11.4.294** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_295_propagation](cm_covenant_114_295_propagation.md) | Asserts that anchor **§11.4.295** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_296_propagation](cm_covenant_114_296_propagation.md) | Asserts that anchor **§11.4.296** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_297_propagation](cm_covenant_114_297_propagation.md) | Asserts that anchor **§11.4.297** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_298_propagation](cm_covenant_114_298_propagation.md) | Asserts that anchor **§11.4.298** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_299_propagation](cm_covenant_114_299_propagation.md) | Asserts that anchor **§11.4.299** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
| [cm_covenant_114_300_propagation](cm_covenant_114_300_propagation.md) | Asserts that anchor **§11.4.300** reaches every owned governance carrier as a real BLOCK, exactly once, byte-identical everywhere. |
## Gates — load-bearing single-invariant checks and gate-family libraries
The gates whose exit contracts, control needles and mutation pairs are not
interchangeable with the rest of the directory. Each guide states that gate's own
`0/1/2` (and any deviating code) explicitly, because several in this directory do
NOT follow the `4 = SKIP` convention.
| [cm_subsystem_shortcuts](cm_subsystem_shortcuts.md) | Asserts five invariants over the §11.4.140 action-prefix sub-system tier (the grammar that lets `HELIXQA :: run the bank` or `/CONTAINERS rebuild the pod` resolve to a *sub-system*, not just an *action*): 1. |
| [cm_sync_upstreams_ff_only](cm_sync_upstreams_ff_only.md) | A static-plus-oracle gate over `scripts/sync/sync_all_upstreams.py`. |
| [cm_test_mock_pid_explicit_int](cm_test_mock_pid_explicit_int.md) | Walks test source for `Mock()` / `MagicMock()` / `AsyncMock()` instantiations whose `.pid` is read somewhere in the same file, and FAILs when that `.pid` was never explicitly set to an **integer literal** — neither as a constructor kwarg (`Mock(pid=1234)`) nor as a later assignment (`mock.pid = 1234`). |
| [cm_track_branch_label](cm_track_branch_label.md) | Asserts four invariants over the shipped §11.4.182 PreToolUse guard hook and its reference labeler: 1. |
| [cm_unchallenged_capability_blocks_release](cm_unchallenged_capability_blocks_release.md) | Walks every row of the §11.4.266 claim-vs-reality ledger and requires, for the row's CHALLENGE cell, a verdict record at the **candidate artifact fingerprint** whose value is `PASS`. |
| [cm_user_manual_per_component](cm_user_manual_per_component.md) | Reads a consumer-owned manual manifest and asserts, for every declared component, that its user-manual file genuinely exists, is non-empty, and is not explicitly marked incomplete. |
| [covenant_propagation_default_root_test](covenant_propagation_default_root_test.md) | Guards a specific fixed defect (v72.1 review follow-up F5): the propagation engine's **default root** must resolve to the repository root — or to the consumer root when the hub is a vendored `constitution` submodule — and never to the caller-cwd-relative `..`. |
| [covenant_propagation_suite](covenant_propagation_suite.md) | Runs every gate in the propagation family — either the gates themselves or their paired §1.1 mutation tests — and reduces them to a single verdict. |
| [covenant_propagation_suite_default_root_test](covenant_propagation_suite_default_root_test.md) | The suite-level sibling of `covenant_propagation_default_root_test.sh`. |
| [covenant_propagation_superspec_exclusion_test](covenant_propagation_superspec_exclusion_test.md) | A §11.4.307-class topology test for the propagation family. |
| [covenant_propagation_superspec_exclusion_topology_test](covenant_propagation_superspec_exclusion_topology_test.md) | The topology contract for `covenant_propagation_superspec_exclusion_test.sh`. |
| [covenant_propagation_third_party_hub_exclusion_test](covenant_propagation_third_party_hub_exclusion_test.md) | Asserts that the two third-party reference checkouts in this hub — the pinned OpenDesign checkout (`submodules/open_design`, nexu-io/open-design, §11.4.162) and `submodules/verification` (ArcBlock/agent-skills) — are excluded from the propagation family, because their `AGENTS.md` / `CLAUDE.md` files are **upstream-authored**, not ours. |
| [covenant_propagation_wrappers_generate](covenant_propagation_wrappers_generate.md) | Writes (or, with `--check`, verifies) every `cm_covenant_114_<N>_propagation.sh` wrapper and its paired `*_mutation_test.sh` from the data pack `covenant_propagation_anchors.tsv`. |
| [gate_constitution_generate_no_drift](gate_constitution_generate_no_drift.md) | A 13-line delegating shim. |
| [gate_ledger](gate_ledger.md) | Measures whether every `CM-*` gate token *named* in the governance corpus is either IMPLEMENTED or DEFERRED under a tracked item, and ratchets the unimplemented count downwards. |
| [lib_badge_row](lib_badge_row.md) | A library, not a gate. |
| [lib_claim_ledger](lib_claim_ledger.md) | A library, not a gate. |
| [lib_control_needle](lib_control_needle.md) | The E4 control-result evaluator: judges whether a RECORDED needle certification actually certifies the zero it is attached to, returning SIGHTED or BLIND. |
| [lib_covenant_propagation_engine](lib_covenant_propagation_engine.md) | The single §11.4.227(B) anchor-block-integrity check behind all 110 `CM-COVENANT-114-<N>-PROPAGATION` wrappers: block-starts (never bare literals) exactly once per carrier, full-block sha256 lockstep across carriers. |
| [compact_excerpts](compact_excerpts.md) | A library (awk), not a gate: splits a canonical anchor block into whole sentences and rebuilds or checks the compact carrier line from the excerpt selection rows; used by the propagation engine's excerpt step. |
| [print_compact_excerpts](print_compact_excerpts.md) | Prints the compact carrier line of an excerpt-form anchor, rebuilt from the canonical block and its selection rows with the engine's own program, so a carrier edit is generated, never hand-typed. |
| [require_independent_digests](require_independent_digests.md) | Release-seam library: runs every digest-locked propagation gate with `CPE_REQUIRE_INDEPENDENT_DIGESTS=1`, so a release refuses while any locked digest is only `producer:`-recorded. |
| [upstream_fork_transitions_check](upstream_fork_transitions_check.md) | Builds the §11.4.305 fork-register state machine from a rule table whose every row quotes the canonical text, and checks reachability, exits and the all-terminal / expiry paths; exit 0 pass, 1 fail, 2 BLIND. |
| [cm_wizard_ui_block_consistent](cm_wizard_ui_block_consistent.md) | Pre-build gate refusing a tree in which `scripts/setup.sh`'s inline copy of the ASCII banner block drifts from the canonical convention. |
| [gen_logo_ascii](gen_logo_ascii.md) | Build-time generator that turns the project's transparent logo into the ASCII art the banners embed. |
| [sync_wizard_ui_block.sh](sync_wizard_ui_block.sh.md) | Keeps the embedded convention honest: `scripts/setup.sh` is piped straight from curl, so its banner block is synced, never hand-edited. |
| [wizard_ui](wizard_ui.md) | The one logging + banner convention shared by `scripts/setup.sh`, `scripts/update.sh` and the other wizards. |
| [lib_doc_manifest](lib_doc_manifest.md) | A library, not a gate. |
| [scanner_gate_false_positive_repairs_test](scanner_gate_false_positive_repairs_test.md) | A cross-gate behaviour suite (622 lines) that exercises a set of scanner-class gates against crafted trees and requires both directions to hold: - **golden-bad** — a planted defect must still produce a FAIL; - **golden-good** — a clean tree must still PASS (no false-positive refusal); - **determinism x3** — three runs over the same tree produce identical output; - **read-only** — the scanned tree is byte-identical after six runs. |
| [suite_verdict_set_check](suite_verdict_set_check.md) | Given a suite's captured stdout and its exit code, asserts that the suite's reporting channel agrees with its exit status. |
| [test_289_clause_d_not_overbroad](test_289_clause_d_not_overbroad.md) | A two-sided guard on §11.4.289 clause (D) (a live-labelled result must carry machine fields proving a real target). |
| [test_adoption_sweep_fresh](test_adoption_sweep_fresh.md) | Proves the adoption gate produces its own fresh wiring-sweep result (no tracked copy) and refuses a stale, forged or fingerprint-less one. |
| [test_wiring_sweep_precondition](test_wiring_sweep_precondition.md) | A behaviour test (not a static check) for the *wiring-sweep precondition* predicate. |

## Context-efficiency measurement (WP0)

The deterministic harness of the context-efficiency plan: exact API usage accounting, the static per-turn footprint of
the carriers (with a stated token estimate), the frozen probe corpus and the BEFORE/AFTER comparer.

| Guide | Summary |
| --- | --- |
| [session_usage](session_usage.md) | The measurement harness: `usage`, `footprint`, `corpus` and `compare` subcommands; token counts of files are an estimate (bytes/4), usage counts are exact API fields. |
| [test_session_usage](test_session_usage.md) | The suite for `session_usage.py`, written before the tool; 114 cases. |
| [test_session_usage_mutation](test_session_usage_mutation.md) | Paired mutants of `session_usage.py`; each must make the suite fail. |
| [live_ab](live_ab.md) | The WP8 live A/B harness: `plan` (246 runs, cap 260 enforced in code), `run` (dry-run unless `--live`, subscription alias only) and `report` (provider usage only; static-proof label). |
| [test_live_ab](test_live_ab.md) | The suite of the WP8 harness (gate-logic unit tests; no live run). |
| [live_ab_cases](live_ab_cases.md) | The Python cases run by `test_live_ab`. |
| [live_ab_signal_driver](live_ab_signal_driver.md) | Fixture child of the signal cases of `test_live_ab` (SIGINT, SIGTERM, SIGHUP, SIGKILL). |
| [test_live_ab_mutation](test_live_ab_mutation.md) | Paired mutants of `live_ab.py`; each must make the suite fail. |
| [cm_live_ab_harness](cm_live_ab_harness.md) | Gate `CM-LIVE-AB-HARNESS-GUARDED`: the harness guard values hold. |
| [cm_live_ab_harness_mutation_test](cm_live_ab_harness_mutation_test.md) | Paired §1.1 test of the gate. |
| [operator_trims](operator_trims.md) | WP11 operator-configuration trims: `plan` (read-only measurement), `apply` (verified timestamped backup, then guarded write) and `undo` for the user-scope `CLAUDE.md` anchor list and plugin enablement; hook texts are reported only. |
| [operator_trims_py](operator_trims_py.md) | The engine behind `operator_trims.sh`. |
| [pr_metrics](pr_metrics.md) | WP-S0: records PR measurement events to an append-only journal outside the tree, reports merged-PR metrics, compares with the frozen speed baseline; `UNKNOWN` for missing data. |
| [test_pr_metrics](test_pr_metrics.md) | The golden, negative-control and real-history suite for `pr_metrics.py`. |
| [test_pr_metrics_mutation](test_pr_metrics_mutation.md) | Ten paired mutants of `pr_metrics.py`; each must fail the suite. |
| [test_operator_trims](test_operator_trims.md) | The suite for `operator_trims.sh`, written before the tool; fixture HOMEs only. |
| [test_operator_trims_mutation](test_operator_trims_mutation.md) | Paired mutants of `operator_trims.py`; each must make the suite fail. |

## Context-efficiency delivery layers (WP1, WP2)

Generated L0 core, L1 index and L2 cards of the context-efficiency plan, the gates that keep them reproducible and inside their byte budgets.

| Guide | Summary |
| --- | --- |
| [build_layers](build_layers.md) | Generates `progressive/index.md`, `progressive/cards.json` and the derived limits from `Constitution.md`; `--write` and `--check`. |
| [test_build_layers](test_build_layers.md) | The suite for `build_layers.py`, written before the tool; 73 checks. |
| [test_build_layers_mutation](test_build_layers_mutation.md) | Paired mutants of `build_layers.py`; each must make the suite fail. |
| [cm_context_layers](cm_context_layers.md) | Gate `CM-CONTEXT-LAYERS-GENERATED`: the tracked layers equal the generated ones. |
| [cm_context_layers_mutation_test](cm_context_layers_mutation_test.md) | Paired §1.1 test of the gate. |
| [cm_decision_layer_rule_delivered](cm_decision_layer_rule_delivered.md) | Gate `CM-DECISION-LAYER-RULE-DELIVERED`: the always-loaded core and the router deliver the decision-layer (Jev) rule. |
| [cm_decision_layer_rule_delivered_mutation_test](cm_decision_layer_rule_delivered_mutation_test.md) | Paired §1.1 test of the gate. |
| [test_core_layer](test_core_layer.md) | The suite for the generated L0 core (WP2), written before the generator code; 43 checks. |
| [test_core_layer_mutation](test_core_layer_mutation.md) | Paired mutation test for the core part of the layer builder; 15 mutants. |
| [footprint](footprint.md) | Measures bytes and a bytes/4 token proxy per layer and carrier form, writes the JSON, judges the budgets. |
| [cm_context_footprint_budget](cm_context_footprint_budget.md) | Gate `CM-CONTEXT-FOOTPRINT-BUDGET`: L0 and core-form budgets, core anchors present, no stale layer; BLIND never passes. |
| [cm_context_footprint_budget_mutation_test](cm_context_footprint_budget_mutation_test.md) | Paired §1.1 test of the footprint gate, with 15 engine and wrapper mutants. |

## Context-efficiency router (WP3)

Deterministic task-aware router, shadow mode only, with an allow-list command analyser, its golden fixtures, gate and paired tests.

| Guide | Summary |
| --- | --- |
| [router](router.md) | Task-aware router of the context-efficiency plan (WP3); shadow mode only; a Bash command is quiet only when the allow-list proves it. |
| [shell_allow](shell_allow.md) | Strict allow-list parser for Bash commands; safe only when fully parsed and every command is allow-listed. |
| [shell_allow_cases](shell_allow_cases.md) | Safe and unknown cases of the allow-list module and the router-level silence checks. |
| [shell_allow_fuzz](shell_allow_fuzz.md) | Fuzz of the allow-list module against real bash: a safe verdict must run only listed words and write nothing. |
| [shell_allow_realprog](shell_allow_realprog.md) | Runs the real programs over the allow-list option tables in a throw-away repository and compares directory, network and clock effects. |
| [carrier_generate_round2_probe](carrier_generate_round2_probe.md) | WP5b structural fix, round 2: probe of the carrier generator (tests/context/carrier_generate_round2_probe.py). |
| [router_fuzz](router_fuzz.md) | Fuzz of the router against real bash: no executed risky case may be silent. |
| [router_golden](router_golden.md) | Golden runner and recall measurement for the router. |
| [router_unseen](router_unseen.md) | Non-gating measured recall on the 56 unseen reviewer prompts. |
| [test_router](test_router.md) | Suite for the router and the allow-list module. |
| [test_shell_allow_mutation](test_shell_allow_mutation.md) | Paired mutants of `shell_allow.py`; each must make the suite fail. |
| [test_governance_subset_bounded](test_governance_subset_bounded.md) | Suite for the bounded fallback of `governance_subset.py`. |
| [cm_context_router](cm_context_router.md) | Gate `CM-CONTEXT-ROUTER-SHADOW`. |
| [cm_context_router_mutation_test](cm_context_router_mutation_test.md) | Paired §1.1 test of the router gate. |

### Context delivery hook (WP4)

Delivery hook, ledger and blocking table of the context-efficiency plan; registered nowhere (WP10).

| Script | Purpose |
| --- | --- |
| [context_hook](context_hook.md) | Delivery hook (`.py`) and its crash-safe wrapper (`.sh`): rule cards once per agent key, fail-closed blocking of high-risk action classes. |
| [delivery_log](delivery_log.md) | Hash-chained per-session delivery ledger and the `report` CLI. |
| [context_declare](context_declare.md) | Declares a phase, class or rule ids for the next hook event. |
| [context_brief](context_brief.md) | Prints the rule-card block for a subagent brief. |
| [hook_cases](hook_cases.md) | Behaviour cases of the hook. |
| [test_context_hook](test_context_hook.md) | Shell entry of the hook suite. |
| [test_context_hook_mutation](test_context_hook_mutation.md) | 55 paired mutants of the hook, ledger, wrapper and tables. |
| [install_context_hooks](install_context_hooks.md) | WP10 installer (`.py`, `.sh`): prepare a checkout for the tracked `.claude/settings.json`, apply, undo, with a verified backup. |
| [cm_context_hooks_registered](cm_context_hooks_registered.md) | Gate `CM-CONTEXT-HOOKS-REGISTERED`. |
| [cm_context_hooks_registered_mutation_test](cm_context_hooks_registered_mutation_test.md) | Paired §1.1 test of the gate and the installer backup (7 mutants). |
| [test_install_context_hooks](test_install_context_hooks.md) | 41-case suite of the installer and the registered file. |
| [cm_context_delivery](cm_context_delivery.md) | Gate `CM-CONTEXT-DELIVERY`. |
| [cm_context_delivery_mutation_test](cm_context_delivery_mutation_test.md) | Paired §1.1 test of the gate. |

## Link hygiene

- [cm_tracked_symlink_not_absolute](cm_tracked_symlink_not_absolute.md)
- [cm_tracked_symlink_not_absolute_mutation_test](cm_tracked_symlink_not_absolute_mutation_test.md)
- [cm_covenant_114_167_propagation](cm_covenant_114_167_propagation.md)
- [cm_code_retrieval_policy](cm_code_retrieval_policy.md)
- [cm_code_retrieval_policy_mutation_test](cm_code_retrieval_policy_mutation_test.md)
- [lumen_mcp](lumen_mcp.md)
- [retrieval_bench](retrieval_bench.md)
- [test_lumen_mcp](test_lumen_mcp.md)
- [test_mcp_project_resolution](test_mcp_project_resolution.md)

## Gate paired-mutation proofs (§1.1)

Every `CM-*` gate carries a paired `*_mutation_test.sh` that plants the defect the gate exists
to catch and requires the gate to refuse it (§1.1). These guides record each pair's **exit-code
contract** first, because the single most expensive defect class in this repository was a suite
that read `PASS 0 / FAIL 5 / PENDING 56` as exit 0 "not blocked". Where a script's codes differ
from the prevailing `0` pass / `1` fail / `2` environment-or-BLIND convention, the guide says so
and the divergence is reported as a finding rather than documented as normal.

| Guide | What it proves |
| --- | --- |
| [cm_agent_stack_no_fail_open_mutation_test](cm_agent_stack_no_fail_open_mutation_test.md) | Restores four real agent-stack defects (blind detector, untimed hook emitter, missing `.mcp.json`, deleted analyzer) while leaving every greppable string in place. |
| [cm_agent_type_label_mutation_test](cm_agent_type_label_mutation_test.md) | The widest mutant set in the tree: generator idempotence, installer root safety, hook enforcement and hermeticity for `CM-AGENT-TYPE-LABEL`. |
| [cm_anchor_detects_tail_truncation_mutation_test](cm_anchor_detects_tail_truncation_mutation_test.md) | A tail-truncated chain must flip three named assertions to FAIL while the lagging-anchor negative control stays green. Exits `0`/`1`/`4`. |
| [cm_anchor_record_complete_mutation_test](cm_anchor_record_complete_mutation_test.md) | An unprobed anchor may not record itself mechanism-strong, and a count-less record must be refused. Exits `0`/`1`/`4`. |
| [cm_badge_closed_color_vocabulary_mutation_test](cm_badge_closed_color_vocabulary_mutation_test.md) | Six sub-cases over the closed badge-colour vocabulary, including the shields.io `brightgreen` decorative variant and a vacuous-PASS guard. |
| [cm_badge_machine_derived_source_mutation_test](cm_badge_machine_derived_source_mutation_test.md) | A provenance *heading* is not provenance: an emptied `Source:` must fail the badge-sourcing gate. |
| [cm_badge_self_validated_mutation_test](cm_badge_self_validated_mutation_test.md) | The badge computer must be executable, name all three fixture classes, and pass its own self-test — a failing self-test is refused. |
| [cm_bridge_layer_presence_mutation_test](cm_bridge_layer_presence_mutation_test.md) | A phase depending on a non-WIRED Bridge layer fails, while a correctly-wired phase in the same mutated file still passes. |
| [cm_chain_entry_union_rule_mutation_test](cm_chain_entry_union_rule_mutation_test.md) | Strips FR-027's read exclusion in `pkg/chain/union_rule.go` and requires `UNION-A3` and `UNION-A4` to flip while `A0` stays green. |
| [cm_chain_integrity_detects_alteration_mutation_test](cm_chain_integrity_detects_alteration_mutation_test.md) | Maps the un-walkable-chain branch to PASS and requires `CHAIN-A4` to flip while the sibling REFUSE branch `A5` stays green. |
| [cm_cli_agent_plugins_wired_mutation_test](cm_cli_agent_plugins_wired_mutation_test.md) | Four regressions of CLI-agent plugin wiring, each asserting the gate names the right invariant. |
| [cm_codegraph_mcp_health_mutation_test](cm_codegraph_mcp_health_mutation_test.md) | Builds a real stock-writer CodeGraph fixture index and asserts the four-code verdict taxonomy `0`/`1`/`2`/`3` (PASS / FAIL / BLIND / SKIP). |
| [cm_constitution_index_fresh_mutation_test](cm_constitution_index_fresh_mutation_test.md) | A checksum-fresh group file with edited content must still fail, and an absent `Constitution.md` must exit `2`, never `0`. |
| [cm_continuum_resume_engine_present_mutation_test](cm_continuum_resume_engine_present_mutation_test.md) | Four structural invariants of the §11.4.207 engine: presence, `go.mod` module line, `deps: []`, and zero project literals. |
| [cm_gate_env_reads_allowlisted_mutation_test](cm_gate_env_reads_allowlisted_mutation_test.md) | Mutates the gate *and* its census instrument: twelve gate mutants plus the needle checks that prove the scan can still see. |
| [cm_jev_detection_mutation_test](cm_jev_detection_mutation_test.md) | A fabricated `jev-detection.json` claiming reachable endpoints and submodule provenance must be refused by the probe replay. |
| [cm_agent_stack_no_fail_open_mutation_test](cm_agent_stack_no_fail_open_mutation_test.md) | Restores four real agent-stack defects while leaving every greppable string in place; exits 0/1 only, with no BLIND code. |
| [cm_agent_type_label_mutation_test](cm_agent_type_label_mutation_test.md) | The widest mutant set in the tree: generator idempotence, installer root safety, hook enforcement and hermeticity. |
| [cm_anchor_detects_tail_truncation_mutation_test](cm_anchor_detects_tail_truncation_mutation_test.md) | A tail-truncated chain flips three named assertions while the lagging-anchor negative control stays green. Exits 0/1/4. |
| [cm_anchor_record_complete_mutation_test](cm_anchor_record_complete_mutation_test.md) | An unprobed anchor may not record itself mechanism-strong, and a count-less record is refused. Exits 0/1/4. |
| [cm_badge_closed_color_vocabulary_mutation_test](cm_badge_closed_color_vocabulary_mutation_test.md) | Six sub-cases over the closed badge-colour vocabulary, including the shields.io brightgreen decorative variant. |
| [cm_badge_machine_derived_source_mutation_test](cm_badge_machine_derived_source_mutation_test.md) | A provenance heading is not provenance: an emptied Source: must fail the badge-sourcing gate. |
| [cm_badge_self_validated_mutation_test](cm_badge_self_validated_mutation_test.md) | The badge computer must be executable, name all three fixture classes, and pass its own self-test. |
| [cm_bridge_layer_presence_mutation_test](cm_bridge_layer_presence_mutation_test.md) | A phase depending on a non-WIRED Bridge layer fails, while a correctly-wired phase in the same mutated file passes. |
| [cm_chain_entry_union_rule_mutation_test](cm_chain_entry_union_rule_mutation_test.md) | Strips FR-027's read exclusion and requires UNION-A3 and UNION-A4 to flip while the structural check A0 stays green. |
| [cm_chain_integrity_detects_alteration_mutation_test](cm_chain_integrity_detects_alteration_mutation_test.md) | Maps the un-walkable-chain branch to PASS and requires CHAIN-A4 to flip while the sibling REFUSE branch stays green. |
| [cm_cli_agent_plugins_wired_mutation_test](cm_cli_agent_plugins_wired_mutation_test.md) | Four regressions of CLI-agent plugin wiring, each asserting the gate names the right invariant. |
| [cm_codegraph_mcp_health_mutation_test](cm_codegraph_mcp_health_mutation_test.md) | Builds a real stock-writer CodeGraph fixture index and asserts the four-code verdict taxonomy 0/1/2/3 (PASS/FAIL/BLIND/SKIP). |
| [cm_constitution_index_fresh_mutation_test](cm_constitution_index_fresh_mutation_test.md) | A checksum-fresh group file with edited content must still fail, and an absent Constitution.md must exit 2, never 0. |
| [cm_continuum_resume_engine_present_mutation_test](cm_continuum_resume_engine_present_mutation_test.md) | Four structural invariants of the §11.4.207 engine: presence, go.mod module line, deps: [], zero project literals. |
| [cm_control_needle_required_mutation_test](cm_control_needle_required_mutation_test.md) | Removes the needle-hits comparison from the evaluator and requires CNR-A3 to flip while the false-refusal guard CNR-A1 stays green. |
| [cm_covenant_12_9_propagation_mutation_test](cm_covenant_12_9_propagation_mutation_test.md) | Written from a real adversarial review: two false PASSes and one false refusal of the previous §12.9 gate, each pinned by its own case. |
| [cm_dangerous_combination_fail_closed_mutation_test](cm_dangerous_combination_fail_closed_mutation_test.md) | Pins five measured blind spots of the fail-open detector, including the docstring carrier false positive, in both AST and text-fallback modes. |
| [cm_decisions_override_valid_mutation_test](cm_decisions_override_valid_mutation_test.md) | Baseline outcomes 0/1/1/3/1 then one broken wizard rule per mutant; the gate's SKIP is 3, not 2. |
| [cm_decisions_wizard_safety_mutation_test](cm_decisions_wizard_safety_mutation_test.md) | Baseline first, then one added unsafe behaviour per mutant copy of the real decisions wizard. |
| [cm_dependency_adoption_admitted_mutation_test](cm_dependency_adoption_admitted_mutation_test.md) | Removes the FR-021 sweep precondition so a missing sweep result reads as "no findings"; three surgical guards must stay green. |
| [cm_dependency_register_verdicts_mutation_test](cm_dependency_register_verdicts_mutation_test.md) | Collapses the description axis so a name match alone resolves VERIFIED, re-introducing the measured A-001 name-collision failure. |
| [cm_diagram_embedded_not_orphan_mutation_test](cm_diagram_embedded_not_orphan_mutation_test.md) | Six cases proving a one-hop-up reachability break still fails, not only a broken final link. |
| [cm_architecture_diagram_present_accurate_mutation_test](cm_architecture_diagram_present_accurate_mutation_test.md) | Six cases: the declared element removed from the diagram, a stub with no edges, an element kept in the inventory but drawn nowhere, the verification field removed, and an empty inventory going BLIND. |
| [cm_dataflow_diagram_per_service_mutation_test](cm_dataflow_diagram_per_service_mutation_test.md) | Five cases, load-bearing one renaming a service out of the flow block while the name survives in prose. |
| [cm_statemachine_diagram_per_stateful_entity_mutation_test](cm_statemachine_diagram_per_stateful_entity_mutation_test.md) | Five cases including the whole-token state rule and the wrong-class opener that caught a real gate weakness. |
| [cm_sequence_diagram_per_critical_workflow_mutation_test](cm_sequence_diagram_per_critical_workflow_mutation_test.md) | Five cases: a declared participant renamed away, a message-less sketch, a wrong-class opener, an empty inventory. |
| [cm_docs_composite_sync_mutation_test](cm_docs_composite_sync_mutation_test.md) | Five mutations, an equal-mtime golden-FALSE, and S1: DOCS_EXPORT=0 must exit 2, because a disabled switch is not compliance. |
| [cm_escape_ratchet_mutation_test](cm_escape_ratchet_mutation_test.md) | The coverage-escape ratchet: violation classes must FAIL, and an unmeasured cycle must not lower the baseline. |
| [cm_every_finding_closed_or_tracked_mutation_test](cm_every_finding_closed_or_tracked_mutation_test.md) | Eleven cases including an absent-ledger vacuous PASS and a closed row whose evidence field is missing rather than empty. |
| [cm_evidence_analyzer_self_validated_mutation_test](cm_evidence_analyzer_self_validated_mutation_test.md) | Fourteen cases: an analyzer must name all three fixture classes and pass its own self-test, with two vacuous-PASS guards. |
| [cm_faq_from_real_questions_mutation_test](cm_faq_from_real_questions_mutation_test.md) | Seven cases including a Source: id that must be named in the FAIL, and a zero-component manifest that must pass vacuously. |
| [cm_feature_directive_mutation_test](cm_feature_directive_mutation_test.md) | Eight mutations covering presence, runtime expansion, decoupling, delegation to report_item.sh, queue durability and engine parseability. |
| [cm_gate_ledger_ratchet_mutation_test](cm_gate_ledger_ratchet_mutation_test.md) | Five primary cases plus the T7-T12 status-summary rotation block; proves gate-ledger debt and vanished names are both caught. |
| [cm_covenant_114_27_propagation_mutation_test](cm_covenant_114_27_propagation_mutation_test.md) | §11.4.27 — No-Fakes-Beyond-Unit-Tests + 100%-Test-Type-Coverage Mandate. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_162_propagation_mutation_test](cm_covenant_114_162_propagation_mutation_test.md) | §11.4.162 — OpenDesign UI design system mandate. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_167_propagation_mutation_test](cm_covenant_114_167_propagation_mutation_test.md) | §11.4.167 — Big-work-item feature work-stream lifecycle (own copy-on-write project copy + own branch/tags …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_176_propagation_mutation_test](cm_covenant_114_176_propagation_mutation_test.md) | §11.4.176 — Conflict-free multi-track work-division + exactly-once claim registry + capability-aware …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 1. |
| [cm_covenant_114_187_propagation_mutation_test](cm_covenant_114_187_propagation_mutation_test.md) | §11.4.187 — Automatic multi-track ruler orchestration. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_190_propagation_mutation_test](cm_covenant_114_190_propagation_mutation_test.md) | §11.4.190 — Website engineering-quality mandate: every project website MUST be fully responsive + …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_191_propagation_mutation_test](cm_covenant_114_191_propagation_mutation_test.md) | §11.4.191 — Work-to-track/branch binding enforcement: a logic-group's work can NEVER be committed OR …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_192_propagation_mutation_test](cm_covenant_114_192_propagation_mutation_test.md) | §11.4.192 — Continuous multi-track auto-backfill: a FREE track MUST be IMMEDIATELY re-assigned its …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_193_propagation_mutation_test](cm_covenant_114_193_propagation_mutation_test.md) | §11.4.193 — Anti-blind-typing mandate: every UI interaction MUST be "seen" and "understood" via …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_195_propagation_mutation_test](cm_covenant_114_195_propagation_mutation_test.md) | §11.4.195 — Branch-structure governance: taxonomy + merge-after-live-QA + flavor/product non-merge. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_196_propagation_mutation_test](cm_covenant_114_196_propagation_mutation_test.md) | §11.4.196 — Native-alias-first priority + per-alias real-signal limit/subscription tracking + …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_197_propagation_mutation_test](cm_covenant_114_197_propagation_mutation_test.md) | §11.4.197 — Research / kicked-off-work completion mandate: every research effort MUST be driven to full, …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_198_propagation_mutation_test](cm_covenant_114_198_propagation_mutation_test.md) | §11.4.198 — Default working mechanisms: multi-alias native-first orchestration AND heavy …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_199_propagation_mutation_test](cm_covenant_114_199_propagation_mutation_test.md) | §11.4.199 — Exact-reproduction-sequence mandate: when a working reproduction exists, the investigation …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_200_propagation_mutation_test](cm_covenant_114_200_propagation_mutation_test.md) | §11.4.200 — Non-targetable deploy/flash tooling MUST isolate exactly ONE eligible target and …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_201_propagation_mutation_test](cm_covenant_114_201_propagation_mutation_test.md) | §11.4.201 — Every guard/gate MUST assert the REAL condition: a false-positive refusal is a FAIL-bluff, a …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_202_propagation_mutation_test](cm_covenant_114_202_propagation_mutation_test.md) | §11.4.202 — Reporting directives: a report MUST auto-create a fully-populated, fully-synced workable item …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_207_propagation_mutation_test](cm_covenant_114_207_propagation_mutation_test.md) | §11.4.207 — Instant multi-stream resume engine: whole-fleet continuation state is a durable, …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_208_propagation_mutation_test](cm_covenant_114_208_propagation_mutation_test.md) | §11.4.208 — Operator-request-history document: every project maintains a project-local, always-in-sync …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_209_propagation_mutation_test](cm_covenant_114_209_propagation_mutation_test.md) | §11.4.209 — Code-review MUST run on the Opus model at xhigh effort as PRIMARY substrate, with a …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_210_propagation_mutation_test](cm_covenant_114_210_propagation_mutation_test.md) | §11.4.210 — Zero-loss request/prompt intake: every operator request MUST be mechanically captured, …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_211_propagation_mutation_test](cm_covenant_114_211_propagation_mutation_test.md) | §11.4.211 — Merge-conflict resolution during main→feature/product/flavor merges MUST run on the Opus model …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_212_propagation_mutation_test](cm_covenant_114_212_propagation_mutation_test.md) | §11.4.212 — Main README is the canonical starting-point / entry point for ALL project documentation — no …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_213_propagation_mutation_test](cm_covenant_114_213_propagation_mutation_test.md) | §11.4.213 — FEATURE research-scheduling directive: recognized via all §11.4.140 forms, SCHEDULES (never …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_214_propagation_mutation_test](cm_covenant_114_214_propagation_mutation_test.md) | §11.4.214 — Recurrence-links-not-mints: a defect that returns MUST reopen its existing item, never enter …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_215_propagation_mutation_test](cm_covenant_114_215_propagation_mutation_test.md) | §11.4.215 — A doc that BINDS work MUST live, tracked, in the repository where that work happens …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_216_propagation_mutation_test](cm_covenant_114_216_propagation_mutation_test.md) | §11.4.216 — Canonical machine-readable design-token source: one CSS custom-property file (`:root` + …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_217_propagation_mutation_test](cm_covenant_114_217_propagation_mutation_test.md) | §11.4.217 — OpenDesign brand contract: every UI-shipping product carries a 9-section DESIGN.md + …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_218_propagation_mutation_test](cm_covenant_114_218_propagation_mutation_test.md) | §11.4.218 — Living design-library catalogue: every component × state × theme rendered self-contained + a …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_219_propagation_mutation_test](cm_covenant_114_219_propagation_mutation_test.md) | §11.4.219 — Per-app screen catalogues: full-IA coverage per surface, per-platform chrome variants, honesty …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_220_propagation_mutation_test](cm_covenant_114_220_propagation_mutation_test.md) | §11.4.220 — Open-first design tooling: self-hosted open platforms are primary; proprietary tools are …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_221_propagation_mutation_test](cm_covenant_114_221_propagation_mutation_test.md) | §11.4.221 — Motion discipline: token-bound durations/easings + machine-readable manifest + reduced-motion …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_222_propagation_mutation_test](cm_covenant_114_222_propagation_mutation_test.md) | §11.4.222 — Design-completion export wave: a design is not done until token codegen, the honest-output …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_223_propagation_mutation_test](cm_covenant_114_223_propagation_mutation_test.md) | §11.4.223 — Provenance-marker discipline for design documentation + central open-item registry in the area …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_224_propagation_mutation_test](cm_covenant_114_224_propagation_mutation_test.md) | §11.4.224 — Test-first (TDD) for ALL work, not only fixes + a minimum code-coverage floor that is …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_225_propagation_mutation_test](cm_covenant_114_225_propagation_mutation_test.md) | §11.4.225 — Scheduler-quota burst-throttling telemetry + interactive-scope isolation from bursty fleets: …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_226_propagation_mutation_test](cm_covenant_114_226_propagation_mutation_test.md) | §11.4.226 — Evidence-class-at-closure + standing detection pressure: machinery presence does NOT predict …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_227_propagation_mutation_test](cm_covenant_114_227_propagation_mutation_test.md) | §11.4.227 — Governance-corpus self-custody: the rule corpus is bound by the same custody it imposes — …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_228_propagation_mutation_test](cm_covenant_114_228_propagation_mutation_test.md) | §11.4.228 — Cross-agent extension lifecycle mandate: per-platform compatibility declaration, source …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_229_propagation_mutation_test](cm_covenant_114_229_propagation_mutation_test.md) | §11.4.229 — Live in-session task/todo tracker MUST always be up to date and fully in sync with the real …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_230_propagation_mutation_test](cm_covenant_114_230_propagation_mutation_test.md) | §11.4.230 — Parallelized-pipeline methodology: build↔validate overlap + affected-stages-only re-run + …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_231_propagation_mutation_test](cm_covenant_114_231_propagation_mutation_test.md) | §11.4.231 — Nano-precision model-tier selection: lightest-capable-model-first with dynamic mid-task …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_232_propagation_mutation_test](cm_covenant_114_232_propagation_mutation_test.md) | §11.4.232 — Anti-mess long-op orchestration: every long-op is registered, single-owned-per-purpose, …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_233_propagation_mutation_test](cm_covenant_114_233_propagation_mutation_test.md) | §11.4.233 — Standing anti-mess control plane: a level-triggered, idempotent, invariant-catalogue …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_234_propagation_mutation_test](cm_covenant_114_234_propagation_mutation_test.md) | §11.4.234 — Dedicated hook-validation script: hook checks run as an explicit stage of a dedicated …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_235_propagation_mutation_test](cm_covenant_114_235_propagation_mutation_test.md) | §11.4.235 — Build-and-deploy the moment source fixes are proven-correct (test-side hardening is a parallel …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_236_propagation_mutation_test](cm_covenant_114_236_propagation_mutation_test.md) | §11.4.236 — QA-deploy-readiness gate: no manual-QA hand-off until the mandated validation produced a …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_237_propagation_mutation_test](cm_covenant_114_237_propagation_mutation_test.md) | §11.4.237 — Mandatory exhaustive context-and-spirit-aware translation review: every localized artifact …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_238_propagation_mutation_test](cm_covenant_114_238_propagation_mutation_test.md) | §11.4.238 — Automated QA must be the DISCOVERER: manual QA finds nothing new, and anything it finds is a …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_239_propagation_mutation_test](cm_covenant_114_239_propagation_mutation_test.md) | §11.4.239 — Critical-invariant work-class Definition of Done mandate — money/safety/availability/integrity …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_240_propagation_mutation_test](cm_covenant_114_240_propagation_mutation_test.md) | §11.4.240 — Producer ≠ Verifier scope separation: the actor that produces a change/artifact/verdict cannot …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_241_propagation_mutation_test](cm_covenant_114_241_propagation_mutation_test.md) | §11.4.241 — Illegal-state-unrepresentability preference: types before API-shape before lint before …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_242_propagation_mutation_test](cm_covenant_114_242_propagation_mutation_test.md) | §11.4.242 — Bisection-not-blame regression cause-finding + failure modes (research-derived, 2026-08-15). Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_243_propagation_mutation_test](cm_covenant_114_243_propagation_mutation_test.md) | §11.4.243 — Characterization / golden-master safety net for legacy code before behaviour-changing …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_244_propagation_mutation_test](cm_covenant_114_244_propagation_mutation_test.md) | §11.4.244 — Cross-boundary contract tests + can-i-deploy gate (research-derived, 2026-08-15). Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_245_propagation_mutation_test](cm_covenant_114_245_propagation_mutation_test.md) | §11.4.245 — Oracle-problem-first test authoring: identify the oracle BEFORE authoring the test …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_246_propagation_mutation_test](cm_covenant_114_246_propagation_mutation_test.md) | §11.4.246 — Reproducible + hermetic builds + supply-chain integrity at SLSA Build Level 2 (operator …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_247_propagation_mutation_test](cm_covenant_114_247_propagation_mutation_test.md) | §11.4.247 — Composite-output layer-move must move every layer (research-derived, 2026-08-15). Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_248_propagation_mutation_test](cm_covenant_114_248_propagation_mutation_test.md) | §11.4.248 — Flaky-test quarantine + protected-regression-spec gate via `[PROTECTED-SPEC: ATM-NNN]` tag + …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_249_propagation_mutation_test](cm_covenant_114_249_propagation_mutation_test.md) | §11.4.249 — Producer ≠ oracle ≠ gate ≠ verifier + flight recorder (research-derived, 2026-08-15). Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_250_propagation_mutation_test](cm_covenant_114_250_propagation_mutation_test.md) | §11.4.250 — Heuristic-tower signals a primitive defect: when N heuristic layers stack to compensate, the …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_251_propagation_mutation_test](cm_covenant_114_251_propagation_mutation_test.md) | §11.4.251 — Byte-identical-fork prohibition + role-as-data-pack (research-derived, 2026-08-15). Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_252_propagation_mutation_test](cm_covenant_114_252_propagation_mutation_test.md) | §11.4.252 — Fail-closed-on-dangerous-combination for mutating / credential surfaces (research-derived, …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_253_propagation_mutation_test](cm_covenant_114_253_propagation_mutation_test.md) | §11.4.253 — Idempotency under retry + DB-level durable uniqueness guard (research-derived, 2026-08-15). Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_254_propagation_mutation_test](cm_covenant_114_254_propagation_mutation_test.md) | §11.4.254 — Boot-time invariant assertion + capability matrix (research-derived, 2026-08-15). Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_255_propagation_mutation_test](cm_covenant_114_255_propagation_mutation_test.md) | §11.4.255 — Mandatory HelixTranslate canonical translation pipeline. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_256_propagation_mutation_test](cm_covenant_114_256_propagation_mutation_test.md) | §11.4.256 — Mandatory independent per-language translation review. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_257_propagation_mutation_test](cm_covenant_114_257_propagation_mutation_test.md) | §11.4.257 — Comprehensive user-manual + guide + FAQ coverage: every component / service / feature / …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_258_propagation_mutation_test](cm_covenant_114_258_propagation_mutation_test.md) | §11.4.258 — Architectural + data-flow + state-machine + sequence-diagram coverage: every project ships …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_259_propagation_mutation_test](cm_covenant_114_259_propagation_mutation_test.md) | §11.4.259 — README quality-status badge row: at the top of every project README, a comprehensive row of …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_260_propagation_mutation_test](cm_covenant_114_260_propagation_mutation_test.md) | §11.4.260 — Cutting-edge enterprise quality + production-deployment readiness: every work product is built …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_261_propagation_mutation_test](cm_covenant_114_261_propagation_mutation_test.md) | §11.4.261 — Zero-shortcomings / zero-gaps / zero-weak-spots / zero-danger-zones invariant with a …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_262_propagation_mutation_test](cm_covenant_114_262_propagation_mutation_test.md) | §11.4.262 — Machine-created evidence at every gate: every claim of "works" / "passes" / "verified" cites a …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_263_propagation_mutation_test](cm_covenant_114_263_propagation_mutation_test.md) | §11.4.263 — Process-group signal-safety mandate: NEVER signal pgid ≤ 1, NEVER trust a mock-derived …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_264_propagation_mutation_test](cm_covenant_114_264_propagation_mutation_test.md) | §11.4.264 — Build once, promote ONE immutable content-addressed artifact through every environment; never …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_265_propagation_mutation_test](cm_covenant_114_265_propagation_mutation_test.md) | §11.4.265 — Progressive delivery: traffic-shifted rollout gated by automated analysis on SLO. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_266_propagation_mutation_test](cm_covenant_114_266_propagation_mutation_test.md) | §11.4.266 — Claim-vs-reality ledger: every ADVERTISED capability is a row, typed from the closed …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_267_propagation_mutation_test](cm_covenant_114_267_propagation_mutation_test.md) | §11.4.267 — Shared attempt record + converge-on-evidence / escalate-on-stall: a failed approach is never …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_268_propagation_mutation_test](cm_covenant_114_268_propagation_mutation_test.md) | §11.4.268 — Tamper-evident evidence chain + periodic anchor record: deletion, reordering, and …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_269_propagation_mutation_test](cm_covenant_114_269_propagation_mutation_test.md) | §11.4.269 — Critic/consensus advisory-only ban AT THE EVIDENCE-ACCEPTANCE SEAM: an ungoverned …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_270_propagation_mutation_test](cm_covenant_114_270_propagation_mutation_test.md) | §11.4.270 — Dependency-existence-verdict register: every proposed dependency carries a closed-set …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_271_propagation_mutation_test](cm_covenant_114_271_propagation_mutation_test.md) | §11.4.271 — Waiver mechanism: the strict FORMALIZATION of allow-with-tracked-debt (unifying §11.4.234(D)'s …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_272_propagation_mutation_test](cm_covenant_114_272_propagation_mutation_test.md) | §11.4.272 — Dynamic, on-demand skill/extension activation: the active capability surface is the MINIMUM …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_273_propagation_mutation_test](cm_covenant_114_273_propagation_mutation_test.md) | §11.4.273 — Measuring-instrument verification: a census that INFORMS a decision must be control-needled …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_274_propagation_mutation_test](cm_covenant_114_274_propagation_mutation_test.md) | §11.4.274 — Mechanical work belongs in a script, not in an agent's context: extract it, test it, and …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_275_propagation_mutation_test](cm_covenant_114_275_propagation_mutation_test.md) | §11.4.275 — Semantic (Lumen) index + indexing-efficiency gate + universal agent/subagent accessibility: …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_276_propagation_mutation_test](cm_covenant_114_276_propagation_mutation_test.md) | §11.4.276 — Review-round budget: every independently-reviewed work item converges within a declared budget …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_277_propagation_mutation_test](cm_covenant_114_277_propagation_mutation_test.md) | §11.4.277 — llmctl model validation gate: every model run through llmctl (Vision included) by a project or …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_278_propagation_mutation_test](cm_covenant_114_278_propagation_mutation_test.md) | §11.4.278 — Mandatory HelixQA UI QA with Vision eyes: every project with a UI on ANY platform or OS passes …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_279_propagation_mutation_test](cm_covenant_114_279_propagation_mutation_test.md) | §11.4.279 — Decision-model detection-first mandate. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_280_propagation_mutation_test](cm_covenant_114_280_propagation_mutation_test.md) | §11.4.280 — Per-agent decision-layer installation mandate. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_281_propagation_mutation_test](cm_covenant_114_281_propagation_mutation_test.md) | §11.4.281 — Bootstrap wizard and post-update auto-trigger. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_282_propagation_mutation_test](cm_covenant_114_282_propagation_mutation_test.md) | §11.4.282 — Maximal decision-instance utilization. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_283_propagation_mutation_test](cm_covenant_114_283_propagation_mutation_test.md) | §11.4.283 — Decision-layer token-reduction proof. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_284_propagation_mutation_test](cm_covenant_114_284_propagation_mutation_test.md) | §11.4.284 — Decision layer as pre-ladder routing stage (amends §11.4.231). Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_285_propagation_mutation_test](cm_covenant_114_285_propagation_mutation_test.md) | §11.4.285 — Traditional-LLM auto-tuning of decision thresholds. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_286_propagation_mutation_test](cm_covenant_114_286_propagation_mutation_test.md) | §11.4.286 — Decision-layer dependency submodules. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_287_propagation_mutation_test](cm_covenant_114_287_propagation_mutation_test.md) | §11.4.287 — Destructive-path safeguard: no agent, script, hook, test or subagent may recursively delete, …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_288_propagation_mutation_test](cm_covenant_114_288_propagation_mutation_test.md) | §11.4.288 — All work on `main`, recursively: every current and future change in the project root and in …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_289_propagation_mutation_test](cm_covenant_114_289_propagation_mutation_test.md) | §11.4.289 — No stubs, mocks or fixture servers as evidence: all testing, validation and verification of …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_290_propagation_mutation_test](cm_covenant_114_290_propagation_mutation_test.md) | §11.4.290 — Optimistic done with parallel background verification: PROVISIONAL-DONE vs VERIFIED-DONE, …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_291_propagation_mutation_test](cm_covenant_114_291_propagation_mutation_test.md) | §11.4.291 — Capacity-aware decision-model placement: a local decision model runs only when the host's LIVE …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_292_propagation_mutation_test](cm_covenant_114_292_propagation_mutation_test.md) | §11.4.292 — Reproduce first: every issue being fixed is REPRODUCED LIVE before any cause hypothesis is …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_293_propagation_mutation_test](cm_covenant_114_293_propagation_mutation_test.md) | §11.4.293 — Scope discipline and image no-worse proof: all work serves the main Roadmap's workable items …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_294_propagation_mutation_test](cm_covenant_114_294_propagation_mutation_test.md) | §11.4.294 — Reproduction and investigation states are workable-item fields: every defect item carries a …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_295_propagation_mutation_test](cm_covenant_114_295_propagation_mutation_test.md) | §11.4.295 — Substitute app, same verdict: when a content API is geo-restricted the refusal is recorded as …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_296_propagation_mutation_test](cm_covenant_114_296_propagation_mutation_test.md) | §11.4.296 — GitHub Issues are a source of workable items: the issues assigned to a declared account are …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_297_propagation_mutation_test](cm_covenant_114_297_propagation_mutation_test.md) | §11.4.297 — Pull-request delivery: a project that declares it by a recorded operator decision delivers …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_298_propagation_mutation_test](cm_covenant_114_298_propagation_mutation_test.md) | §11.4.298 — Release gate per product: a deployable build is deployed or tagged only after a full, …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_299_propagation_mutation_test](cm_covenant_114_299_propagation_mutation_test.md) | §11.4.299 — Merged is not delivered until pushed: after every merge into `main`, in the project root and …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_covenant_114_300_propagation_mutation_test](cm_covenant_114_300_propagation_mutation_test.md) | §11.4.300 — Workable items are mirrored to the Issues of every declared upstream, recursively and always …. Shared block-integrity harness; measured 4 PRESENT / 2 SKIP / 0 MISSING, exit 0. |
| [cm_first_refusal_observed_mutation_test](cm_first_refusal_observed_mutation_test.md) | Proves FR-022's first-refusal mechanism refuses the `PENDING-FIRST-REFUSAL` sentinel by meaning, against a fixture where a real file of that name exists. Exits 0/1/2. |
| [cm_full_suite_manifest_complete_mutation_test](cm_full_suite_manifest_complete_mutation_test.md) | Over real throwaway git repositories: green control, six working-tree golden-FALSE cases, twelve committed RED mutations, and nineteen BLIND cases including the control-needle set N1-N7. |
| [cm_geo_substitute_anchor_wired_mutation_test](cm_geo_substitute_anchor_wired_mutation_test.md) | §11.4.295 wiring: every marker phrase, clause heading (A)..(G), flag, mirror, binding and a prefix-colliding decoy heading, each mutated one at a time. |
| [cm_git_hooks_installed_mutation_test](cm_git_hooks_installed_mutation_test.md) | Swaps the gate's two-derivation declared-hook set for the installer's own self-referential `HOOKS=` literal, reproducing the D-6 blindness. |
| [cm_github_issues_source_anchor_wired_mutation_test](cm_github_issues_source_anchor_wired_mutation_test.md) | §11.4.296 wiring with its own clause range (A)..(K); the same decoy, mirror and control-needle discipline as the family. |
| [cm_gitlink_on_remote_mutation_test](cm_gitlink_on_remote_mutation_test.md) | An unpublished gitlink is caught, four unprovable states are BLIND, and `--online` is a real upgrade that never becomes a blanket pass. |
| [cm_build_on_source_proven_not_test_side_mutation_test](cm_build_on_source_proven_not_test_side_mutation_test.md) | A genuine dual-assertion guard: both planted violations must FAIL, and a normal in-flight cycle plus two honest-SKIP paths must PASS. |
| [cm_canonical_root_clarity_mutation_test](cm_canonical_root_clarity_mutation_test.md) | Six structural mutations (including a pointer moved into a fence) that a substring-matching gate would all miss, plus three false-positive guards. |
| [cm_core_scripts_project_literal_free_mutation_test](cm_core_scripts_project_literal_free_mutation_test.md) | The run-time alternation that proves the constitution layer carries no consumer literal, with needles generated per alternative so a bad generator reads BLIND. |
| [cm_guard_class_p_not_overridable_mutation_test](cm_guard_class_p_not_overridable_mutation_test.md) | Three behavioural mutations of the destructive-path guard; M3 kills a gate that only checks class P. |
| [cm_guide_per_user_workflow_mutation_test](cm_guide_per_user_workflow_mutation_test.md) | Six cases, including T5: an honestly-tracked INCOMPLETE guide still fails, because tracking a gap does not discharge it. |
| [cm_healthcheck_covers_served_ports_mutation_test](cm_healthcheck_covers_served_ports_mutation_test.md) | The BOB-138 shape, a 71870-contains-7187 substring near-miss, and two false-null cases where an empty manifest must FAIL rather than pass. |
| [cm_helix_deps_manifest_present_mutation_test](cm_helix_deps_manifest_present_mutation_test.md) | Eleven FAIL classes, four BLIND classes including an EMPTY-GITDIR that is not a checkout, then seventeen engine mutants. |
| [cm_helix_deps_ref_matches_gitlink_mutation_test](cm_helix_deps_ref_matches_gitlink_mutation_test.md) | Manifest ref versus gitlink, including nested entries, order-independent parsing, and an empty deps list that must BLIND. |
| [cm_hub_engine_no_ownorg_nesting_mutation_test](cm_hub_engine_no_ownorg_nesting_mutation_test.md) | Nine FAIL, one BLIND and two SKIP fixtures; UNINIT-EMPTY-DIR proves an empty engine directory is not a checkout. |
| [cm_installer_no_push_no_force_mutation_test](cm_installer_no_push_no_force_mutation_test.md) | The largest mutant suite: obfuscated push spellings, wrapper edits, stale allow-list entries, and three golden-FALSE families. |
| [cm_installer_script_modes_mutation_test](cm_installer_script_modes_mutation_test.md) | The INDEX mode decides, not the working tree; F2 is tracked 100644 with a 0755 worktree, and must FAIL. |
| [cm_installer_snippets_consistent_mutation_test](cm_installer_snippets_consistent_mutation_test.md) | Every published install snippet must be the same canonical one; a duplicate snippet inside the printer is a defect. |
| [cm_installer_truncation_safe_mutation_test](cm_installer_truncation_safe_mutation_test.md) | Four mutations of the truncation sentinel, including the argument-only guard that leaves the zero-argument `curl | bash` path open. |
| [cm_instrument_trap_scan_mutation_test](cm_instrument_trap_scan_mutation_test.md) | Disables one class matcher outside the control needle's path, so the miss is attributable; class 3 would blind the scanner and prove nothing. |
| [cm_issue_sync_template_default_off_mutation_test](cm_issue_sync_template_default_off_mutation_test.md) | Eight planted defects in the mirror template, including a YAML 1.1 bare boolean and a validator that stops rejecting unknown keys. |
| [cm_issue_sync_verifier_proof_mutation_test](cm_issue_sync_verifier_proof_mutation_test.md) | Eighteen mutations; V1 is an always-in-sync verifier and V3 is the false-null where unconfirmed legs read as clean. |
| [cm_issues_sync_pipeline_proof_mutation_test](cm_issues_sync_pipeline_proof_mutation_test.md) | The §11.4.300 facade and inbound path: loop prevention via the footer key, token printing, secret scanning and the P8 honest-skip NOTE. |
| [cm_jev_bootstrap_idempotent_mutation_test](cm_jev_bootstrap_idempotent_mutation_test.md) | Proves the hook wiring, digest-verified idempotence, the nested-start recursion guard (by invocation count) and that a no-op bootstrap is refused. |
| [cm_jev_token_reduction_mutation_test](cm_jev_token_reduction_mutation_test.md) | An inflated AFTER (a x1.2 copy of BEFORE) must fail, and two empty captures must never read as agreement. |
| [cm_jev_wiring_mutation_test](cm_jev_wiring_mutation_test.md) | A removed kimi hook block must fail naming kimi, and a decision endpoint inside a chat-model config must fail under clause 5. |
| [cm_killpg_pgid_guard_mutation_test](cm_killpg_pgid_guard_mutation_test.md) | The BOB-126 unguarded process-group shape must FAIL across every language class, while the legitimate single-process kill -9 $pid must never be flagged. |
| [cm_label_sync_adapters_mutation_test](cm_label_sync_adapters_mutation_test.md) | Eleven mutations; a TESTED adapter row with no evidence and an UNCONFIRMED row without its fallback are both capability bluffs. |
| [cm_label_sync_core_mutation_test](cm_label_sync_core_mutation_test.md) | Eight mutations plus two CANNOT-DETERMINE cases where an absent go or grep must yield exit 2, never a passing 0. |
| [cm_label_sync_hooks_mutation_test](cm_label_sync_hooks_mutation_test.md) | Fifteen mutations covering fail-soft hooks, a dry-run default, and the review-2 finding where an absent toolchain produced a passing 0. |
| [cm_label_sync_mcp_mutation_test](cm_label_sync_mcp_mutation_test.md) | Eleven mutations; a MUTATING tool in autoApprove is paired with the tool still having to exist, so neither can be fixed by removing the capability. |
| [cm_label_sync_render_mutation_test](cm_label_sync_render_mutation_test.md) | Ten mutations plus one environment case; $BASH_COMMAND must never reach the helper as an argument, argv0 or pipe. |
| [cm_ledger_row_typed_from_closed_vocabulary_mutation_test](cm_ledger_row_typed_from_closed_vocabulary_mutation_test.md) | Thirteen sub-cases built around the carrier problem: a NOTES-column word must neither rescue a mistyped row nor condemn a correct one. |
| [cm_llmctl_submodule_nonrecursive_mutation_test](cm_llmctl_submodule_nonrecursive_mutation_test.md) | The RECORDED pin governs, not the checkout, and re-entry through the containers pin is caught; unresolvable pins are BLIND. |
| [cm_machine_evidence_at_every_gate_mutation_test](cm_machine_evidence_at_every_gate_mutation_test.md) | Twelve sub-cases; T1 declares all four §11.4.108 layers at once, T8 catches a file tampered after its sha256 was recorded. |
| [cm_mechanism_observed_refusing_mutation_test](cm_mechanism_observed_refusing_mutation_test.md) | A dangling first-refusal reference must be refused: present-but-unresolvable is the case the absent/good pair misses. |
| [cm_mutation_score_on_diff_mutation_test](cm_mutation_score_on_diff_mutation_test.md) | Two operator flips: the threshold comparison, and the blind-kill control needle that keeps "killed nothing" distinct from "could detect nothing". |
| [cm_no_narrative_only_pass_mutation_test](cm_no_narrative_only_pass_mutation_test.md) | Seven sub-cases whose T6 pins the word boundary, so PASSWORD in a security report is never read as a PASS claim. |
| [cm_multitrack_engine_in_constitution_mutation_test](cm_multitrack_engine_in_constitution_mutation_test.md) | Presence, decoupling and parseability, including the case where sh -n was wrongly demanded of a python script and the compile-stage errors ast.parse accepts. |
| [cm_no_nested_markdown_fence_leak_mutation_test](cm_no_nested_markdown_fence_leak_mutation_test.md) | Four fence-leak signatures S1-S4 plus a negative control where prose containing "graph" must not be read as a directive. |
| [cm_opendesign_ui_system_mutation_test](cm_opendesign_ui_system_mutation_test.md) | Both §11.4.162 gates at once: a missing canonical block AND a light-only theme with a hardcoded hex and no token file. |
| [cm_oracle_strategy_named_and_independent_mutation_test](cm_oracle_strategy_named_and_independent_mutation_test.md) | The oracle-strategy named-and-independent rule, with a permanent regression fixture for a real cross-function contamination bug found while writing the gate. |
| [cm_pr_delivery_account_name_free_mutation_test](cm_pr_delivery_account_name_free_mutation_test.md) | Every account name must be absent from the corpus, past Cyrillic/Greek look-alikes, zero-width and Braille blanks, and skeleton substitutions such as 1 for i. |
| [cm_pr_delivery_anchor_wired_mutation_test](cm_pr_delivery_anchor_wired_mutation_test.md) | §11.4.297 wiring with clauses (A)..(I) and amendment points (A.1)..(A.3), plus 20 marker-preserving weakenings that only the pinned digest can name. |
| [cm_provisional_done_anchor_wired_mutation_test](cm_provisional_done_anchor_wired_mutation_test.md) | §11.4.290 wiring across five refined anchors' back-pointers, every mirror, the skill and the hook binding. |
| [cm_readme_badge_row_at_top_mutation_test](cm_readme_badge_row_at_top_mutation_test.md) | Six cases; T4 removes the H1 and accepts BLIND as a refusal, T6 guards against over-firing on a realistic compliant row. |
| [cm_release_gate_anchor_wired_mutation_test](cm_release_gate_anchor_wired_mutation_test.md) | §11.4.298 wiring including every row of the closed gate-state table and a fifth invented row, plus the pinned-note digest machinery. |
| [cm_release_tag_carry_mutation_test](cm_release_tag_carry_mutation_test.md) | The decimal-carry rule in both a tag-list and a real git repository; FAILs the operator's own wrong tag and PASSes a growing leftmost position. The gate uses 4 for SKIP. |
| [cm_reporting_directives_mutation_test](cm_reporting_directives_mutation_test.md) | BUG / ISSUE / TASK, including the single-colon NO-OP branch whose removal would turn every prose TODO: into a question. |
| [cm_repro_first_anchor_wired_mutation_test](cm_repro_first_anchor_wired_mutation_test.md) | §11.4.292 wiring across four composed anchors, every closed-vocabulary value in every mirror and skill, and the shipped item template line. |
| [cm_rule_binds_to_seam_mutation_test](cm_rule_binds_to_seam_mutation_test.md) | Each named assertion must flip AND cite its closed-set reason; records the real F-002-02 case where only a reason token was renamed. |
| [cm_scope_and_image_noworse_anchor_wired_mutation_test](cm_scope_and_image_noworse_anchor_wired_mutation_test.md) | §11.4.293 wiring with all seven closed-vocabulary values (three verdicts, four out-of-scope reasons) and both deferral rows. |
| [cm_setup_prompt_latest_present_mutation_test](cm_setup_prompt_latest_present_mutation_test.md) | Numeric history ordering (TEN-PLUS), the LEGACY mention-vs-instruct distinction, the installer-agreeing fence rule, and a real-repo verdict printed at the end. |
| [cm_state_fields_anchor_wired_mutation_test](cm_state_fields_anchor_wired_mutation_test.md) | §11.4.294 wiring: all nine transition rows, both six-value vocabularies, the item template and both skills. |
| [cm_storage_floor_and_scratch_budget_mutation_test](cm_storage_floor_and_scratch_budget_mutation_test.md) | The stub-that-always-returns-0 case that a presence-only gate would still pass, plus eight reviewer mutants that all survived the previous gate. |
| [cm_submodule_pin_not_downgraded_mutation_test](cm_submodule_pin_not_downgraded_mutation_test.md) | Eleven review rounds: parallel mutant jobs, MUT_ONLY for diagnosis only, date-skew jobs declared INCONCLUSIVE never killed, and a control-needled site table. |
| [submodule_pin_not_downgraded_mutation_shard_1of6](submodule_pin_not_downgraded_mutation_shard_1of6.md) | Shard 1 of 6 of the pin mutation proof (MUT_SHARD=1/6); heavy full-suite unit |
| [submodule_pin_not_downgraded_mutation_shard_2of6](submodule_pin_not_downgraded_mutation_shard_2of6.md) | Shard 2 of 6 of the pin mutation proof (MUT_SHARD=2/6); heavy full-suite unit |
| [submodule_pin_not_downgraded_mutation_shard_3of6](submodule_pin_not_downgraded_mutation_shard_3of6.md) | Shard 3 of 6 of the pin mutation proof (MUT_SHARD=3/6); heavy full-suite unit |
| [submodule_pin_not_downgraded_mutation_shard_4of6](submodule_pin_not_downgraded_mutation_shard_4of6.md) | Shard 4 of 6 of the pin mutation proof (MUT_SHARD=4/6); heavy full-suite unit |
| [submodule_pin_not_downgraded_mutation_shard_5of6](submodule_pin_not_downgraded_mutation_shard_5of6.md) | Shard 5 of 6 of the pin mutation proof (MUT_SHARD=5/6); heavy full-suite unit |
| [submodule_pin_not_downgraded_mutation_shard_6of6](submodule_pin_not_downgraded_mutation_shard_6of6.md) | Shard 6 of 6 of the pin mutation proof (MUT_SHARD=6/6); heavy full-suite unit |
| [submodule_pin_not_downgraded_shard_lib](submodule_pin_not_downgraded_shard_lib.md) | The one hash and shard-of function the test and the partition checker share |
| [cm_submodule_pin_not_downgraded_shards](cm_submodule_pin_not_downgraded_shards.md) | Partition map and checker for the pin mutation shards (map, names, check N) |
| [cm_subsystem_shortcuts_mutation_test](cm_subsystem_shortcuts_mutation_test.md) | M4 keeps the WIRING call present while neutering the lookup, so only a runtime check can catch it. |
| [cm_sync_upstreams_ff_only_mutation_test](cm_sync_upstreams_ff_only_mutation_test.md) | The git choke point cannot be bypassed: verb classification, spawn containment, killpg guards, import aliasing, and REFUSE-ALL as its own control needle. |
| [cm_test_mock_pid_explicit_int_mutation_test](cm_test_mock_pid_explicit_int_mutation_test.md) | The BOB-126 mock-pid shape must fail, the fix idiom must pass in both assignment forms, and a never-read pid must not be flagged. |
| [cm_track_branch_label_mutation_test](cm_track_branch_label_mutation_test.md) | A format-only label hook must fail, because alias validation is what blocks a stale alias while a different one is live. |
| [cm_unchallenged_capability_blocks_release_mutation_test](cm_unchallenged_capability_blocks_release_mutation_test.md) | The fingerprint cannot be borrowed from a neighbouring challenge's row or from an inert comment. |
| [cm_unreferenced_gate_bound_or_retired_mutation_test](cm_unreferenced_gate_bound_or_retired_mutation_test.md) | A retirement citation is what stops delete-names-to-lower-the-count, proven by a source mutant that neutralises the check. |
| [cm_upstream_parity_mutation_test](cm_upstream_parity_mutation_test.md) | BEHIND, DIVERGED, UNREACHABLE and empty must all stop being a pass, with L4/L5 separating a confirmed fault from cannot-determine. |
| [cm_user_manual_per_component_mutation_test](cm_user_manual_per_component_mutation_test.md) | An honestly-tracked INCOMPLETE manual still fails, and a zero-byte manual is not a manual. |
| [cm_version_increment_on_deploy_mutation_test](cm_version_increment_on_deploy_mutation_test.md) | The widest exit contract in the directory: gate verdicts PASS/FAIL/ERROR/UNDECLARED/SKIP on 0/1/2/3/4, plus the positional-digit carry grammar. |
| [cm_zero_findings_audit_sweep_mutation_test](cm_zero_findings_audit_sweep_mutation_test.md) | Eleven sub-cases whose T11 records the gate's honest boundary: a class named only in a comment still counts as covering it. |
| [cm_zero_findings_monotone_ratchet_mutation_test](cm_zero_findings_monotone_ratchet_mutation_test.md) | The invariant is <=, not <: a live count exactly equal to its ceiling must pass, and a deleted snapshot is a FAIL, never BLIND. |
| [covenant_clause_assertions_mutation_test](covenant_clause_assertions_mutation_test.md) | Paired §1.1 test of the compact-vs-canonical clause-assertion step of the propagation engine (data pack `covenant_clause_assertions.tsv`): the old §11.4.305 (A)/(D) contradictions must FAIL, a foreign root must be NOT-APPLICABLE, a malformed row or absent canon must be BLIND. |
| [covenant_compact_excerpts_mutation_test](covenant_compact_excerpts_mutation_test.md) | Paired §1.1 test of the compact-excerpt step of the propagation engine (data pack `covenant_compact_excerpt_anchors.tsv`): a changed word, a reordered, dropped or duplicated run, a mid-sentence cut, an out-of-context sentence, a changed title, a pointer line and the old paraphrase must FAIL; deleting the pack rows must FAIL by the engine's static floor; a malformed pack must be BLIND, a foreign root NOT-APPLICABLE. |
| [covenant_reviewed_digests_mutation_test](covenant_reviewed_digests_mutation_test.md) | Paired §1.1 test of the reviewed-digest lock of the propagation engine (data pack `covenant_reviewed_digests.tsv`): the round-4 reviewer mutations NM1-NM10 and a §11.4.302-note edit must FAIL, a forged `independent-review:` label, or a review file that is absent, untracked, changed, stale, NO-GO or without its GO line, must be BLIND; a `producer:` digest must FAIL under the release seam's switch; deleting the pack rows must FAIL by the static floor. |
| [upstream_fork_transitions_mutation_test](upstream_fork_transitions_mutation_test.md) | Paired §1.1 test of the §11.4.305 fork-register rule table and its checker: the round-1 canonical text of `45550003`, the reviewer mutants RM1-RM4 and 22 own mutants (table rows removed or changed, canonical sentences removed or reworded, fabricated quotations) must FAIL; a malformed row, a duplicated canonical block and a broken sentence splitter must be BLIND. |
| [covenant_propagation_engine_compact_mutation_test](covenant_propagation_engine_compact_mutation_test.md) | Seven engine mutants (ME1-ME7) against the compact-index PASS path and the level-two block boundary, plus a negative control that must flip nothing. |
| [covenant_propagation_suite_accounting_mutation_test](covenant_propagation_suite_accounting_mutation_test.md) | The archetypal two-mutation false PASS: RM1 alone is invisible, RM1+ME1 printed 0 non-zero with rc 0 while the engine self-test failed. |
| [scanner_gate_false_positive_repairs_mutation_test](scanner_gate_false_positive_repairs_mutation_test.md) | Each repaired false positive is re-introduced in a private copy and the repair suite must fail, with an unmutated golden-TRUE control. |
| [suite_verdict_set_check_mutation_test](suite_verdict_set_check_mutation_test.md) | A rule must not exist without a fixture and a mutant of its own, and the test fails when the checker grows a rule id the table does not list. |
| [chain_control_needle](chain_control_needle.md) | The live control-needle layer: a null is not evidence until a class-matched needle proves the instrument could see, with the three measured anchoring/ERE-dialect/pipeline traps named. |
| [control_needle](control_needle.md) | The recorded E4 control evaluator: cn_record verbatim versus cn_record_live deriving query_class_match, and an evaluate that prints SIGHTED or BLIND with rc 0 or 1. |
| [covenant_propagation_engine](covenant_propagation_engine.md) | The single engine behind all 111 CM-COVENANT-114-N-PROPAGATION gates, with the 2026-12-05 measurement of the whole family (110 pass, one DIVERGENT). |
| [covenant_propagation_mutation_engine](covenant_propagation_mutation_engine.md) | The shared §1.1 harness for those 111 gates, including the ANCHOR-BOUNDARY decoy that stops a substring matcher from scoring a meaningless zero. |
| [dependency_register](dependency_register.md) | The three-axis register (verdict, capability_status, gap_mapping) and why a name match alone resolves AMBIGUOUS. |
| [execution_record](execution_record.md) | The flight recorder for executed commands: digest before truncation, exit_status never defaulted, streams outside version control. |
| [gate_mutation_harness](gate_mutation_harness.md) | The shared §1.1 driver: baseline, named flip, surgical guard, restore, and a sha256 proof the tracked file was never touched. |
| [independence_tier](independence_tier.md) | Measures the tier ACHIEVED on this host, and refuses to report instance if its own /etc/passwd control needle cannot see. |
| [instrument_trap_scan](instrument_trap_scan.md) | The five measured instrument-trap matchers, each a clean confident wrong answer that crashes nowhere, and deliberately no suppression knob. |
| [pointer_carrier](pointer_carrier.md) | The fence-aware §11.4.35 pointer predicate that closed 48 false MISSING lines caused by two drifting inline copies. |
| [seam_tier_table](seam_tier_table.md) | Exact-match seam-to-tier lookup and the deliberate asymmetry: an unknown floor fails closed, an unknown tier fails open. |
| [shell_mutation_engine](shell_mutation_engine.md) | Original-work shell mutation engine whose sentinel mutant makes a zero earned, with the control-needled adoption check that justified building it. |
| [wiring_sweep_precondition](wiring_sweep_precondition.md) | One predicate answering whether the sweep ran for the current tree state, and the scope boundary that refuses to stub the adopting gate. |
| [cm_mermaid_renders_mutation_test](cm_mermaid_renders_mutation_test.md) | A Mermaid block that does not parse must be caught, because reachability and orphan checks read links and never renderability. |
| [gate_env_census](gate_env_census.md) | The static census of ambient environment reads in gate scripts, covering indirect and aliased forms, and mutated by the gate's own M7-M12 so instrument blindness is observable. |
| [nested_fence_detector](nested_fence_detector.md) | The promoted merge of two independently-authored fence audits that agreed on 0 findings over the same 18-file corpus, carrying four signatures including the character-mismatch class. |
| [p_decide_oneway](p_decide_oneway.md) | A round-7 probe whose self-killing git wrapper makes the decide line fail one-way, showing that a missing back member exits 0 on a real downgrade. |
| [p_graph_missing](p_graph_missing.md) | A commit-graph-shaped incomplete object store where git returns 1 instead of 128, so an undecidable history reads as a decision. |
| [p_rv7_fresh](p_rv7_fresh.md) | Three gate members the suite never drove with a distinguishing input, including the trailing-space authoriser that the leading-space fixtures all miss. |
| [p_safedir](p_safedir.md) | The safe.directory keep-list proven with git's own GIT_TEST_ASSUME_DIFFERENT_OWNER switch, so no second user is needed to build the shape. |

## Complete guide index

Every guide under `docs/scripts/`. Generated one row per file so no guide is an orphan (§11.4.212).

- [_edit_config](_edit_config.md)
- [_enumerate_impl](_enumerate_impl.md)
- [_layout](_layout.md)
- [action_prefix_expand](action_prefix_expand.md)
- [aider-labelled](aider-labelled.md)
- [aider-notify](aider-notify.md)
- [anchor_citations](anchor_citations.md)
- [args_file_read](args_file_read.md)
- [audit](audit.md)
- [backstop_compare](backstop_compare.md)
- [backstop_freshness](backstop_freshness.md)
- [backstop_run](backstop_run.md)
- [batch_bisect](batch_bisect.md)
- [bb_ref_bisect](bb_ref_bisect.md)
- [bootstrap](bootstrap.md)
- [bridge_supply_chain_check](bridge_supply_chain_check.md)
- [build_deploy_qa_events](build_deploy_qa_events.md)
- [capture_fc_timer_triplet](capture_fc_timer_triplet.md)
- [catchset_compare](catchset_compare.md)
- [cg_fp](cg_fp.md)
- [changelog_edit](changelog_edit.md)
- [check_mutation_anchors](check_mutation_anchors.md)
- [check_provisional_verification_lines](check_provisional_verification_lines.md)
- [check_safepath_census](check_safepath_census.md)
- [churn_rank](churn_rank.md)
- [CM-DOC-INTEGRITY-VALIDATION.gate](CM-DOC-INTEGRITY-VALIDATION.gate.md)
- [cma_label_hook](cma_label_hook.md)
- [codex-notify](codex-notify.md)
- [constitution_cmd](constitution_cmd.md)
- [constitution_decisions](constitution_decisions.md)
- [constitution_ext](constitution_ext.md)
- [consumer_required](consumer_required.md)
- [consumer_section](consumer_section.md)
- [created_at_mutation_runner](created_at_mutation_runner.md)
- [created_at_r2_mutation_runner](created_at_r2_mutation_runner.md)
- [created_at_r2_mutation_shard_0of4](created_at_r2_mutation_shard_0of4.md)
- [created_at_r2_mutation_shard_1of4](created_at_r2_mutation_shard_1of4.md)
- [created_at_r2_mutation_shard_2of4](created_at_r2_mutation_shard_2of4.md)
- [created_at_r2_mutation_shard_3of4](created_at_r2_mutation_shard_3of4.md)
- [credential_scan_lib](credential_scan_lib.md)
- [crush-hook](crush-hook.md)
- [custody_sweep](custody_sweep.md)
- [dec07_key_ref](dec07_key_ref.md)
- [dec15_flake_ref](dec15_flake_ref.md)
- [dec17_drift_ref](dec17_drift_ref.md)
- [decisions_engine](decisions_engine.md)
- [derive_release_facts](derive_release_facts.md)
- [dispatch_prefix](dispatch_prefix.md)
- [doc_integrity_gate](doc_integrity_gate.md)
- [enumerate_decision_mutants](enumerate_decision_mutants.md)
- [escape_classify](escape_classify.md)
- [evidence_ref](evidence_ref.md)
- [export](export.md)
- [ext_engine](ext_engine.md)
- [ext_yaml](ext_yaml.md)
- [fake_openai](fake_openai.md)
- [fc_supervisor](fc_supervisor.md)
- [fc_timer_selftest](fc_timer_selftest.md)
- [fc_timer_selftest_mutations](fc_timer_selftest_mutations.md)
- [flake_ledger](flake_ledger.md)
- [foreign_uid_cause](foreign_uid_cause.md)
- [gate_audit](gate_audit.md)
- [gate_runner_order](gate_runner_order.md)
- [gate_runner_shard](gate_runner_shard.md)
- [gemini-hook](gemini-hook.md)
- [generate_charts](generate_charts.md)
- [git_env_class_census](git_env_class_census.md)
- [golden_triplet_fixture](golden_triplet_fixture.md)
- [governance_subset](governance_subset.md)
- [guard-branch-consistency](guard-branch-consistency.md)
- [guard-destructive-paths](guard-destructive-paths.md)
- [guard-evidence-store-write](guard-evidence-store-write.md)
- [guard_freshness_ref](guard_freshness_ref.md)
- [hook_mutants](hook_mutants.md)
- [independent_lossless_rebuild](independent_lossless_rebuild.md)
- [install_report_timer](install_report_timer.md)
- [install_speckit_superpowers_bridge](install_speckit_superpowers_bridge.md)
- [install_speckit_superpowers_bridge_test](install_speckit_superpowers_bridge_test.md)
- [intake_lint](intake_lint.md)
- [io_trace_build_map](io_trace_build_map.md)
- [io_trace_parse](io_trace_parse.md)
- [issue_sync_post_merge](issue_sync_post_merge.md)
- [issue_sync_pre_commit](issue_sync_pre_commit.md)
- [jev-banner](jev-banner.md)
- [jev-calibrate](jev-calibrate.md)
- [jev-calibrate-schedule](jev-calibrate-schedule.md)
- [jev-place](jev-place.md)
- [jev-probe](jev-probe.md)
- [jev-report](jev-report.md)
- [jev-start-gate](jev-start-gate.md)
- [jev-status](jev-status.md)
- [kimi-hook](kimi-hook.md)
- [label-agent-run](label-agent-run.md)
- [label-sync-agent-register](label-sync-agent-register.md)
- [label-sync-alias-switch](label-sync-alias-switch.md)
- [label-sync-model-switch](label-sync-model-switch.md)
- [label-sync-session-end](label-sync-session-end.md)
- [label-sync-subagent-start](label-sync-subagent-start.md)
- [label-sync-subagent-stop](label-sync-subagent-stop.md)
- [land_vehicle](land_vehicle.md)
- [landing_drift_checks](landing_drift_checks.md)
- [ldc_judge](ldc_judge.md)
- [ldc_sandbox](ldc_sandbox.md)
- [lib_calibrate_rows](lib_calibrate_rows.md)
- [lib_decide](lib_decide.md)
- [lib_keys](lib_keys.md)
- [lib_test](lib_test.md)
- [limit_class](limit_class.md)
- [live_smoke](live_smoke.md)
- [meta_mutation](meta_mutation.md)
- [meta_test_verification](meta_test_verification.md)
- [mutate_tier_legs](mutate_tier_legs.md)
- [mutation_reuse](mutation_reuse.md)
- [plan_struct_check](plan_struct_check.md)
- [pr_landing_check](pr_landing_check.md)
- [precheck_common](precheck_common.md)
- [precheck_pack_build_run](precheck_pack_build_run.md)
- [precheck_pack_run](precheck_pack_run.md)
- [probe_bridge_layers](probe_bridge_layers.md)
- [prove_adapter_mutations](prove_adapter_mutations.md)
- [prove_hook_mutations](prove_hook_mutations.md)
- [prove_mcp_mutations](prove_mcp_mutations.md)
- [pvl_reading_table](pvl_reading_table.md)
- [qwen-hook](qwen-hook.md)
- [redact_cut](redact_cut.md)
- [remint_ids](remint_ids.md)
- [render-governance-twins](render-governance-twins.md)
- [render_keys](render_keys.md)
- [render_keys_ref](render_keys_ref.md)
- [render_release_entry](render_release_entry.md)
- [reopen_rate](reopen_rate.md)
- [resolve_engine](resolve_engine.md)
- [review_record_genuine](review_record_genuine.md)
- [review_record_guard_analyzer](review_record_guard_analyzer.md)
- [rotate_setup_prompt](rotate_setup_prompt.md)
- [run_scope_tests](run_scope_tests.md)
- [run_verification](run_verification.md)
- [sc006_agent_worker](sc006_agent_worker.md)
- [sc006_exercise](sc006_exercise.md)
- [secret_canon](secret_canon.md)
- [shard_ref](shard_ref.md)
- [shell-hook](shell-hook.md)
- [shell-integration](shell-integration.md)
- [shell-integration.bash](shell-integration.bash.md)
- [shell-integration.zsh](shell-integration.zsh.md)
- [sibling_search_check](sibling_search_check.md)
- [sibling_search_validate](sibling_search_validate.md)
- [skill-activate-wrapper](skill-activate-wrapper.md)
- [skill_activate](skill_activate.md)
- [skill_activation_lib](skill_activation_lib.md)
- [skill_budget_gate](skill_budget_gate.md)
- [slicer](slicer.md)
- [spelling_battery_report](spelling_battery_report.md)
- [states_mutation_runner](states_mutation_runner.md)
- [stub_patch_tool](stub_patch_tool.md)
- [stub_probe_tool](stub_probe_tool.md)
- [sweep_review_record_subclauses](sweep_review_record_subclauses.md)
- [t_scope_cases](t_scope_cases.md)
- [t_scope_fixture](t_scope_fixture.md)
- [t_scope_mutations](t_scope_mutations.md)
- [tag_and_release](tag_and_release.md)
- [test_2nd_display_triage_red](test_2nd_display_triage_red.md)
- [test_affected_set_red](test_affected_set_red.md)
- [test_alias_spread_red](test_alias_spread_red.md)
- [test_anchor_citations_red](test_anchor_citations_red.md)
- [test_backstop_compare_exit_codes_r2_regression](test_backstop_compare_exit_codes_r2_regression.md)
- [test_backstop_compare_r3_regression](test_backstop_compare_r3_regression.md)
- [test_backstop_red](test_backstop_red.md)
- [test_baseline_replay_r2_findings](test_baseline_replay_r2_findings.md)
- [test_baseline_replay_r4_findings](test_baseline_replay_r4_findings.md)
- [test_baseline_replay_r6_findings](test_baseline_replay_r6_findings.md)
- [test_baseline_replay_red](test_baseline_replay_red.md)
- [test_baseline_replay_worktree_cleanup](test_baseline_replay_worktree_cleanup.md)
- [test_batch_bisect_r2_regression](test_batch_bisect_r2_regression.md)
- [test_batch_bisect_r3_regression](test_batch_bisect_r3_regression.md)
- [test_batch_bisect_r5_regression](test_batch_bisect_r5_regression.md)
- [test_batch_bisect_red](test_batch_bisect_red.md)
- [test_build_deploy_qa_events_red](test_build_deploy_qa_events_red.md)
- [test_bulk_classify_mutate](test_bulk_classify_mutate.md)
- [test_bulk_classify_mutations](test_bulk_classify_mutations.md)
- [test_canon_root_rename_con097_mutations](test_canon_root_rename_con097_mutations.md)
- [test_canon_root_rename_con097_red](test_canon_root_rename_con097_red.md)
- [test_capture_fc_timer_triplet](test_capture_fc_timer_triplet.md)
- [test_catchset_compare_red](test_catchset_compare_red.md)
- [test_catchset_compare_seed_independence_r2_regression](test_catchset_compare_seed_independence_r2_regression.md)
- [test_catchset_compare_sourced_hash_r2_regression](test_catchset_compare_sourced_hash_r2_regression.md)
- [test_check_deps](test_check_deps.md)
- [test_churn_rank_red](test_churn_rank_red.md)
- [test_codegraph_launch_class](test_codegraph_launch_class.md)
- [test_codegraph_mcp](test_codegraph_mcp.md)
- [test_codegraph_mcp_mutate](test_codegraph_mcp_mutate.md)
- [test_codegraph_mcp_mutations](test_codegraph_mcp_mutations.md)
- [test_codegraph_mcp_preflight](test_codegraph_mcp_preflight.md)
- [test_codegraph_mcp_preflight_mutate](test_codegraph_mcp_preflight_mutate.md)
- [test_codegraph_mcp_preflight_mutations](test_codegraph_mcp_preflight_mutations.md)
- [test_collect_baseline_red](test_collect_baseline_red.md)
- [test_consumer_audit_red](test_consumer_audit_red.md)
- [test_consumer_enumerate_red](test_consumer_enumerate_red.md)
- [test_consumer_migrate_red](test_consumer_migrate_red.md)
- [test_consumer_required_helper](test_consumer_required_helper.md)
- [test_consumer_required_helper_l29_skip_r1_regression](test_consumer_required_helper_l29_skip_r1_regression.md)
- [test_consumer_required_mutations](test_consumer_required_mutations.md)
- [test_consumer_section_con092_mutations](test_consumer_section_con092_mutations.md)
- [test_consumer_section_con092_red](test_consumer_section_con092_red.md)
- [test_core_ondemand_red](test_core_ondemand_red.md)
- [test_credential_scan_lib](test_credential_scan_lib.md)
- [test_credential_scan_lib_akia_literal_free](test_credential_scan_lib_akia_literal_free.md)
- [test_credential_scan_lib_subsuite_mutation_test](test_credential_scan_lib_subsuite_mutation_test.md)
- [test_custody_sweep_r11_regression](test_custody_sweep_r11_regression.md)
- [test_custody_sweep_r13_regression](test_custody_sweep_r13_regression.md)
- [test_custody_sweep_r15_regression](test_custody_sweep_r15_regression.md)
- [test_custody_sweep_r17_regression](test_custody_sweep_r17_regression.md)
- [test_custody_sweep_r19_regression](test_custody_sweep_r19_regression.md)
- [test_custody_sweep_r21_regression](test_custody_sweep_r21_regression.md)
- [test_custody_sweep_r6_regression](test_custody_sweep_r6_regression.md)
- [test_custody_sweep_r7_regression](test_custody_sweep_r7_regression.md)
- [test_custody_sweep_r8_regression](test_custody_sweep_r8_regression.md)
- [test_custody_sweep_r9_regression](test_custody_sweep_r9_regression.md)
- [test_custody_sweep_red](test_custody_sweep_red.md)
- [test_custody_sweep_stash_index_unpatched_r23_regression](test_custody_sweep_stash_index_unpatched_r23_regression.md)
- [test_custody_sweep_stash_patch_r22_regression](test_custody_sweep_stash_patch_r22_regression.md)
- [test_cycle_report_red](test_cycle_report_red.md)
- [test_cycle_report_s12_fix_red](test_cycle_report_s12_fix_red.md)
- [test_datafrag1_shape](test_datafrag1_shape.md)
- [test_decision_mutant_census_wording_r1_regression](test_decision_mutant_census_wording_r1_regression.md)
- [test_disk_floor_red](test_disk_floor_red.md)
- [test_dispatch_stamp](test_dispatch_stamp.md)
- [test_dispatch_stamp_class](test_dispatch_stamp_class.md)
- [test_dispatch_stamp_r4_regression](test_dispatch_stamp_r4_regression.md)
- [test_dispatch_stamp_r5_regression](test_dispatch_stamp_r5_regression.md)
- [test_dispatch_stamp_r6_mutations](test_dispatch_stamp_r6_mutations.md)
- [test_dispatch_stamp_r7_matrix](test_dispatch_stamp_r7_matrix.md)
- [test_dispatch_stamp_red](test_dispatch_stamp_red.md)
- [test_environment_skips_b10_red](test_environment_skips_b10_red.md)
- [test_enumerate_decision_mutants](test_enumerate_decision_mutants.md)
- [test_enumerate_decision_mutants_r2_regression](test_enumerate_decision_mutants_r2_regression.md)
- [test_escape_classify_malformed_red](test_escape_classify_malformed_red.md)
- [test_escape_classify_red](test_escape_classify_red.md)
- [test_evidence_ref_red](test_evidence_ref_red.md)
- [test_fastcycle_r6_mutations](test_fastcycle_r6_mutations.md)
- [test_fc_commit_stage_timer_mutations](test_fc_commit_stage_timer_mutations.md)
- [test_fc_commit_stage_timer_red](test_fc_commit_stage_timer_red.md)
- [test_fc_common_atomic_backup_collision_r5_regression](test_fc_common_atomic_backup_collision_r5_regression.md)
- [test_fc_common_red](test_fc_common_red.md)
- [test_fc_common_run_gate_reaped_r5_regression](test_fc_common_run_gate_reaped_r5_regression.md)
- [test_fc_common_run_gate_reaped_r6_regression](test_fc_common_run_gate_reaped_r6_regression.md)
- [test_fc_entry_r10_regression](test_fc_entry_r10_regression.md)
- [test_fc_safepath_gitenv_scrub](test_fc_safepath_gitenv_scrub.md)
- [test_fc_safepath_v4r12](test_fc_safepath_v4r12.md)
- [test_fc_safepath_v4r13](test_fc_safepath_v4r13.md)
- [test_fc_safepath_v4r14](test_fc_safepath_v4r14.md)
- [test_fc_safepath_v4r15](test_fc_safepath_v4r15.md)
- [test_fc_supervisor_unit](test_fc_supervisor_unit.md)
- [test_fc_supervisor_v4r5_findings](test_fc_supervisor_v4r5_findings.md)
- [test_fc_supervisor_v4r8_stream_matrix](test_fc_supervisor_v4r8_stream_matrix.md)
- [test_fc_supervisor_v4r9_shutdown_windows](test_fc_supervisor_v4r9_shutdown_windows.md)
- [test_fc_timer_golden_output](test_fc_timer_golden_output.md)
- [test_fc_timer_golden_output_r10_regression](test_fc_timer_golden_output_r10_regression.md)
- [test_fc_timer_golden_output_r14_regression](test_fc_timer_golden_output_r14_regression.md)
- [test_fc_timer_golden_output_r1restart_regression](test_fc_timer_golden_output_r1restart_regression.md)
- [test_fc_timer_golden_output_r22_regression](test_fc_timer_golden_output_r22_regression.md)
- [test_fc_timer_golden_output_r5_regression](test_fc_timer_golden_output_r5_regression.md)
- [test_fc_timer_golden_output_r7_regression](test_fc_timer_golden_output_r7_regression.md)
- [test_fc_timer_golden_output_r8_regression](test_fc_timer_golden_output_r8_regression.md)
- [test_fc_timer_prebuild_mutations](test_fc_timer_prebuild_mutations.md)
- [test_fc_timer_prebuild_red](test_fc_timer_prebuild_red.md)
- [test_fk_cascade_probe](test_fk_cascade_probe.md)
- [test_fk_cascade_probe_mutations](test_fk_cascade_probe_mutations.md)
- [test_flake_ledger_red](test_flake_ledger_red.md)
- [test_foundational_mutations](test_foundational_mutations.md)
- [test_foundational_mutations_descendants_filter](test_foundational_mutations_descendants_filter.md)
- [test_foundational_mutations_kill_tree](test_foundational_mutations_kill_tree.md)
- [test_foundational_mutations_killtree_root_guard](test_foundational_mutations_killtree_root_guard.md)
- [test_gate_audit_red](test_gate_audit_red.md)
- [test_gate_determinism_red](test_gate_determinism_red.md)
- [test_gate_order_red](test_gate_order_red.md)
- [test_gate_shard_protected_serial_r5_regression](test_gate_shard_protected_serial_r5_regression.md)
- [test_gate_shard_r1_regression](test_gate_shard_r1_regression.md)
- [test_gate_shard_r3_regression](test_gate_shard_r3_regression.md)
- [test_gate_shard_red](test_gate_shard_red.md)
- [test_governance_subset_conservative](test_governance_subset_conservative.md)
- [test_governance_subset_red](test_governance_subset_red.md)
- [test_guard](test_guard.md)
- [test_guard_agent_type_label](test_guard_agent_type_label.md)
- [test_guard_branch_consistency](test_guard_branch_consistency.md)
- [test_guard_bypasses](test_guard_bypasses.md)
- [test_guard_destructive_paths](test_guard_destructive_paths.md)
- [test_guard_evidence_store_write](test_guard_evidence_store_write.md)
- [test_guard_forbidden_commands](test_guard_forbidden_commands.md)
- [test_guard_nul_regression](test_guard_nul_regression.md)
- [test_guard_review_precheck](test_guard_review_precheck.md)
- [test_guard_track_branch_label](test_guard_track_branch_label.md)
- [test_guard_work_track_binding](test_guard_work_track_binding.md)
- [test_handoff_i4_regression](test_handoff_i4_regression.md)
- [test_handoff_r11_regression](test_handoff_r11_regression.md)
- [test_handoff_r6_regression](test_handoff_r6_regression.md)
- [test_handoff_r7_regression](test_handoff_r7_regression.md)
- [test_handoff_r8_regression](test_handoff_r8_regression.md)
- [test_handoff_r9_regression](test_handoff_r9_regression.md)
- [test_handoff_red](test_handoff_red.md)
- [test_heartbeat_liveness_red](test_heartbeat_liveness_red.md)
- [test_host_attribute_red](test_host_attribute_red.md)
- [test_host_cleanup_refusal_red](test_host_cleanup_refusal_red.md)
- [test_host_exclusive_bytes_red](test_host_exclusive_bytes_red.md)
- [test_host_guard_red](test_host_guard_red.md)
- [test_host_limits_red](test_host_limits_red.md)
- [test_host_needle_scratch_dir_safety_red](test_host_needle_scratch_dir_safety_red.md)
- [test_host_report_probe_thread_headroom_r2_regression](test_host_report_probe_thread_headroom_r2_regression.md)
- [test_host_report_thread_limit_r1_regression](test_host_report_thread_limit_r1_regression.md)
- [test_io_trace_build_map_device_safety_r2_regression](test_io_trace_build_map_device_safety_r2_regression.md)
- [test_io_trace_build_map_r3_regression](test_io_trace_build_map_r3_regression.md)
- [test_io_trace_build_map_r5_regression](test_io_trace_build_map_r5_regression.md)
- [test_io_trace_build_map_r6_regression](test_io_trace_build_map_r6_regression.md)
- [test_io_trace_build_map_setsid_r5_regression](test_io_trace_build_map_setsid_r5_regression.md)
- [test_io_trace_fork_cwd_and_faccessat_r2_regression](test_io_trace_fork_cwd_and_faccessat_r2_regression.md)
- [test_io_trace_red](test_io_trace_red.md)
- [test_issue_sync_hooks](test_issue_sync_hooks.md)
- [test_label_sync_hooks](test_label_sync_hooks.md)
- [test_limit_class_place_r5i3_regression](test_limit_class_place_r5i3_regression.md)
- [test_limit_class_r11_regression](test_limit_class_r11_regression.md)
- [test_limit_class_r6_regression](test_limit_class_r6_regression.md)
- [test_limit_class_r7_regression](test_limit_class_r7_regression.md)
- [test_limit_class_r8_regression](test_limit_class_r8_regression.md)
- [test_limit_class_r9_regression](test_limit_class_r9_regression.md)
- [test_limit_class_red](test_limit_class_red.md)
- [test_mcp_readonly](test_mcp_readonly.md)
- [test_mcp_readonly_mutate](test_mcp_readonly_mutate.md)
- [test_mcp_readonly_mutations](test_mcp_readonly_mutations.md)
- [test_mcpro1_shape](test_mcpro1_shape.md)
- [test_memfloor_mutate](test_memfloor_mutate.md)
- [test_memfloor_mutations](test_memfloor_mutations.md)
- [test_meta_test_verification_r1_regression](test_meta_test_verification_r1_regression.md)
- [test_metatest_per_mutant_r4_regression](test_metatest_per_mutant_r4_regression.md)
- [test_metatest_per_mutant_red](test_metatest_per_mutant_red.md)
- [test_mutation_anchor_census](test_mutation_anchor_census.md)
- [test_mutation_reuse_red](test_mutation_reuse_red.md)
- [test_owed_report](test_owed_report.md)
- [test_owed_report_mutations](test_owed_report_mutations.md)
- [test_patch_machinery](test_patch_machinery.md)
- [test_patch_machinery_mutations](test_patch_machinery_mutations.md)
- [test_plan_struct_causes_red](test_plan_struct_causes_red.md)
- [test_plan_struct_full_red](test_plan_struct_full_red.md)
- [test_plan_struct_landing_rulediff_red](test_plan_struct_landing_rulediff_red.md)
- [test_plan_struct_triple_red](test_plan_struct_triple_red.md)
- [test_portable_skill_symlink](test_portable_skill_symlink.md)
- [test_prebuild_tsv_root_wiring_red](test_prebuild_tsv_root_wiring_red.md)
- [test_precheck_pack_build_red](test_precheck_pack_build_red.md)
- [test_precheck_pack_multi_slice_sibling_search_r5_regression](test_precheck_pack_multi_slice_sibling_search_r5_regression.md)
- [test_precheck_shellcheck_red](test_precheck_shellcheck_red.md)
- [test_precheck_sibling_blast_radius_honest_verdict_red](test_precheck_sibling_blast_radius_honest_verdict_red.md)
- [test_precheck_sibling_search_unmeasured_literal_r6_regression](test_precheck_sibling_search_unmeasured_literal_r6_regression.md)
- [test_precheck_slicer_c2a_mutants](test_precheck_slicer_c2a_mutants.md)
- [test_precheck_slicer_red](test_precheck_slicer_red.md)
- [test_prefix_cache_red](test_prefix_cache_red.md)
- [test_real_agents](test_real_agents.md)
- [a4_precondition](a4_precondition.md)
- [prove_a4_precondition](prove_a4_precondition.md)
- [test_render](test_render.md)
- [test_render_keys_concurrent_edit_r5_regression](test_render_keys_concurrent_edit_r5_regression.md)
- [test_render_keys_red](test_render_keys_red.md)
- [test_render_keys_wiring_red](test_render_keys_wiring_red.md)
- [test_reopen_rate_red](test_reopen_rate_red.md)
- [test_reopen_rate_state_red](test_reopen_rate_state_red.md)
- [test_repo_verify_red](test_repo_verify_red.md)
- [test_resolve1](test_resolve1.md)
- [test_resolve1_dump](test_resolve1_dump.md)
- [test_resolve1_fixture](test_resolve1_fixture.md)
- [test_resolve1_mutate](test_resolve1_mutate.md)
- [test_resolve1_mutations](test_resolve1_mutations.md)
- [test_resolve2](test_resolve2.md)
- [test_resolve2_fixture](test_resolve2_fixture.md)
- [test_resolve2_mutate](test_resolve2_mutate.md)
- [test_resolve2_mutations](test_resolve2_mutations.md)
- [test_resume_revalidate_red](test_resume_revalidate_red.md)
- [test_review_record_backfill_evidence_r2_regression](test_review_record_backfill_evidence_r2_regression.md)
- [test_review_record_evidence_hash_r5_regression](test_review_record_evidence_hash_r5_regression.md)
- [test_review_record_finding_layer_red](test_review_record_finding_layer_red.md)
- [test_review_record_gate_authority_mutations](test_review_record_gate_authority_mutations.md)
- [test_review_record_gate_authority_mutations_control_rc_red](test_review_record_gate_authority_mutations_control_rc_red.md)
- [test_review_record_gate_authority_r1_regression](test_review_record_gate_authority_r1_regression.md)
- [test_review_record_gate_authority_r2_regression](test_review_record_gate_authority_r2_regression.md)
- [test_review_record_gate_authority_r3_regression](test_review_record_gate_authority_r3_regression.md)
- [test_review_record_gate_authority_r4_regression](test_review_record_gate_authority_r4_regression.md)
- [test_review_record_guard_table](test_review_record_guard_table.md)
- [test_review_record_red](test_review_record_red.md)
- [test_review_record_resolution_ground_truth](test_review_record_resolution_ground_truth.md)
- [test_review_record_round_budget_boundary_regression](test_review_record_round_budget_boundary_regression.md)
- [test_review_record_skip_status_red](test_review_record_skip_status_red.md)
- [test_review_record_store_tier_all_entries_regression](test_review_record_store_tier_all_entries_regression.md)
- [test_review_record_store_tier_noncanonical_tmpdir_red](test_review_record_store_tier_noncanonical_tmpdir_red.md)
- [test_review_record_subclause_cases](test_review_record_subclause_cases.md)
- [test_review_record_tier_legs_regression](test_review_record_tier_legs_regression.md)
- [test_run_all](test_run_all.md)
- [test_run_all_skip77_con262_mutations](test_run_all_skip77_con262_mutations.md)
- [test_run_all_skip77_con262_red](test_run_all_skip77_con262_red.md)
- [test_scope_exceptions](test_scope_exceptions.md)
- [test_scope_exceptions_mutations](test_scope_exceptions_mutations.md)
- [test_select_sample_r5_regression](test_select_sample_r5_regression.md)
- [test_shipped_workable_items_us3_red](test_shipped_workable_items_us3_red.md)
- [test_sibling_search_check_red](test_sibling_search_check_red.md)
- [test_skill_activation](test_skill_activation.md)
- [test_static_badges](test_static_badges.md)
- [test_status_summary_archive](test_status_summary_archive.md)
- [test_skip_t119_t116_mutation](test_skip_t119_t116_mutation.md)
- [test_sweep_review_record_subclauses_red](test_sweep_review_record_subclauses_red.md)
- [test_tier_route_failclosed](test_tier_route_failclosed.md)
- [test_tier_routing_red](test_tier_routing_red.md)
- [test_token_attribution_red](test_token_attribution_red.md)
- [test_token_stability_red](test_token_stability_red.md)
- [test_tool_deferral_red](test_tool_deferral_red.md)
- [test_tower_detector_red](test_tower_detector_red.md)
- [test_triple_harness_red](test_triple_harness_red.md)
- [test_tripwire](test_tripwire.md)
- [test_twins_badge_formats_switch](test_twins_badge_formats_switch.md)
- [test_unit_safe](test_unit_safe.md)
- [test_unparseable_timestamp_regression](test_unparseable_timestamp_regression.md)
- [test_update_and_resync](test_update_and_resync.md)
- [test_verdict_cache_mutation_reuse_r2_key_coverage_regression](test_verdict_cache_mutation_reuse_r2_key_coverage_regression.md)
- [test_verdict_cache_red](test_verdict_cache_red.md)
- [test_watch_startup_race](test_watch_startup_race.md)
- [test_watch_startup_race_mutations](test_watch_startup_race_mutations.md)
- [tier_route](tier_route.md)
- [tmux-status](tmux-status.md)
- [tower_detector_run](tower_detector_run.md)
- [triple_harness](triple_harness.md)
- [validate_bridge](validate_bridge.md)
- [validate_bridge_mutation_test](validate_bridge_mutation_test.md)
- [validate_charts](validate_charts.md)
- [watch-labels](watch-labels.md)
- [constitution_rule_audits](constitution_rule_audits.md)
- [generate_status_summary](generate_status_summary.md)
- [recent_work_validate](recent_work_validate.md)
- [verify-all-constitution-rules](verify-all-constitution-rules.md)
- [cm_python_lint_ratchet](cm_python_lint_ratchet.md)
- [cm_python_lint_ratchet_mutation_test](cm_python_lint_ratchet_mutation_test.md)
- [wi_query](wi_query.md)
- [wiring_ledger](wiring_ledger.md)
- [cm_payg_default_cheap_tier](cm_payg_default_cheap_tier.md)
- [cm_payg_default_cheap_tier_mutation_test](cm_payg_default_cheap_tier_mutation_test.md)
- [model_cost_policy](model_cost_policy.md)
- [cm_covenant_114_301_propagation](cm_covenant_114_301_propagation.md)
- [cm_covenant_114_301_propagation_mutation_test](cm_covenant_114_301_propagation_mutation_test.md)
- [test_wizard_ui_preinit_guard](../tests/wizard_ui/test_wizard_ui_preinit_guard.sh)
- [cm_unchecked_throwing_call_ratchet](cm_unchecked_throwing_call_ratchet.md)
- [cm_unchecked_throwing_call_ratchet_mutation_test](cm_unchecked_throwing_call_ratchet_mutation_test.md)
- [record_custody_pairs](record_custody_pairs.md)
- [live_artifact_probe](live_artifact_probe.md)
- [con128_supervisor_watch_orphan_live](con128_supervisor_watch_orphan_live.md)
- [con071_sessions_dash_noargs_live](con071_sessions_dash_noargs_live.md)
- [con116_review_record_genuine_dash_live](con116_review_record_genuine_dash_live.md)
- [cm_status_custody_sweep_mutation_test](cm_status_custody_sweep_mutation_test.md)
- [cm_status_custody_sweep_sandbox_refs_test](cm_status_custody_sweep_sandbox_refs_test.md)
- [test_replica_for_symlink_guard](test_replica_for_symlink_guard.md)
- [test_multitrack_supervisor_watch_orphan](test_multitrack_supervisor_watch_orphan.md)
- [test_gate_env_census_shell_child](test_gate_env_census_shell_child.md)
- [con513_render_placeholder_live](con513_render_placeholder_live.md)
- [con514_render_verdict_vocab_live](con514_render_verdict_vocab_live.md)
- [con515_gitea_token_binding_live](con515_gitea_token_binding_live.md)
- [con122_skill_session_liveness_live](con122_skill_session_liveness_live.md)
- [con312_installer_sigpipe_live](con312_installer_sigpipe_live.md)
- [con437_shallow_history_blind_live](con437_shallow_history_blind_live.md)
- [test_label_sync_prompt_delta](test_label_sync_prompt_delta.md)
- [prove_prompt_delta_mutations](prove_prompt_delta_mutations.md)
- [carrier_body](carrier_body.md)
- [test_carrier_body](test_carrier_body.md)
- [consumer_mode](consumer_mode.md)
- [test_consumer_mode](test_consumer_mode.md)
- [test_consumer_mode_safety](test_consumer_mode_safety.md)
- [test_consumer_mode_shapes](test_consumer_mode_shapes.md)
- [test_consumer_hook_step](test_consumer_hook_step.md)
- [test_consumer_setup_bytes](test_consumer_setup_bytes.md)
- [test_consumer_update_wiring](test_consumer_update_wiring.md)
- [test_consumer_mode_mutation](test_consumer_mode_mutation.md)
- [cm_thin_carrier_delivery](cm_thin_carrier_delivery.md)
- [cm_thin_carrier_delivery_mutation_test](cm_thin_carrier_delivery_mutation_test.md)
- [prove_thin_carrier_matrix](prove_thin_carrier_matrix.md)
- [carrier_generate](carrier_generate.md)
- [context_mode](context_mode.md)
- [thin_tree_matrix](thin_tree_matrix.md)
- [test_carrier_generate](test_carrier_generate.md)
- [test_carrier_generate_interrupt](test_carrier_generate_interrupt.md)
- [carrier_fuzz_runner](carrier_fuzz_runner.md)

| Document | Purpose |
| --- | --- |
| [cm_pi_required_extensions_present_mutation_test](cm_pi_required_extensions_present_mutation_test.md) | script guide |
| [cm_unmerged_have_prs_mutation_test](cm_unmerged_have_prs_mutation_test.md) | script guide |
| [verify_unmerged_have_prs](verify_unmerged_have_prs.md) | script guide |
| [agent_ext_hooks_config.md](agent_ext_hooks_config.md) | script guide |
| [cm_covenant_114_303_propagation.md](cm_covenant_114_303_propagation.md) | script guide |
| [cm_covenant_114_303_propagation_mutation_test.md](cm_covenant_114_303_propagation_mutation_test.md) | script guide |
| [apply_custody_schema.md](apply_custody_schema.md) | doc |
| [cm_status_custody_sweep.md](cm_status_custody_sweep.md) | doc |
| [custody_sweep_mutation_test.md](custody_sweep_mutation_test.md) | doc |
| [custody_schema.md](custody_schema.md) | script guide |

## Documentation-integrity gates added 2026-12-07 (§11.4.227(A) deferral retirement)

These five implement previously-DEFERRED gate names, each with its paired §1.1
mutation test and its shared ratchet library. They are listed here so that
§11.4.212 reachability holds for every one of them.

| Guide | Role |
| --- | --- |
| [cm_commit_docs_exists.md](cm_commit_docs_exists.md) | script guide |
| [cm_commit_docs_exists_mutation_test.md](cm_commit_docs_exists_mutation_test.md) | script guide |
| [cm_doc_color_grouping_discipline.md](cm_doc_color_grouping_discipline.md) | script guide |
| [cm_doc_color_grouping_discipline_mutation_test.md](cm_doc_color_grouping_discipline_mutation_test.md) | script guide |
| [cm_extracted_tool_documented_and_tested.md](cm_extracted_tool_documented_and_tested.md) | script guide |
| [cm_extracted_tool_documented_and_tested_mutation_test.md](cm_extracted_tool_documented_and_tested_mutation_test.md) | script guide |
| [cm_design_doc_provenance_markers.md](cm_design_doc_provenance_markers.md) | script guide |
| [cm_design_doc_provenance_markers_mutation_test.md](cm_design_doc_provenance_markers_mutation_test.md) | script guide |
| [cm_state_tracker_mirror.md](cm_state_tracker_mirror.md) | script guide |
| [cm_state_tracker_mirror_mutation_test.md](cm_state_tracker_mirror_mutation_test.md) | script guide |
| [lib_invariant_ratchet.md](lib_invariant_ratchet.md) | script guide |

<!-- gen-scripts-docs-index:begin — generated by scripts/testing/gen_scripts_docs_index.py --write; do not edit by hand -->
## Complete index — guides not listed by area above

These 263 guide(s) are not linked by the curated area sections above.
They are listed here so that no guide under `docs/scripts/` is an orphan (§11.4.212).
Each row is this directory's own file listing, and each description is the first
sentence of that guide's own `## Overview`. To change a row, change its guide, or add
it to a curated section — never edit this block.

| Guide | Overview — first sentence of the guide's own `## Overview` |
| --- | --- |
| [`anchor_block_scan`](anchor_block_scan.md) | The single anchor-link-block extractor for §11.4.227(B). |
| [`apply_pi_render_budget`](apply_pi_render_budget.md) | Pi was killed twice by its own render cost. |
| [`canon_census`](canon_census.md) | _no `## Overview` heading in this guide_ |
| [`check_upstream_fork_register`](check_upstream_fork_register.md) | Checks the third-party candidate register (`docs/third_party/upstream_fork_register.md`) and the machine fork register (`docs/dependencies/upstream_forks.tsv`) … |
| [`checker_test_entry`](checker_test_entry.md) | A test-only entry point for `scripts/upstream_forks/check_upstream_fork_register.py`. |
| [`cm_action_prefix_system`](cm_action_prefix_system.md) | Asserts that the §11.4.140 action-prefix system is real: `actions/registry.yaml` declares at least one action in its `actions:` section, every action block … |
| [`cm_action_prefix_system_mutation_test`](cm_action_prefix_system_mutation_test.md) | The paired §1.1 mutation test for `scripts/gates/cm_action_prefix_system.sh`. |
| [`cm_af_integration_status_docs`](cm_af_integration_status_docs.md) | §11.4.45 requires every non-trivial domain integration to carry a `docs/<domain>/<integration>/Status.md` with the §11.4.44 revision header, the closed status … |
| [`cm_anchor_block_integrity`](cm_anchor_block_integrity.md) | Implements the `CM-ANCHOR-BLOCK-INTEGRITY` gate named by §11.4.227(B). |
| [`cm_anchor_block_integrity_mutation_test`](cm_anchor_block_integrity_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_anchor_block_integrity.sh` (§11.4.227). |
| [`cm_antimess_control_data_plane_split`](cm_antimess_control_data_plane_split.md) | `CM-ANTIMESS-CONTROL-DATA-PLANE-SPLIT` enforces §11.4.233(F): the control plane detects and reconciles state and **never performs the data-plane work**. |
| [`cm_antimess_invariant_catalogue`](cm_antimess_invariant_catalogue.md) | `CM-ANTIMESS-INVARIANT-CATALOGUE` enforces §11.4.233(A): the anti-mess invariant catalogue (`config/antimess_invariants.tsv`) must be a REAL inventory, not … |
| [`cm_antimess_level_triggered_loop`](cm_antimess_level_triggered_loop.md) | Asserts the §11.4.233 anti-mess control plane is LEVEL-TRIGGERED rather than edge-triggered: one declared sweep registry … |
| [`cm_antimess_level_triggered_loop_mutation_test`](cm_antimess_level_triggered_loop_mutation_test.md) | Asserts the §11.4.233 anti-mess control plane is LEVEL-TRIGGERED rather than edge-triggered: one declared sweep registry … |
| [`cm_antimess_loop_is_a_guard`](cm_antimess_loop_is_a_guard.md) | `CM-ANTIMESS-LOOP-IS-A-GUARD` enforces §11.4.233(E) with §11.4.115(F)'s mechanical half: every catalogue-declared detector must name a **distinct, existing … |
| [`cm_antimess_reconcile_or_refuse`](cm_antimess_reconcile_or_refuse.md) | Asserts every catalogued anti-mess invariant carries a DECIDABLE reconcile-or-refuse disposition, so no drift is silently skipped because nobody decided who … |
| [`cm_antimess_reconcile_or_refuse_mutation_test`](cm_antimess_reconcile_or_refuse_mutation_test.md) | Asserts every catalogued anti-mess invariant carries a DECIDABLE reconcile-or-refuse disposition, so no drift is silently skipped because nobody decided who … |
| [`cm_antimess_saga_forward_no_loss`](cm_antimess_saga_forward_no_loss.md) | Asserts no declared real-tree reconciler resolves a partially-applied state by DISCARDING the divergent side. |
| [`cm_antimess_saga_forward_no_loss_mutation_test`](cm_antimess_saga_forward_no_loss_mutation_test.md) | Asserts no declared real-tree reconciler resolves a partially-applied state by DISCARDING the divergent side. |
| [`cm_binding_doc_in_repo`](cm_binding_doc_in_repo.md) | The `CM-BINDING-DOC-IN-REPO` gate for **§11.4.215**. |
| [`cm_binding_doc_in_repo_mutation_test`](cm_binding_doc_in_repo_mutation_test.md) | Paired §1.1 mutation test for the `CM-BINDING-DOC-IN-REPO` gate (§11.4.215). |
| [`cm_blocked_unblock_choices`](cm_blocked_unblock_choices.md) | Asserts every `**Status:** Operator-blocked` item in `docs/Issues.md` hands the operator a DECIDABLE question rather than a dead end: the four sub-facts WHAT / … |
| [`cm_blocked_unblock_choices_mutation_test`](cm_blocked_unblock_choices_mutation_test.md) | Asserts every `**Status:** Operator-blocked` item in `docs/Issues.md` hands the operator a DECIDABLE question rather than a dead end: the four sub-facts WHAT / … |
| [`cm_canonical_mirror_body_lockstep`](cm_canonical_mirror_body_lockstep.md) | `CM-CANONICAL-MIRROR-BODY-LOCKSTEP` asserts §11.4.230's own gate contract, including its two golden-BAD fixtures that "pass every existing gate today": (i) a … |
| [`cm_capability_matrix_present_and_in_sync`](cm_capability_matrix_present_and_in_sync.md) | `CM-CAPABILITY-MATRIX-PRESENT-AND-IN-SYNC` — §11.4.254(B)/(C). §11.4.254(C) requires one capability matrix declaring, per component, boot-time invariants … |
| [`cm_carrier_script_classes`](cm_carrier_script_classes.md) | Checks that every tracked file that names a governance carrier (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`, `QWEN.md`) by literal name, or by bare name next to … |
| [`cm_carrier_script_classes_mutation_test`](cm_carrier_script_classes_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_carrier_script_classes.sh`. |
| [`cm_claim_reality_ledger_complete`](cm_claim_reality_ledger_complete.md) | every capability advertised on the declared advertised surface (the README badge row, minus `config/static_badges.list`) resolves to exactly one … |
| [`cm_claim_reality_ledger_complete_mutation_test`](cm_claim_reality_ledger_complete_mutation_test.md) | Proves the gate is real: builds scratch roots that drop a row, add an orphan row, invent a bluff type, or point a challenge at a path that does not exist, plus … |
| [`cm_closure`](cm_closure.md) | `CM-CLOSURE` enforces §11.4.15's closed status vocabulary on a consuming project's trackers, and §11.4.19's atomic-closure rule. |
| [`cm_closure_vocab_type_aware`](cm_closure_vocab_type_aware.md) | The `CM-CLOSURE-VOCAB-TYPE-AWARE` gate for **§11.4.33**, which binds the §11.4.15 lifecycle Status to the §11.4.16 Type: a closed item's terminal word MUST … |
| [`cm_closure_vocab_type_aware_mutation_test`](cm_closure_vocab_type_aware_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_closure_vocab_type_aware.sh` (§11.4.33). |
| [`cm_code_index_agent_accessible`](cm_code_index_agent_accessible.md) | The `CM-CODE-INDEX-AGENT-ACCESSIBLE` gate for **§11.4.275(A)**. |
| [`cm_code_index_agent_accessible_mutation_test`](cm_code_index_agent_accessible_mutation_test.md) | Paired §1.1 mutation test for the `CM-CODE-INDEX-AGENT-ACCESSIBLE` gate (§11.4.275(A)). |
| [`cm_code_index_complete_before_ready`](cm_code_index_complete_before_ready.md) | Asserts that a code index is **complete before it is called ready**. §11.4.275(C): an index is ready only when its pending work is zero, its state reports … |
| [`cm_codegraph_bulk_by_backlog`](cm_codegraph_bulk_by_backlog.md) | Asserts that the CodeGraph launcher classifies a `sync` as **BULK by its pending backlog** — never by a stored-row count — and takes the conservative … |
| [`cm_codegraph_wired`](cm_codegraph_wired.md) | Implements **CM-CODEGRAPH-WIRED** (§11.4.78 / §11.4.80(5)): the structural CodeGraph index is reachable by an agent as a registered MCP tool through the … |
| [`cm_commit_push_always_unblocked`](cm_commit_push_always_unblocked.md) | §11.4.234 records a measured incident: a consumer wired its whole local gate suite as a git `pre-push` hook, so routine pushes took minutes and one failing … |
| [`cm_constitution_extensions_auto_wired`](cm_constitution_extensions_auto_wired.md) | Implements **CM-CONSTITUTION-EXTENSIONS-AUTO-WIRED** (§11.4.228(D), with §11.4.177): every detected agent platform's skill surface exposes each constitution … |
| [`cm_constitution_never_enables_llmctl`](cm_constitution_never_enables_llmctl.md) | The `CM-CONSTITUTION-NEVER-ENABLES-LLMCTL` gate for **§11.4.291(G)**. |
| [`cm_constitution_never_enables_llmctl_mutation_test`](cm_constitution_never_enables_llmctl_mutation_test.md) | Paired §1.1 mutation test for the `CM-CONSTITUTION-NEVER-ENABLES-LLMCTL` gate (§11.4.291(G)). |
| [`cm_continuation_doc_insync`](cm_continuation_doc_insync.md) | The `CM-CONTINUATION-DOC-INSYNC` gate for **§12.10** and the **§11.4.44** revision header. §12.10 requires a resumption document a fresh session can read to … |
| [`cm_continuation_doc_insync_mutation_test`](cm_continuation_doc_insync_mutation_test.md) | Paired §1.1 mutation test for the `CM-CONTINUATION-DOC-INSYNC` gate (§12.10). |
| [`cm_correlation_id_threaded_across_boundaries`](cm_correlation_id_threaded_across_boundaries.md) | The `CM-CORRELATION-ID-THREADED-ACROSS-BOUNDARIES` gate for **§11.4.260(B)(2)** (observability extension, 2026-08-20). |
| [`cm_crash_free_release_gate`](cm_crash_free_release_gate.md) | The `CM-CRASH-FREE-RELEASE-GATE` gate for **§11.4.260(B)(2)** (observability extension, 2026-08-20). |
| [`cm_cutting_edge_posture_always_on`](cm_cutting_edge_posture_always_on.md) | The `CM-CUTTING-EDGE-POSTURE-ALWAYS-ON` gate for **§11.4.260**. |
| [`cm_dedicated_hook_validation_script`](cm_dedicated_hook_validation_script.md) | The `CM-DEDICATED-HOOK-VALIDATION-SCRIPT` gate for **§11.4.234(A)**. |
| [`cm_dependency_pointer_preflight_fail_closed`](cm_dependency_pointer_preflight_fail_closed.md) | The `CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED` gate for **§11.4.233(G)**. |
| [`cm_dependency_pointer_preflight_fail_closed_mutation_test`](cm_dependency_pointer_preflight_fail_closed_mutation_test.md) | Paired §1.1 mutation test for `scripts/gates/cm_dependency_pointer_preflight_fail_closed.sh` (§11.4.233(G)). |
| [`cm_device_lock_deadlock_free`](cm_device_lock_deadlock_free.md) | the device lock breaks all four Coffman conditions on a synthetic two-device pool: a control-needle lease, all-or-nothing acquisition (a refused set takes … |
| [`cm_device_lock_deadlock_free_mutation_test`](cm_device_lock_deadlock_free_mutation_test.md) | Proves the gate is real: substitutes defective locks through `MT_DEVICELOCK_BIN`: one that takes the free member of a refused set, one that blocks before … |
| [`cm_dir_index_lists_every_doc`](cm_dir_index_lists_every_doc.md) | Checks that every README under `docs/` which claims "Index of every Markdown document under `docs/x/`" reaches every Markdown document of that subtree by a … |
| [`cm_discovery_channel_record_complete`](cm_discovery_channel_record_complete.md) | every record in `docs/requests/discovery_channel.jsonl` carries a discovery channel from the closed five-member set, a non-empty `should_have_been_caught_by` … |
| [`cm_discovery_channel_record_complete_mutation_test`](cm_discovery_channel_record_complete_mutation_test.md) | Proves the gate is real: writes scratch stores with an invented channel, a missing caught-by, a `none` with no justification, a producer recording its own … |
| [`cm_doc_integrity_validation`](cm_doc_integrity_validation.md) | The `CM-DOC-INTEGRITY-VALIDATION` gate for **§11.4.186**. §11.4.41 step 3 requires **zero conflict markers committed anywhere** after an integration, and a … |
| [`cm_doc_revision_header_present`](cm_doc_revision_header_present.md) | Enforces §11.4.44: every IN-scope tracked Markdown document carries a canonical `**Revision:** N` + `**Last modified:** <ISO-8601 Z>` header directly below its … |
| [`cm_doc_revision_header_present_mutation_test`](cm_doc_revision_header_present_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_doc_revision_header_present.sh` (§11.4.44). |
| [`cm_evidence_record_field_set_complete`](cm_evidence_record_field_set_complete.md) | Asserts **§11.4.268(A)/(C)** and **§11.4.115(F)**: an accepted evidence record must carry the complete field set that makes a verdict machine-checkable — … |
| [`cm_evidence_recorder_reconciled`](cm_evidence_recorder_reconciled.md) | Asserts **§11.4.115(F)(2)** and **§11.4.268**: a GREEN verdict is proof only when it pairs a **prior RED on a different artifact fingerprint** (the fix was … |
| [`cm_extension_catalog_documented`](cm_extension_catalog_documented.md) | Implements the `CM-EXTENSION-CATALOG-DOCUMENTED` gate named by §11.4.228(C). |
| [`cm_extension_catalog_documented_mutation_test`](cm_extension_catalog_documented_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_extension_catalog_documented.sh` (§11.4.228). |
| [`cm_extension_declaration_complete`](cm_extension_declaration_complete.md) | `CM-EXTENSION-DECLARATION-COMPLETE` makes the extension declaration **enforceable**. |
| [`cm_extension_declaration_complete_mutation_test`](cm_extension_declaration_complete_mutation_test.md) | `CM-EXTENSION-DECLARATION-COMPLETE` claims three drift directions and one control-needle rule. |
| [`cm_fixed_column_alignment`](cm_fixed_column_alignment.md) | §11.4.19 requires the CLOSED tracker to mirror the OPEN tracker along the same lifecycle axes. |
| [`cm_fixed_summary_sync`](cm_fixed_summary_sync.md) | §11.4.53 makes `docs/Fixed_Summary.md` the symmetric short-form summary of `docs/Fixed.md`, regenerated whenever `Fixed.md` changes, with HTML + PDF exports … |
| [`cm_flaky_test_quarantine_wired`](cm_flaky_test_quarantine_wired.md) | The `CM-FLAKY-TEST-QUARANTINE-WIRED` gate for **§11.4.248(A)**. |
| [`cm_gate_mutation_class`](cm_gate_mutation_class.md) | `CM-GATE-MUTATION-CLASS` answers one question per gate: **when the paired mutation test fails the gate, what did the mutation actually change?** |
| [`cm_gate_mutation_class_mutation_test`](cm_gate_mutation_class_mutation_test.md) | Proves `cm_gate_mutation_class.sh` is load-bearing: that it detects a mutation test which never leaves the artefact, **and that such a pair cannot be smuggled … |
| [`cm_gate_reconciled_not_fake_passed`](cm_gate_reconciled_not_fake_passed.md) | §11.4.227(A) refuses silent gate debt: every `CM-*` gate named in the corpus is EITHER implemented OR covered by a registered deferral row. |
| [`cm_gemini_md_lockstep`](cm_gemini_md_lockstep.md) | Implements the `CM-GEMINI-MD-LOCKSTEP` gate named by §11.4.157. |
| [`cm_gemini_md_lockstep_mutation_test`](cm_gemini_md_lockstep_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_gemini_md_lockstep.sh` (§11.4.157). |
| [`cm_generated_artifacts_single_writer`](cm_generated_artifacts_single_writer.md) | Six of the eight most-churned committed files in this repository are build derivatives: the same build output born, changed and re-committed 9–14 separate … |
| [`cm_generated_artifacts_single_writer_mutation_test`](cm_generated_artifacts_single_writer_mutation_test.md) | The §1.1 paired mutation test for `CM-GENERATED-ARTIFACTS-SINGLE-WRITER`. |
| [`cm_git_hooks_install_script`](cm_git_hooks_install_script.md) | `CM-GIT-HOOKS-INSTALL-SCRIPT` asserts the prerequisite both §11.4.164 and §11.4.234(D) assume: that ONE trusted, safe hook installer exists and that both … |
| [`cm_git_hooks_install_script_mutation_test`](cm_git_hooks_install_script_mutation_test.md) | Paired §1.1 mutation suite for `CM-GIT-HOOKS-INSTALL-SCRIPT` (§11.4.164). §1.1 forbids a gate that cannot fail and §11.4.115(F) forbids trusting a guard never … |
| [`cm_git_hooks_source_dir`](cm_git_hooks_source_dir.md) | The `CM-GIT-HOOKS-SOURCE-DIR` gate for **§11.4.75** ("Mechanical Enforcement Without Exception"). |
| [`cm_gitignore_precommit_audit`](cm_gitignore_precommit_audit.md) | §11.4.30 requires every module, submodule, service and application to ship a proper `.gitignore`, and states the load-bearing invariant verbatim: *"ignore-line … |
| [`cm_guard_verdict_machine_written`](cm_guard_verdict_machine_written.md) | Asserts **§11.4.115(F)** at the structural layer: a verdict must be written by the harness and a hand-written verdict must be **impossible**, not merely … |
| [`cm_handoff_resumption_prompt_present`](cm_handoff_resumption_prompt_present.md) | Asserts that the continuation document carries a **runnable** resumption prompt: a resumption/handoff section heading, at least one fenced code block inside … |
| [`cm_handoff_resumption_prompt_present_mutation_test`](cm_handoff_resumption_prompt_present_mutation_test.md) | The paired §1.1 mutation test for `scripts/gates/cm_handoff_resumption_prompt_present.sh`. |
| [`cm_hooks_never_block_push`](cm_hooks_never_block_push.md) | The `CM-HOOKS-NEVER-BLOCK-PUSH` gate for **§11.4.234(B)**. |
| [`cm_host_limits_derived`](cm_host_limits_derived.md) | _no `## Overview` heading in this guide_ |
| [`cm_human_readable_description`](cm_human_readable_description.md) | Every workable-item heading in `docs/Issues.md` / `docs/Fixed.md` must carry a human-readable title: the identifier names the item, the title states what it is … |
| [`cm_human_readable_description_mutation_test`](cm_human_readable_description_mutation_test.md) | The paired §1.1 mutation test for `cm_human_readable_description`: it mutates the CONDITION the gate asserts, on scratch fixtures under a temp root, and … |
| [`cm_idempotency_db_level_unique_guard`](cm_idempotency_db_level_unique_guard.md) | `CM-IDEMPOTENCY-DB-LEVEL-UNIQUE-GUARD` — §11.4.253. §11.4.253 requires the dedup of a retryable write at the lowest durable layer — a DATABASE uniqueness … |
| [`cm_install_upstreams_on_clone`](cm_install_upstreams_on_clone.md) | The `CM-INSTALL-UPSTREAMS-ON-CLONE` gate for **§11.4.36**. |
| [`cm_install_upstreams_on_clone_mutation_test`](cm_install_upstreams_on_clone_mutation_test.md) | The paired §1.1 meta-test for `cm_install_upstreams_on_clone.sh` (`CM-INSTALL-UPSTREAMS-ON-CLONE`, §11.4.36). |
| [`cm_issues_summary_sync`](cm_issues_summary_sync.md) | §11.4.12 makes `Issues_Summary.md` an always-sync companion of `Issues.md` with its HTML and PDF exports travelling alongside it. |
| [`cm_item_history_append_only`](cm_item_history_append_only.md) | The `CM-ITEM-HISTORY-APPEND-ONLY` gate. |
| [`cm_item_history_append_only_mutation_test`](cm_item_history_append_only_mutation_test.md) | The paired **§1.1** meta-test for [`cm_item_history_append_only.sh`](cm_item_history_append_only.md) — the `CM-ITEM-HISTORY-APPEND-ONLY` gate. |
| [`cm_item_integrity_status_type_id`](cm_item_integrity_status_type_id.md) | Implements **CM-ITEM-INTEGRITY-STATUS-TYPE-ID** (§11.4.15, §11.4.16, §11.4.33, §11.4.54): every row of the workable-items store carries a well-formed unique … |
| [`cm_item_obsolete_details`](cm_item_obsolete_details.md) | §11.4.90 closes the tracker vocabulary with `Obsolete (→ Fixed.md)` and names this gate verbatim: *"`CM-ITEM-OBsolete-DETAILS` (every `Obsolete` heading … |
| [`cm_item_operator_blocked_details`](cm_item_operator_blocked_details.md) | The `CM-ITEM-OPERATOR-BLOCKED-DETAILS` gate for **§11.4.21**, which makes `Operator-blocked` a last-resort status carrying a four-part exhaustion audit on the … |
| [`cm_item_operator_blocked_details_mutation_test`](cm_item_operator_blocked_details_mutation_test.md) | The paired §1.1 mutation test for `cm_item_operator_blocked_details.sh` (`CM-ITEM-OPERATOR-BLOCKED-DETAILS`, §11.4.21). |
| [`cm_item_reopened_details`](cm_item_reopened_details.md) | The `CM-ITEM-REOPENED-DETAILS` gate for **§11.4.34**, which requires that a `Reopened` item says WHO reopened it and WHY — without it, reopen-thrash cannot be … |
| [`cm_item_reopened_details_mutation_test`](cm_item_reopened_details_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_item_reopened_details.sh` (§11.4.34). |
| [`cm_item_type_tracking`](cm_item_type_tracking.md) | The `CM-ITEM-TYPE-TRACKING` gate for **§11.4.16**, which requires that every active item in a project's Issues file carries a `**Type:**` line within eight … |
| [`cm_item_type_tracking_mutation_test`](cm_item_type_tracking_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_item_type_tracking.sh` (§11.4.16). |
| [`cm_live_evidence_has_real_target_fields`](cm_live_evidence_has_real_target_fields.md) | Asserts **§11.4.289(D)**: a record labelled **live** must carry machine fields proving a **real target** — the artifact fingerprint read from the target, the … |
| [`cm_llmctl_only_acquisition`](cm_llmctl_only_acquisition.md) | Implements **CM-LLMCTL-ONLY-ACQUISITION** (§11.4.277(C)): models are acquired and run only through the vendored llmctl, never through an ad-hoc … |
| [`cm_lumen_scoped_fresh`](cm_lumen_scoped_fresh.md) | Asserts that the semantic (Lumen) index **scope** is *generated* from the same class source as the structural scope and is *fresh* — i.e. the tracked ignore … |
| [`cm_mandatory_helixtranslate_pipeline`](cm_mandatory_helixtranslate_pipeline.md) | §11.4.255 makes the canonical pipeline the ONLY producer of a translated string and names `scripts/translation/translate-pipeline.sh` as its landed location. |
| [`cm_mandatory_helixtranslate_pipeline_mutation_test`](cm_mandatory_helixtranslate_pipeline_mutation_test.md) | The paired §1.1 proof for `CM-MANDATORY-HELIXTRANSLATE-PIPELINE`: it demonstrates that the gate is genuinely load-bearing, not decoration. |
| [`cm_mandatory_translation_review`](cm_mandatory_translation_review.md) | §11.4.256 requires every translated artifact to be independently reviewed before it ships, with a STRICT machine-readable PASS/FAIL verdict, and it makes the … |
| [`cm_mandatory_translation_review_mutation_test`](cm_mandatory_translation_review_mutation_test.md) | The paired §1.1 proof for `CM-MANDATORY-TRANSLATION-REVIEW`: it demonstrates that the gate is genuinely load-bearing, not decoration. |
| [`cm_multitrack_autoinstall_wired`](cm_multitrack_autoinstall_wired.md) | Asserts that the multi-track auto-install is **wired into the constitution-pull seam**, not merely present: the installer exists, is executable and parses … |
| [`cm_multitrack_autoinstall_wired_mutation_test`](cm_multitrack_autoinstall_wired_mutation_test.md) | The paired §1.1 mutation test for `scripts/gates/cm_multitrack_autoinstall_wired.sh`. |
| [`cm_multitrack_bind_on_start`](cm_multitrack_bind_on_start.md) | `CM-MULTITRACK-BIND-ON-START` for **§11.4.187(4)** / **§11.4.196(F)**. |
| [`cm_multitrack_bind_on_start_mutation_test`](cm_multitrack_bind_on_start_mutation_test.md) | §1.1 paired mutation test for `cm_multitrack_bind_on_start.sh`. |
| [`cm_multitrack_bootstrap_idempotent`](cm_multitrack_bootstrap_idempotent.md) | `CM-MULTITRACK-BOOTSTRAP-IDEMPOTENT` for **§11.4.187(4)**. |
| [`cm_multitrack_bootstrap_idempotent_mutation_test`](cm_multitrack_bootstrap_idempotent_mutation_test.md) | §1.1 paired mutation test for `cm_multitrack_bootstrap_idempotent.sh`. |
| [`cm_multitrack_fallback_monitor`](cm_multitrack_fallback_monitor.md) | `CM-MULTITRACK-FALLBACK-MONITOR` for **§11.4.187(2)** / **§11.4.196(B)**. |
| [`cm_multitrack_fallback_monitor_mutation_test`](cm_multitrack_fallback_monitor_mutation_test.md) | §1.1 paired mutation test for `cm_multitrack_fallback_monitor.sh`. |
| [`cm_multitrack_headless_spawn`](cm_multitrack_headless_spawn.md) | `CM-MULTITRACK-HEADLESS-SPAWN` for **§11.4.187(1)(2)** (automatic multi-track ruler orchestration). |
| [`cm_multitrack_headless_spawn_mutation_test`](cm_multitrack_headless_spawn_mutation_test.md) | §1.1 paired mutation test for `cm_multitrack_headless_spawn.sh`. |
| [`cm_multitrack_ruler_supervisor`](cm_multitrack_ruler_supervisor.md) | `CM-MULTITRACK-RULER-SUPERVISOR` for **§11.4.187(3)** / **§11.4.147** / **§11.4.180**. |
| [`cm_multitrack_ruler_supervisor_mutation_test`](cm_multitrack_ruler_supervisor_mutation_test.md) | §1.1 paired mutation test for `cm_multitrack_ruler_supervisor.sh`. |
| [`cm_no_active_ci`](cm_no_active_ci.md) | Implements the `CM-NO-ACTIVE-CI` gate named by §11.4.156. |
| [`cm_no_active_ci_mutation_test`](cm_no_active_ci_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_no_active_ci.sh` (§11.4.156). |
| [`cm_no_byte_identical_fork`](cm_no_byte_identical_fork.md) | §11.4.251 forbids maintaining the same code as two near-identical copies that differ only in configuration, in place of ONE code copy plus a role-as-data-pack. |
| [`cm_no_byte_identical_fork_mutation_test`](cm_no_byte_identical_fork_mutation_test.md) | The paired §1.1 proof for `CM-NO-BYTE-IDENTICAL-FORK`: it demonstrates that the gate is genuinely load-bearing, not decoration. |
| [`cm_no_force_push_absolute`](cm_no_force_push_absolute.md) | `CM-NO-FORCE-PUSH-ABSOLUTE` closes the two ways §11.4.113's absolute ban on force-pushing can be lost without anyone noticing: the interactive intercept … |
| [`cm_no_force_push_absolute_mutation_test`](cm_no_force_push_absolute_mutation_test.md) | Paired §1.1 mutation suite for `CM-NO-FORCE-PUSH-ABSOLUTE` (§11.4.113). §1.1 forbids a gate that cannot fail and §11.4.115(F) forbids trusting a guard never … |
| [`cm_no_gate_lost_on_hook_disconnect`](cm_no_gate_lost_on_hook_disconnect.md) | The `CM-NO-GATE-LOST-ON-HOOK-DISCONNECT` gate for **§11.4.234(C)**. |
| [`cm_own_mirror_set_excludes`](cm_own_mirror_set_excludes.md) | The `CM-OWN-MIRROR-SET-EXCLUDES` gate. |
| [`cm_own_mirror_set_excludes_mutation_test`](cm_own_mirror_set_excludes_mutation_test.md) | The paired §1.1 meta-test for `cm_own_mirror_set_excludes.sh` (`CM-OWN-MIRROR-SET-EXCLUDES`). |
| [`cm_owned_submodule_layout`](cm_owned_submodule_layout.md) | `CM-OWNED-SUBMODULE-LAYOUT` enforces §11.4.28(C): every dependency consumed lives at `<root>/<name>/` or `<root>/submodules/<name>/`. |
| [`cm_procedures_docs_present`](cm_procedures_docs_present.md) | Asserts the tracked-item procedure document SET before anything asserts its column alignment: `docs/Issues.md`, `docs/Issues_Summary.md`, `docs/Fixed.md` … |
| [`cm_procedures_docs_present_mutation_test`](cm_procedures_docs_present_mutation_test.md) | The paired §1.1 mutation test for `scripts/gates/cm_procedures_docs_present.sh`. |
| [`cm_process_ownership_verified`](cm_process_ownership_verified.md) | `CM-PROCESS-OWNERSHIP-VERIFIED` keeps the RB-02 footgun fixed. §11.4.196(D) records the FACT: a host-budget guard using a bare `pgrep -f` "false-REFUSED EVERY … |
| [`cm_process_ownership_verified_mutation_test`](cm_process_ownership_verified_mutation_test.md) | Paired §1.1 mutation suite for `CM-PROCESS-OWNERSHIP-VERIFIED` (§11.4.196(D)). §1.1 forbids a gate that cannot fail and §11.4.115(F) forbids trusting a guard … |
| [`cm_production_readiness_gauge`](cm_production_readiness_gauge.md) | Makes one sentence of §11.4.259 mechanical: |
| [`cm_production_readiness_gauge_mutation_test`](cm_production_readiness_gauge_mutation_test.md) | Proves `CM-PRODUCTION-READINESS-GAUGE` is load-bearing (§1.1). |
| [`cm_production_readiness_tracker_present`](cm_production_readiness_tracker_present.md) | The `CM-PRODUCTION-READINESS-TRACKER-PRESENT` gate for **§11.4.260**. |
| [`cm_production_readiness_tracker_present_mutation_test`](cm_production_readiness_tracker_present_mutation_test.md) | The paired §1.1 meta-test for `cm_production_readiness_tracker_present.sh` (`CM-PRODUCTION-READINESS-TRACKER-PRESENT`, §11.4.260). §11.4.260 mandates a … |
| [`cm_protected_regression_spec_gate`](cm_protected_regression_spec_gate.md) | The `CM-PROTECTED-REGRESSION-SPEC-GATE` gate for **§11.4.248(B)**. |
| [`cm_qa_build_cadence_declared`](cm_qa_build_cadence_declared.md) | `CM-QA-BUILD-CADENCE-DECLARED` — §11.4.230(D.3). |
| [`cm_readme_doc_link_freshness`](cm_readme_doc_link_freshness.md) | §11.4.57 makes the README's `Tracked-Items + Status Documents` table a pointer whose revision and last-modified columns are read out of each target document's … |
| [`cm_readme_doc_link_rows_complete`](cm_readme_doc_link_rows_complete.md) | The `CM-README-DOC-LINK-ROWS-COMPLETE` gate for **§11.4.57**, which mandates a README section whose heading contains the literal `Tracked-Items`, rendering a … |
| [`cm_readme_doc_link_rows_complete_mutation_test`](cm_readme_doc_link_rows_complete_mutation_test.md) | The paired §1.1 mutation test for `cm_readme_doc_link_rows_complete.sh` (`CM-README-DOC-LINK-ROWS-COMPLETE`, §11.4.57). |
| [`cm_readme_export_sync`](cm_readme_export_sync.md) | §11.4.59 makes `README.md` a §11.4.12-class always-sync document whose HTML and PDF exports refresh on every update, and names mtime parity as the enforced … |
| [`cm_regression_guard_registered`](cm_regression_guard_registered.md) | Asserts **§11.4.146(D3) LINK 3** of the status-custody chain: a registered guard must be an **executable** artefact that has actually **emitted a verdict**. |
| [`cm_release_toggle_tracked_expiry`](cm_release_toggle_tracked_expiry.md) | every release toggle declared in `config/release_toggles.tsv` carries a tracked removal item that resolves in the workable-items tracker, an unexpired ISO-8601 … |
| [`cm_release_toggle_tracked_expiry_mutation_test`](cm_release_toggle_tracked_expiry_mutation_test.md) | Proves the gate is real: builds scratch registries with no expiry, an elapsed expiry, an unknown removal item, an unresolvable location, and a lowercase-kebab … |
| [`cm_reproduction_record_before_fix`](cm_reproduction_record_before_fix.md) | `CM-REPRODUCTION-RECORD-BEFORE-FIX` — §11.4.292(C) / §11.4.294(A)(C)(E). |
| [`cm_request_capture_hook_wired`](cm_request_capture_hook_wired.md) | Asserts that the zero-loss prompt intake is **mechanically wired**: `.claude/settings.json` declares a `UserPromptSubmit` hook, the command it runs resolves to … |
| [`cm_request_capture_hook_wired_mutation_test`](cm_request_capture_hook_wired_mutation_test.md) | The paired §1.1 mutation test for `scripts/gates/cm_request_capture_hook_wired.sh`. |
| [`cm_request_history_doc_present`](cm_request_history_doc_present.md) | The `CM-REQUEST-HISTORY-DOC-PRESENT` gate for **§11.4.208**. |
| [`cm_request_history_doc_present_mutation_test`](cm_request_history_doc_present_mutation_test.md) | The paired §1.1 meta-test for `cm_request_history_doc_present.sh` (`CM-REQUEST-HISTORY-DOC-PRESENT`, §11.4.208). §11.4.208 mandates a document with a fixed … |
| [`cm_resolve_by_name_not_index`](cm_resolve_by_name_not_index.md) | The `CM-RESOLVE-BY-NAME-NOT-INDEX` gate for **§11.4.111**: a target is resolved by its STABLE NAME (serial, UUID, stable id), never by its position in an … |
| [`cm_resolve_by_name_not_index_mutation_test`](cm_resolve_by_name_not_index_mutation_test.md) | The paired §1.1 mutation test for `cm_resolve_by_name_not_index.sh` (`CM-RESOLVE-BY-NAME-NOT-INDEX`, §11.4.111). |
| [`cm_review_finding_class_recorded`](cm_review_finding_class_recorded.md) | `CM-REVIEW-FINDING-CLASS-RECORDED` — §11.4.235(D). §11.4.235(D) makes the build-eligibility split decidable only through a recorded `finding_layer` from the … |
| [`cm_safe_rm_protected_list_equals_guard`](cm_safe_rm_protected_list_equals_guard.md) | `CM-SAFE-RM-PROTECTED-LIST-EQUALS-GUARD` makes mechanical the check §11.4.287 states in one sentence: "The guard's built-in home-children set is aligned with … |
| [`cm_safe_rm_protected_list_equals_guard_mutation_test`](cm_safe_rm_protected_list_equals_guard_mutation_test.md) | Paired §1.1 mutation suite for `CM-SAFE-RM-PROTECTED-LIST-EQUALS-GUARD` (§11.4.287). §1.1 forbids a gate that cannot fail and §11.4.115(F) forbids trusting a … |
| [`cm_script_target_shell_parseable`](cm_script_target_shell_parseable.md) | The `CM-SCRIPT-TARGET-SHELL-PARSEABLE` gate for **§11.4.67** — the shell-script target-shell-parseability mandate. |
| [`cm_script_target_shell_parseable_mutation_test`](cm_script_target_shell_parseable_mutation_test.md) | The paired §1.1 meta-test for `cm_script_target_shell_parseable.sh` (`CM-SCRIPT-TARGET-SHELL-PARSEABLE`, §11.4.67). |
| [`cm_session_resumption_file_present`](cm_session_resumption_file_present.md) | §11.4.131 requires a STANDING session-resumption file so a fresh session resumes work from one committed artefact instead of re-deriving state; §12.10 names … |
| [`cm_session_resumption_file_present_mutation_test`](cm_session_resumption_file_present_mutation_test.md) | The paired §1.1 proof for `CM-SESSION-RESUMPTION-FILE-PRESENT`: it demonstrates that the gate is genuinely load-bearing, not decoration. |
| [`cm_shell_exec_redirection_scoped`](cm_shell_exec_redirection_scoped.md) | The `CM-SHELL-EXEC-REDIRECTION-SCOPED` gate for **§11.4.67(6)**, which the anchor states verbatim: a command-less `exec` *"applies EVERY redirection on its … |
| [`cm_shell_exec_redirection_scoped_mutation_test`](cm_shell_exec_redirection_scoped_mutation_test.md) | The paired §1.1 mutation test for `cm_shell_exec_redirection_scoped.sh` (`CM-SHELL-EXEC-REDIRECTION-SCOPED`, §11.4.67(6)). |
| [`cm_skill_surface_budget`](cm_skill_surface_budget.md) | The named gate site of the skill-surface budget (§11.4.272(F)). |
| [`cm_skill_surface_budget_mutation_test`](cm_skill_surface_budget_mutation_test.md) | Paired §1.1 test of [cm_skill_surface_budget](cm_skill_surface_budget.md): seven verdict cases on scratch projects, then five mutants of the wrapper, each of … |
| [`cm_status_summary_exists_for_every_status`](cm_status_summary_exists_for_every_status.md) | The `CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS` gate for **§11.4.56**, which gives every integration `Status.md` a two-audience `Status_Summary.md` companion … |
| [`cm_status_summary_exists_for_every_status_mutation_test`](cm_status_summary_exists_for_every_status_mutation_test.md) | The §1.1 paired mutation test for `scripts/gates/cm_status_summary_exists_for_every_status.sh` (§11.4.56). |
| [`cm_status_summary_revision_header`](cm_status_summary_revision_header.md) | Every `docs/**/Status_Summary.md` must carry the §11.4.44 revision header — a `**Revision:** <int>` line and a `**Last modified:** <ISO-8601 UTC>` line — … |
| [`cm_status_summary_revision_header_mutation_test`](cm_status_summary_revision_header_mutation_test.md) | The paired §1.1 mutation test for `cm_status_summary_revision_header`: it mutates the CONDITION the gate asserts, on scratch fixtures under a temp root, and … |
| [`cm_status_summary_two_audience`](cm_status_summary_two_audience.md) | Every `docs/**/Status_Summary.md` must contain BOTH audience headings — `Page 1 … for the <team>` and `Page 2 … for software engineers` — with Page 1 first. |
| [`cm_status_summary_two_audience_mutation_test`](cm_status_summary_two_audience_mutation_test.md) | The paired §1.1 mutation test for `cm_status_summary_two_audience`: it mutates the CONDITION the gate asserts, on scratch fixtures under a temp root, and … |
| [`cm_summary_clarity_descriptions`](cm_summary_clarity_descriptions.md) | Every description cell of every item table in every `docs/**/*_Summary.md` must be a complete, human-readable one-liner. |
| [`cm_summary_clarity_descriptions_mutation_test`](cm_summary_clarity_descriptions_mutation_test.md) | The paired §1.1 mutation test for `cm_summary_clarity_descriptions`: it mutates the CONDITION the gate asserts, on scratch fixtures under a temp root, and … |
| [`cm_tracker_sync_idempotent`](cm_tracker_sync_idempotent.md) | Regenerating the trackers from the single-source-of-truth database TWICE must produce byte-identical output. |
| [`cm_tracker_sync_idempotent_mutation_test`](cm_tracker_sync_idempotent_mutation_test.md) | The paired §1.1 mutation test for `cm_tracker_sync_idempotent`: it mutates the CONDITION the gate asserts, on scratch fixtures under a temp root, and requires … |
| [`cm_universal_markdown_export_sync`](cm_universal_markdown_export_sync.md) | §11.4.65 requires every in-scope Markdown document to travel with its rendered siblings; §11.4.60 makes that a composite invariant measured by mtime: *"the … |
| [`cm_work_division_exclusive_claim`](cm_work_division_exclusive_claim.md) | the exactly-once claim registry admits one claimant per workable item, a same-track re-claim is idempotent, a second track is refused with EBUSY (3), and the … |
| [`cm_work_division_exclusive_claim_mutation_test`](cm_work_division_exclusive_claim_mutation_test.md) | Proves the gate is real: substitutes defective registries through `MT_CLAIM_BIN`: one that admits a second claimant, one that refuses the holder's own … |
| [`cm_work_track_binding_hook_main_default_tested`](cm_work_track_binding_hook_main_default_tested.md) | The `CM-WORK-TRACK-BINDING-HOOK-MAIN-DEFAULT-TESTED` gate for the **§11.4.191 amendment** relayed in **§11.4.288** (OWED-GATE-154). §11.4.288 makes `main` the … |
| [`cm_wrapper_stale_lock_auto_reap`](cm_wrapper_stale_lock_auto_reap.md) | `CM-WRAPPER-STALE-LOCK-AUTO-REAP` asserts the three properties that make an owner/checkout lock usable rather than a project-wide stall. §11.4.180 requires a … |
| [`cm_wrapper_stale_lock_auto_reap_mutation_test`](cm_wrapper_stale_lock_auto_reap_mutation_test.md) | Paired §1.1 mutation suite for `CM-WRAPPER-STALE-LOCK-AUTO-REAP` (§11.4.180). §1.1 forbids a gate that cannot fail and §11.4.115(F) forbids trusting a guard … |
| [`cm_zero_findings_sweep_selftest`](cm_zero_findings_sweep_selftest.md) | Runs `scripts/audit/zero_findings_sweep.sh --selftest` and FAILS if the sweep cannot distinguish a clean tree from a dirty one. |
| [`component_amendment_log`](component_amendment_log.md) | `scripts/amendment_log/` holds one tool and its tests. |
| [`component_bench`](component_bench.md) | `scripts/bench/` holds `retrieval_bench.py`, which measures three code-retrieval routes on a repository for a fixed set of questions: (a) `rg` plus one full … |
| [`component_catalog_engine`](component_catalog_engine.md) | `scripts/catalog-engine/` is the universal test-catalog engine (BG-006). |
| [`component_charts_engine`](component_charts_engine.md) | `scripts/charts-engine/` generates a family of charts from a workable-items SQLite database (BG-004). |
| [`component_firebase`](component_firebase.md) | `scripts/firebase/review_round.sh` is the §11.4.47 Firebase data review pass. |
| [`component_host_limits`](component_host_limits.md) | `scripts/host_limits/` contains the scanner behind the `CM-HOST-LIMITS-DERIVED` gate. |
| [`component_net`](component_net.md) | `scripts/net/` supports CON-646: use HTTP/3 and Brotli only where an endpoint really supports them, and never let a missing optimisation break a request … |
| [`component_scheduled_work_engine`](component_scheduled_work_engine.md) | `scripts/scheduled-work-engine/` is a Go service that records background-queue work items and lets an agent, when a reminder fires, re-verify items that are … |
| [`component_toon`](component_toon.md) | `scripts/toon/` supports using TOON (Token-Oriented Object Notation) inside prompts, where fewer input tokens mean a cheaper request. |
| [`component_upstream_forks`](component_upstream_forks.md) | `scripts/upstream_forks/` renders and checks the third-party upstream register for §11.4.305 (fork, fix, contribute, return). |
| [`con015_census_jq_indirection_live`](con015_census_jq_indirection_live.md) | LIVE regression guard for **CON-015** (env census F-EC1): the gate env census disarmed a quoted region whenever the word `jq` appeared anywhere in the file, so … |
| [`con018_codegraph_guard_variable_subcommand_live`](con018_codegraph_guard_variable_subcommand_live.md) | A **LIVE regression guard** for CON-018. |
| [`con020_live_target`](con020_live_target.md) | A **live deployment target** of the shape §11.4.289(D) names: a real, long-lived process that owns a deployment root, installs an artifact into it on request … |
| [`con020_pretrap_window_probe`](con020_pretrap_window_probe.md) | The `--runtime-probe` consumer DATA for the **CON-020** custody pair. |
| [`con037_replica_for_symlink_escape_live`](con037_replica_for_symlink_escape_live.md) | The LIVE regression guard for CON-037. |
| [`con038_wiring_ledger_rollback_dir_preflight_live`](con038_wiring_ledger_rollback_dir_preflight_live.md) | The LIVE regression guard for CON-038. |
| [`con041_backup_refusal_leaves_no_state_live`](con041_backup_refusal_leaves_no_state_live.md) | The LIVE regression guard for CON-041. |
| [`con043_oracle_exclusions_nonregular_live`](con043_oracle_exclusions_nonregular_live.md) | LIVE regression guard for **CON-043** (round 2): the frozen-evidence exclusion check of `cm_oracle_strategy_named_and_independent.sh` treated ANY path that … |
| [`con044_oracle_basis_line_claim_live`](con044_oracle_basis_line_claim_live.md) | A **LIVE regression guard** for CON-044. |
| [`con066_census_jq_env_dump_live`](con066_census_jq_env_dump_live.md) | The LIVE regression guard for CON-066. |
| [`con078_carrier_immune_block_honest_live`](con078_carrier_immune_block_honest_live.md) | The LIVE regression guard for CON-078. |
| [`con100_env_gap_skip_not_fail_live`](con100_env_gap_skip_not_fail_live.md) | A **LIVE regression guard** for CON-100. |
| [`con111_faq_item10_states_shipped_live`](con111_faq_item10_states_shipped_live.md) | The LIVE regression guard for CON-111. |
| [`con118_persistent_launch_user_bus_live`](con118_persistent_launch_user_bus_live.md) | `scripts/custody/guards/con118_persistent_launch_user_bus_live.sh` — live guard / driver script |
| [`con119_unix_socket_path_live`](con119_unix_socket_path_live.md) | The LIVE regression guard for CON-119. |
| [`con120_select_sample_unparseable_tristate_live`](con120_select_sample_unparseable_tristate_live.md) | The LIVE regression guard for CON-120. |
| [`con144_env_census_blk_read_order_live`](con144_env_census_blk_read_order_live.md) | The LIVE regression guard for CON-144. |
| [`con450_safepath_census_summary_live`](con450_safepath_census_summary_live.md) | The LIVE regression guard for CON-450. |
| [`con171_runner_reused_partial_lock_live`](con171_runner_reused_partial_lock_live.md) | The LIVE regression guard for CON-171. |
| [`con176_runner_manifest_pins_launcher_live`](con176_runner_manifest_pins_launcher_live.md) | The LIVE regression guard for CON-176. |
| [`con313_engine_created_at_preserved_live`](con313_engine_created_at_preserved_live.md) | The LIVE regression guard for CON-313. |
| [`con009_replay_stop_mask_rows_live`](con009_replay_stop_mask_rows_live.md) | The LIVE regression guard for CON-009. |
| [`con443_pr_landing_drift_check_live`](con443_pr_landing_drift_check_live.md) | The LIVE regression guard for CON-443. |
| [`con647_prtracker_absent_fails_live`](con647_prtracker_absent_fails_live.md) | The LIVE regression guard for CON-647. |
| [`con146_stash_patch_canonical_live`](con146_stash_patch_canonical_live.md) | The LIVE regression guard for CON-146. |
| [`con147_dash_nproc_live`](con147_dash_nproc_live.md) | `scripts/custody/guards/con147_dash_nproc_live.sh` — live guard / driver script |
| [`con149_dash_echo_live`](con149_dash_echo_live.md) | `scripts/custody/guards/con149_dash_echo_live.sh` — live guard / driver script |
| [`con170_fkidx1_list_opener_count_live`](con170_fkidx1_list_opener_count_live.md) | The LIVE regression guard for CON-170. |
| [`con216_host_report_ps_failure_live`](con216_host_report_ps_failure_live.md) | The LIVE regression guard for CON-216. |
| [`con235_excl_lock_symlink_live`](con235_excl_lock_symlink_live.md) | LIVE regression guard for **CON-235**: `--accept-excluded-change` REPLACED a symlinked excluded-set lock (`config/full_suite_excluded.lock`) instead of … |
| [`con252_mermaid_assets_complete_live`](con252_mermaid_assets_complete_live.md) | The LIVE regression guard for CON-252. |
| [`con269_doc_reachability_index_live`](con269_doc_reachability_index_live.md) | The LIVE regression guard for CON-269. |
| [`con272_readme_fixed_cell_revisions_live`](con272_readme_fixed_cell_revisions_live.md) | The LIVE regression guard for CON-272. |
| [`con008_killpg_unrecorded_gitlink_limit_live`](con008_killpg_unrecorded_gitlink_limit_live.md) | The LIVE regression guard for CON-008. |
| [`con271_roadmap_item_token_rule_live`](con271_roadmap_item_token_rule_live.md) | The LIVE regression guard for CON-271. |
| [`con399_restore_plan_decision_recorded_live`](con399_restore_plan_decision_recorded_live.md) | The LIVE regression guard for CON-399. |
| [`con496_pr_delivery_declared_live`](con496_pr_delivery_declared_live.md) | The LIVE regression guard for CON-496. |
| [`docs_lane_item`](docs_lane_item.md) | `scripts/custody/guards/lib/docs_lane_item.sh` is the one implementation behind the docs-lane custody guards of CON-008, CON-252, CON-271 and CON-399. |
| [`con425_replace_ref_hides_secret_live`](con425_replace_ref_hides_secret_live.md) | The LIVE regression guard for **CON-425**: `scripts/security/history_secret_scan.sh` honoured `refs/replace/*`, so a repository carrying … |
| [`con428_secscan_readme_red_note_live`](con428_secscan_readme_red_note_live.md) | The LIVE regression guard for CON-428. |
| [`con438_caller_config_redirect_live`](con438_caller_config_redirect_live.md) | A **LIVE regression guard** for CON-438. |
| [`con488_consumer_section_counter_owned_live`](con488_consumer_section_counter_owned_live.md) | The LIVE regression guard for CON-488. |
| [`con497_selfconsumer_root_config_live`](con497_selfconsumer_root_config_live.md) | The LIVE regression guard for **CON-497**: `scripts/gates/cm_pr_delivery_account_name_free.sh` could not serve a repository that is its **own** consumer. |
| [`con631_env_census_ambient_read_live`](con631_env_census_ambient_read_live.md) | The LIVE regression guard for CON-631. |
| [`secret_canon_cases`](secret_canon_cases.md) | The shared case runner of the credential-primitive custody guards (CON-590, CON-591). |
| [`destructive_guard_payloads`](destructive_guard_payloads.md) | The shared payload runner of the destructive-path custody guards (CON-373, CON-674, CON-675). |
| [`con675_destructive_guard_stdin_device_live`](con675_destructive_guard_stdin_device_live.md) | The LIVE regression guard for CON-675: the §11.4.287 destructive-path guard allowed a shell whose script word names the stdin stream (`sh /dev/stdin`, P08). |
| [`con674_destructive_guard_home_guarded_expansion_live`](con674_destructive_guard_home_guarded_expansion_live.md) | The LIVE regression guard for CON-674: the §11.4.287 destructive-path guard allowed class H not firing when the delete uses `${HOME:?}`. |
| [`con673_gate_env_reads_routed_live`](con673_gate_env_reads_routed_live.md) | The LIVE regression guard for CON-673: the verdict-steering ambient environment reads of the gates were not routed through `cm_gate_env_set`, and CM-GATE-ENV-READS-ALLOWLISTED reported `uncovered=136`. |
| [`con653_git_env_census_member_live`](con653_git_env_census_member_live.md) | The LIVE regression guard for CON-653. |
| [`con652_full_suite_tree_ident_submodule_argv_live`](con652_full_suite_tree_ident_submodule_argv_live.md) | The LIVE regression guard for CON-652: `tree_ident` in `scripts/full_suite/run_full_suite.py` passed the `git submodule foreach` command as two argv entries, so every checkout with an initialised submodule read… |
| [`con591_secret_canon_identified_by_leet_heredoc_live`](con591_secret_canon_identified_by_leet_heredoc_live.md) | The LIVE regression guard for CON-591: the shared credential primitive `scripts/workable-items/secret_canon.py` missed secrets because an unquoted `IDENTIFIED BY` value, heredoc values and leet or rot13 key names… |
| [`con590_secret_canon_unlisted_tail_live`](con590_secret_canon_unlisted_tail_live.md) | The LIVE regression guard for CON-590: the shared credential primitive `scripts/workable-items/secret_canon.py` missed secrets because a credential key with an unlisted tail qualifier (`password_test`,… |
| [`con517_dryrun_id_dedup_unconfirmed_live`](con517_dryrun_id_dedup_unconfirmed_live.md) | The LIVE regression guard for CON-517. |
| [`con516_pushurl_readback_live`](con516_pushurl_readback_live.md) | The LIVE regression guard for CON-516. |
| [`con446_drift_checks_trusted_base_live`](con446_drift_checks_trusted_base_live.md) | The LIVE regression guard for CON-446. |
| [`con402_release_tag_git_env_live`](con402_release_tag_git_env_live.md) | The LIVE regression guard for CON-402. |
| [`con373_destructive_guard_sh_s_stdin_live`](con373_destructive_guard_sh_s_stdin_live.md) | The LIVE regression guard for CON-373: the §11.4.287 destructive-path guard allowed `sh -s foo` (code from stdin, P07). |
| [`con158_meta_test_tree_unchanged_live`](con158_meta_test_tree_unchanged_live.md) | The LIVE regression guard for CON-158. |
| [`con423_exact_match_deadlock_live`](con423_exact_match_deadlock_live.md) | The LIVE regression guard for CON-423. |
| [`con453_scanner_git_read_time_hiding_live`](con453_scanner_git_read_time_hiding_live.md) | The LIVE regression guard for CON-453 (the `S` half). |
| [`con585_scanner_noncommit_ref_live`](con585_scanner_noncommit_ref_live.md) | The LIVE regression guard for CON-585. |
| [`con586_scanner_logopts_narrowing_live`](con586_scanner_logopts_narrowing_live.md) | The LIVE regression guard for CON-586. |
| [`con589_scanner_config_single_source_live`](con589_scanner_config_single_source_live.md) | The LIVE regression guard for CON-589. |
| [`scanner_s_live`](scanner_s_live.md) | The one shared harness of the LIVE custody guards that drive `scripts/gitleaks/gitleaks_run_scan.sh` ("S") as a real bash process with the real pinned gitleaks against real throwaway git repositories (CON-453,… |
| [`gate_mutation_class_hint`](gate_mutation_class_hint.md) | Given one gate script and its paired `_mutation_test.sh`, report **what the mutation test's write targets are** and **whether they land on files the gate … |
| [`gate_name_boundary`](gate_name_boundary.md) | The one definition of where a `CM-*` gate name begins and ends (§11.4.227(A), §11.4.273). |
| [`gate_timing_report`](gate_timing_report.md) | A read-only report over the JSONL timing store the sweep (`scripts/verify-all-constitution-rules.sh`) writes. |
| [`gate_timing_store`](gate_timing_store.md) | `scripts/verify-all-constitution-rules.sh` (the §11.4.32 sweep) records one JSON line per executed check in an append-only store, and runs every check under a … |
| [`gate_verdict_mutants`](gate_verdict_mutants.md) | Derives mutants of a shell gate or engine MECHANICALLY, so the set is not chosen by hand (review gm_s5: each round's reviewer found a verdict branch no fixture … |
| [`gen_scripts_docs_index`](gen_scripts_docs_index.md) | `scripts/testing/gen_scripts_docs_index.py` keeps `docs/scripts/README.md` COMPLETE, so that no script guide is an orphan under §11.4.212. |
| [`generated_artifact_causality`](generated_artifact_causality.md) | The single derivative-causality classifier behind `CM-GENERATED-ARTIFACTS-SINGLE-WRITER`. |
| [`guard_paths`](guard_paths.md) | `scripts/custody/guards/lib/guard_paths.sh` is the single resolver the §11.4.146(D3) custody guards use to answer two questions: |
| [`heavy_suite_slot`](heavy_suite_slot.md) | `scripts/lib/heavy_suite_slot.sh` is a bounded semaphore that limits how many **heavy suites** (full-suite runs, mutation sweeps, build+test rounds) may run … |
| [`host_capacity`](host_capacity.md) | _no `## Overview` heading in this guide_ |
| [`issues_item_blocks`](issues_item_blocks.md) | The **one** tracker item-block extractor behind three `§11.4` tracker gates: `CM-ITEM-TYPE-TRACKING` (§11.4.16), `CM-CLOSURE-VOCAB-TYPE-AWARE` (§11.4.33) and … |
| [`lib_md_links`](lib_md_links.md) | A Python library, not a gate: it returns the link targets of a Markdown text and resolves a target to a repository path. |
| [`live_agent_harness`](live_agent_harness.md) | Guarded, call-bearing LIVE harness that sends ONE minimal real prompt per agent (Pi, OpenCode, Kimi Code, and Claude Code only when explicitly enabled) through … |
| [`live_artifact_target`](live_artifact_target.md) | A **generalised LIVE deployment target** for custody runtime probes. |
| [`msub`](msub.md) | _no `## Overview` heading in this guide_ |
| [`msub_mutation_test`](msub_mutation_test.md) | `scripts/agent_extensions/pi-msub/msub_mutation_test.sh` drives the real `/msub` command surface (`cli.ts` — the same `runMsub()` the Pi command handler calls) … |
| [`mutate_lumen_mcp_writer_wait`](mutate_lumen_mcp_writer_wait.md) | `scripts/lumen/tests/mutate_lumen_mcp_writer_wait.sh` applies each mutant to a scratch copy of `scripts/lumen/lumen_mcp.sh`, runs … |
| [`owed_accounted`](owed_accounted.md) | Shared check: is a deferred gate of an anchor accounted for (§11.4.227(A))? |
| [`r6_host_skip`](r6_host_skip.md) | _no `## Overview` heading in this guide_ |
| [`record_custody_pairs_evidence_class_test`](record_custody_pairs_evidence_class_test.md) | The paired **end-to-end test** for the §11.4.226 evidence-class derivation in `scripts/custody/record_custody_pairs.sh`, and the §1.1 paired mutation for the … |
| [`record_custody_pairs_tree_subject_test`](record_custody_pairs_tree_subject_test.md) | The end-to-end LIVE test that the custody recorder can observe an item whose subject is a DIRECTORY (CON-252). |
| [`render_register`](render_register.md) | Renders the four generated blocks of the third-party register (`docs/third_party/upstream_fork_register.md`) from tracked data. |
| [`run_full_suite_guarded`](run_full_suite_guarded.md) | The **recommended** entry point for the §11.4.40 full suite. |
| [`source_hash`](source_hash.md) | The one formula of `scripts/workable-items/bin/.source.sha256` (review gm_s4 N2). |
| [`test_check_upstream_fork_register`](test_check_upstream_fork_register.md) | Hermetic test of `scripts/upstream_forks/check_upstream_fork_register.py` after the structural replacement (revision 7 of this guide). |
| [`test_gate_token_boundary`](test_gate_token_boundary.md) | Pins the boundary rule of every `CM-*` tokenizer (R5-08, review of 91356a6a F3): `gate_audit.py`, `plan_struct_check.py`, `generate_status_summary.py`, and the … |
| [`test_heavy_suite_slot`](test_heavy_suite_slot.md) | Proves `scripts/lib/heavy_suite_slot.sh` actually bounds concurrent heavy-suite execution. |
| [`test_lumen_mcp_writer_wait`](test_lumen_mcp_writer_wait.md) | Hermetic tests of how `scripts/lumen/lumen_mcp.sh` decides that a Lumen writer is running (Lumen's own advisory flock, read from `/proc/locks`), the bounded … |
| [`test_md_links_differential`](test_md_links_differential.md) | Checks the shared link reader `scripts/lib/md_links.py` ([guide](lib_md_links.md)) against what a reference renderer links to. |
| [`test_multitrack_sessions_dash_empty_args`](test_multitrack_sessions_dash_empty_args.md) | `scripts/multitrack/test_multitrack_sessions_dash_empty_args.sh` — live guard / driver script |
| [`test_pretrap_window_live`](test_pretrap_window_live.md) | The **live regression guard for CON-020** (review 2026-11-04 F-LS5). |
| [`test_real_row_judged`](test_real_row_judged.md) | The full-suite row `scripts/upstream_forks/tests/test_real_upstream_fork_register.sh` is useful only if the full-suite runner reads its outcome the way the row … |
| [`test_real_upstream_fork_register`](test_real_upstream_fork_register.md) | Runs `scripts/upstream_forks/check_upstream_fork_register.py --offline` on this repository's real register, citation manifest, item database and TSV. |
| [`test_render_register`](test_render_register.md) | Hermetic test of `scripts/upstream_forks/render_register.py`. |
| [`test_skill_budget_gate`](test_skill_budget_gate.md) | The behaviour test of [skill_budget_gate](skill_budget_gate.md), written before the change (WP7 of the context-efficiency plan; RED run in … |
| [`test_skill_budget_gate_mutation`](test_skill_budget_gate_mutation.md) | Paired mutants of [skill_budget_gate](skill_budget_gate.md): each must make [test_skill_budget_gate](test_skill_budget_gate.md) fail, so the test is not … |
| [`tree_fingerprint`](tree_fingerprint.md) | The one deterministic content fingerprint of a DIRECTORY, so a custody item whose fixed subject is a directory (CON-252: `docs/optimization/.mermaid_assets` … |
| [`tree_fingerprint_mutation_test`](tree_fingerprint_mutation_test.md) | The paired §1.1 mutation test of `tree_fingerprint_test.sh`. |
| [`tree_fingerprint_test`](tree_fingerprint_test.md) | The suite for `scripts/custody/tree_fingerprint.py`: 13 cases (F1..F12) over real directories — content-, name- and presence-sensitive; order-, mtime- and … |
| [`tune_pi_render_budget`](tune_pi_render_budget.md) | This is the **mechanism** that bounds pi's transcript render cost (§11.4.304). |
| [`version_grammar`](version_grammar.md) | The single implementation of the release version-id grammar, ordering and arithmetic used by `scripts/release/release_all.sh` (§11.4.151, §11.4.230(F.1) … |

<!-- gen-scripts-docs-index:end -->
