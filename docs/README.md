# Documentation map — every document under `docs/`

**Revision:** 10
**Last modified:** 2026-12-27T01:00:00Z

This is the map of the documentation tree. §11.4.212 makes the repository-root `README.md` the entry
point for every project document and forbids an orphan — a document no chain of links from the README
reaches. The root README links the areas it advertises; several areas in `docs/` it does not link, and a
few records sit in a directory whose own index does not cover subdirectories. This file closes those
gaps: one link here, and the whole area below it is reachable.

It is reached from `docs/faq/README.md`, which the root README links as a directory. It also indexes the
repository-root governance files, which the root README references in rendered (`.html` / `.pdf`) form
but not as Markdown.

Reachability of every document in this tree is measured, not assumed:
`scripts/testing/doc_reachability_report.py` walks the links outward from `README.md` to a fixpoint and
lists whatever it cannot reach (§11.4.273 — the instrument reports its own blindness rather than a
clean zero).

## Document areas (each has its own index)

| Area | What it holds |
| --- | --- |
| [actions/](actions/README.md) | Action-directive specifications and registry documentation. |
| [changelogs/](changelogs/README.md) | Per-release change logs, generated from git history by `release_changelog.py`. |
| [diagrams/](diagrams/README.md) | The §11.4.258 diagram set: architecture, data flow, lifecycles and sequences. |
| [faq/](faq/README.md) | Frequently asked questions for a specific subsystem. |
| [audit/](audit/README.md) | Audit records: the prompt-history gap register (requests not fully incorporated, with re-runnable pointers). |
| [findings/](findings/README.md) | Measured findings: each one a defect or divergence found by measurement, with the evidence that established it. |
| [guides/](guides/README.md) | Operator and developer guides: task-oriented walkthroughs for a specific workflow. |
| [host_limits/](host_limits/README.md) | Enumeration and classification of host-dependent limits, with the review evidence of the dynamic-limits work. |
| [jev/](jev/README.md) | Decision-layer documentation, schemas and calibration state. |
| [label-sync/](label-sync/README.md) | Real-time label and alias synchronisation for every stream, agent, subagent, shell, command and flow. |
| [manuals/](manuals/README.md) | Operator manuals for a specific subsystem. |
| [multi_subscription/](multi_subscription/README.md) | Multi-subscription records; each document's title is listed in that index. |
| [notes/](notes/README.md) | Working notes on toolchain and process observations. |
| [operator_decisions/](operator_decisions/README.md) | Recorded operator decisions (§11.4.66) and their reasoning. |
| [optimization/](optimization/README.md) | Optimisation and analysis write-ups. |
| [prompts/](prompts/README.md) | Prompt and dispatch templates, including setup follow-up briefs. |
| [qa/](qa/README.md) | Captured QA and review evidence: verification runs, review rounds, mutant tables and per-run logs. |
| [release/](release/README.md) | The release cut procedure and the three release scripts it drives. |
| [research/](research/README.md) | Research and design notes: findings, source corpora, benchmarks and investigation write-ups. |
| [scripts/](scripts/README.md) | The §11.4.18 companion guide of every `scripts/**` tool. |
| [security/](security/SLSA_LEVEL.md) | Supply-chain and build-integrity records: the §11.4.246 SLSA level of this repository, clause by clause, with the evidence and the target. |
| [services/](services/CAPABILITY_MATRIX.md) | The §11.4.254 capability matrix: per component its boot invariants, the capabilities it offers and the capabilities it requires from others. |
| [testing/](testing/README.md) | Test-type coverage and testing methodology notes. |

The remaining areas under `docs/` carry no directory index because the root README, or a document it
reaches, already links their contents directly: `docs/amendment-log/`, `docs/codegraph/`,
`docs/design/`, `docs/extensions/`, `docs/proposals/`, `docs/requests/` and
`docs/tutorials/`.

## Trackers and status documents

| Document | What it holds |
| --- | --- |
| [Issues.md](Issues.md) | Open workable items, generated from the SQLite single source of truth. |
| [Issues_Summary.md](Issues_Summary.md) | The short-form summary of the open workable items. |
| [Fixed.md](Fixed.md) | Closed workable items. |
| [Fixed_Summary.md](Fixed_Summary.md) | The short-form summary of the closed workable items. |
| [CONTINUATION.md](CONTINUATION.md) | The resume point for a fresh session (§12.10). |
| [PRODUCTION_READINESS.md](PRODUCTION_READINESS.md) | The §11.4.260 component × invariant × evidence tracker — the source of truth for the readiness badge, not a prose summary. |
| [requests/history.md](requests/history.md) | The §11.4.208 operator-request ledger: one row per operator request, newest first, with the reconstruction boundary stated. |

## Governance and process notes

| Document | What it holds |
| --- | --- |
| [AGENT_GUARDRAILS.md](AGENT_GUARDRAILS.md) | Agent guardrails — the anti-forgetting enforcement of §11.4.109. |
| [BADGES.md](BADGES.md) | README badge provenance: every badge in the top-of-file row is computed, never typed. |
| [CLAIM_REALITY_LEDGER.md](CLAIM_REALITY_LEDGER.md) | The §11.4.266 claim-vs-reality ledger: every capability this repository advertises, with its bluff type, severity and the challenge that backs it. |
| [translations.md](translations.md) | The mandatory HelixTranslate standard (§11.4.133): the inherited mandate and the canonical pipeline. |
| [gate_coverage_11_4_239_262.md](gate_coverage_11_4_239_262.md) | Gate coverage for §11.4.239 to §11.4.262, derived mechanically from the sources read at generation time. |
| [owed_gate_implementations.md](owed_gate_implementations.md) | The §11.4.227(A) deferral registry of owed gate implementations. |

## Records the area indexes do not cover

`docs/release/README.md` is a release procedure, not an index, so these two release-area documents are
listed here; `docs/qa/README.md` indexes the files directly under `docs/qa/`, so verification records
that live in their own subdirectory are listed here too. The table also lists implementation plans under
`docs/superpowers/`, which no other index links.

| Record | What it holds |
| --- | --- |
| [v74 Production Release Implementation Plan](superpowers/plans/2026-12-07-v74-production-release.md) | The task-by-task implementation plan for shipping v74 as a production release with the four CLI agents proven live. |
| [Release tag before the human manual-QA record: design note](superpowers/plans/2026-12-20-release-tag-before-qa.md) | The design note and review-round record for cutting the production tag before the human QA record (`--qa-after-tag`), including the evidence census refresh of round 5. |
| [Context Efficiency Implementation Plan](superpowers/plans/2026-12-24-context-efficiency.md) | DRAFT plan for sending only the governance text each step needs: layered core, router, delivery hooks, thin carriers and live verification. |
| [Speed waves after V74](superpowers/plans/2026-12-30-speed-waves-post-v74.md) | DRAFT sequenced plan for the remaining review and delivery speed waves (S1a to S14), starting only after the V74 tag. |
| [Release entry template — helixconstitution v73.4](release/helixconstitution-v73.4_entry.template.md) | Template of the CHANGELOG entry for the PROVISIONAL pre-release helixconstitution-v73.4 — not a CHANGELOG entry yet. |
| [Multiforge P4 patch proposal](release/multiforge_p4_patch_proposal.md) | P4 proposal: wire `scripts/forge/forge.sh` into `scripts/release/tag_and_release.sh`. |
| [CON-312 verification](qa/con-312/VERIFICATION.md) | Installer SIGPIPE behaviour under `set -o pipefail`: RED on the pre-fix artifact, GREEN at HEAD, host-only. |
| [CON-314 verification](qa/con-314/VERIFICATION.md) | `uutils timeout` SIGTTIN/SIGTTOU behaviour, RED then GREEN captured in-session, host-only. |
| [CON-379 verification](qa/con-379/VERIFICATION.md) | README badge row and CONTINUATION.md staleness, superseded by work that landed. |
| [CON-599 verification](qa/con-599/VERIFICATION.md) | Two ratchet gates failing on missing consumer data files, superseded by work that landed. |
| [Production-readiness design and success contract](research/improvements/constitution-production-readiness/00-programme/design-and-success-contract.md) | The programme's design and success contract: adoption, safety and verification of the constitution. |
| [Reviewer claim adjudication](research/improvements/constitution-production-readiness/01-current-state/reviewer-claim-adjudication.md) | How a reviewer's claim about the project is adjudicated instead of accepted or dismissed on trust. |

## Repository-root governance files

The root README links these in rendered form (`AGENTS.html`, `CLAUDE.html`, `GEMINI.html`,
`QWEN.html`); the Markdown sources are listed here so they are reachable as documents too.

| Document | What it holds |
| --- | --- |
| [AGENTS.md](../AGENTS.md) | The base agent rules every CLI agent reads first. |
| [CLAUDE.md](../CLAUDE.md) | The same governance contract in its Claude-facing carrier. |
| [GEMINI.md](../GEMINI.md) | The same governance contract in its Gemini-facing carrier. |
| [QWEN.md](../QWEN.md) | The same governance contract in its Qwen-facing carrier. |
| [CLAUDE_ANCHORS_FULL.md](../CLAUDE_ANCHORS_FULL.md) | The full anchor text extracted for the Claude-facing carrier. |
