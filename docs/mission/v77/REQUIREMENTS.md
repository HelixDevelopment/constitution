# v77 Phase 1 — Requirement recovery: every operator requirement ever stated, and whether it was actually done

**Revision:** 3
**Last modified:** 2026-12-07T12:39:49Z

| Field | Value |
| --- | --- |
| Status | active |
| Authority | §11.4.197, §11.4.210 (nothing dropped at intake), §11.4.6 (nothing invented), §11.4.262 (machine evidence), §11.4.273 (control-needled measurement) |
| Measured at | 2026-12-07, live tree (HEAD moved during the audit: `2a9eb47e` at start, `59b50c77` when the parity verifier ran) |
| Rows | 57 distinct requirements — machine-readable companion `docs/mission/v77/REQUIREMENTS.tsv` |

## 1. What this is

Phase 1 discovery for v77. Every distinct requirement the operator has stated in this repository's Pi transcripts was
extracted from the transcript JSONL itself, deduplicated, and then checked **against the tree with a command or a
file**. A requirement is never marked DONE on the strength of a document that merely asserts it: the evidence column
names the command that was run or the file that was read, and for every live command the observed result is quoted.

The operator's standing instruction that this document exists to serve:
*"No prompt we have given can be forgotten, lost or unfinished! Make sure every single one of them has been
exhaustivelly processed and everything requested has been fully incorporated with highest quality!"*
(`01a23b90:4507`, 2026-12-03).

**On the §11.4.44 header of the two deliverables.** This Markdown document carries one (`Revision` / `Last modified`, created by
`scripts/testing/doc_header_scaffold.py --apply` and bumped with `scripts/doc_revision_bump.sh`). Its companion
`REQUIREMENTS.tsv` does **not**, deliberately: the sanctioned scaffold's own scope is Markdown (`--check` reports 2163
IN-scope documents and does not consider `.tsv` files), and prefixing a comment line to a TSV would break the strict
`req_id<TAB>date<TAB>…` six-column shape a consumer parses. The TSV's provenance is this document's header plus the
scaffold's PASS verdict, which is stated rather than faked.

## 2. Transcript shape — inspected before mass-parsing

Measured on one file (`2026-12-03T11-59-02-819Z_01a23bc5-….jsonl`, 38 lines) before any bulk parse, then over all 75
files in `~/.pi/agent/sessions/--home-milosvasic-Projects-constitution--/`:

- One JSON object per line; session format version 3.
- `type` counts over all 75 files: `message` 16326, `custom_message` 779, `custom` 209, `thinking_level_change` 136,
  `model_change` 79, `session` 75, `session_info` 74, `context_edit` 21, `compaction` 14.
- An operator turn is `type == "message"` with `message.role == "user"` and `message.content` an array of
  `{type:"text"}` parts. **331 such turns.**

**The critical filter, measured rather than assumed.** Grouping turns by *file* showed that only **two** files are
operator sessions — `01a20fee` (2026-11-24, 9 turns) and `01a23b90` (2026-12-03, 245 turns) = **254 operator-range
turns**. The other **73 files hold one user turn each and are subagent sessions**: the dispatch brief is the first
`message.role == "user"` of that subagent's own transcript ("You are an INDEPENDENT CODE REVIEWER …", "Read-only audit
task …", "You are an INDEPENDENT reviewer AND merger …"). Treating those 77 briefs as requirements would have invented
around 77 operator demands that were never made.

Within the 254 operator-range turns, two further exclusions, each checked by eye:

| Excluded | Count | Why |
| --- | --- | --- |
| Pasted skill bodies `<skill name="systematic-debugging" …>` / `using-superpowers` / `loop` | 11 | harness-injected text, not an operator requirement |
| Near-identical continuation nudges ("Keep it up! Do not stop!", "fan out subagents", "Check progress(es) …") | ~150 | one requirement (R-53: continuous non-idling parallel execution), not 150 |
| Exact duplicates re-sent minutes apart | e.g. `:9`/`:12`/`:14`; the mission block at `:6502`/`:7169`/`:7335`/`:7718`/`:8156`/`:10387` | one row each |

Source legend: `01a20fee:NNN` / `01a23b90:NNN` = line NNN of that session's JSONL.

## 3. Sources searched — and what was NOT searched

| Source | Result |
| --- | --- |
| Pi transcripts, `--home-milosvasic-Projects-constitution--` | 75 files / 331 user turns → 254 operator-range → 57 distinct requirements. Fully extracted |
| `git log --all` | used for **evidence** (fix commits), not as a requirement source — commit messages here are agent-authored |
| `docs/requests/history.md` | present; itself a **reconstruction** written 2026-12-05 (no `UserPromptSubmit` capture existed before then) |
| `docs/requests/constitution_requests.md` | present, consumer-side backlog |
| `docs/operator_decisions/*` | used as evidence that the "ask us" requirement produced records (D14–D26, D15, waivers) |
| `docs/mission/v74/`, `v75/`, `v76/PROMPT_RECOVERY.md` | prior archaeology; used to cross-check coverage, **not** copied — every v77 verdict was re-measured at the 2026-12-07 tree |

**NOT searched, stated rather than silently skipped:** operator turns given to *consuming* projects about this
repository; prompts from before 2026-11-24 (no transcript on this host); sessions recorded under other harnesses
(`~/.claude/projects/…`). These are real gaps in the recovery — not evidence that no requirement existed.

## 4. How the verdict was decided

| Verdict | Rule applied in this pass |
| --- | --- |
| **DONE** | A named artifact exists **and** the requirement's own observable condition was measured (gate verdict, test result, live command output, file content) |
| **PARTIAL** | Something real exists, but the requirement as worded is not satisfied — the evidence itself shows the gap (a FAILing gate, an open PR, a "research only" status line, 546 open items) |
| **NOT-DONE** | The requirement's own gate/state is measurably violated right now |
| **SUPERSEDED** | A one-shot session act (a restart confirmation, a status question) that later requirements replaced, with nothing durable left to verify |
| **LOST** | Searched, nothing found that addresses it |

Two instrument traps hit and corrected while measuring (§11.4.273): (1) `compute_badges.sh` with no argument printed
`usage:` and exit 2 — reading that as "badges fine" would have been a false PASS; the real read needed `--facts` and
`--check`; (2) `verify_unmerged_have_prs.sh` exited 2 meaning **CANNOT-DETERMINE**, which is explicitly *not* "no PRs".

## 5. Counts

| Verdict | Rows |
| --- | --- |
| DONE | 24 |
| PARTIAL | 24 |
| NOT-DONE | 4 |
| SUPERSEDED | 5 |
| LOST | 0 |
| **Total distinct requirements** | **57** |

**On the zero LOST count (§11.4.6).** Zero is the measured result, not an assumption: every one of the 57 requirements
has at least one file or command that addresses it, so none qualified as LOST. That is a weaker statement than it
looks — a requirement can be "addressed" and still unfulfilled, which is exactly what the 24 PARTIAL and 4 NOT-DONE
rows record. The brief asked for a "top 20 NOT-DONE/LOST" list; there are only **4 NOT-DONE and 0 LOST**, so section 6
ranks those four and then the highest-impact PARTIALs, labelled as such rather than padded to 20.

## 6. Where the requirement is not met — ranked by likely user impact

### 6.1 NOT-DONE (4)

| Rank | ID | Requirement | Why it hurts the user | Evidence |
| --- | --- | --- | --- | --- |
| 1 | **R-42** | Pay-as-you-go providers must default to the cheap/Flash tier; expensive tiers only behind an explicit opt-in | Money. Every real provider call from every incorporating project is billed at the wrong tier — the failure is silent, continuous and costs the operator cash | `cm_payg_default_cheap_tier.sh` live: `VERDICT: FAIL`, `VIOLATIONS: 33`, `UNCLASSIFIED: 12` of 70 alias files; e.g. `zai-coding-plan defaults to glm-5.2 (expensive …) with no registered exception and no opt-in` |
| 2 | **R-15** | Never use the claude1–claude5 native aliases (in heavy use by other projects) | Collides with the operator's other live work: this project's orchestration would contend for the same accounts, which is precisely what the CRITICAL prompt forbade | `scripts/multitrack/multitrack_alias_orchestrator.sh:179` `DEFAULT_ROSTER="claude1:native claude2:native claude3:native claude4:native deepseek:provider …"`, and `config/multitrack/` does not exist to override it |
| 3 | **R-03** | Introduce no problems, gaps, shortcomings, weak spots or danger zones | The project is the governance substrate for every other project; 546 open items means downstream projects inherit an unfinished canon | `select status,count(*)` → Queued 489 / In progress 37 / Ready for testing 16 / Reopened 2 / Operator-blocked 2 = 546 open vs 92 closed |
| 4 | **R-29** | Zero-defects policy — fix everything, stop at nothing | Same blast radius as R-03, stated as a standing policy rather than a state | same tracker evidence, plus 2 Reopened (CON-255, CON-257) proving post-closure regressions |

### 6.2 Highest-impact PARTIAL (top 16 of 24; the rest are in the TSV)

| Rank | ID | Requirement | The specific gap | Evidence |
| --- | --- | --- | --- | --- |
| 5 | **R-39** | Decision models must **reduce** token spend and raise throughput, test-confirmed | Measured the opposite in the strict arm: 1121 → 4426 tok (**−294.8 %**, `NOT MET`); only the policy-context arm wins (+14.7 %), and a determinism defect (`routing-04` = `expensive, expensive, cheap`) makes the run `UNMEASURED` for that item | `docs/qa/jev_token_proof_20261204/README.md` |
| 6 | **R-01** | Pull everything to the latest upstream state, recursively | The local tree is behind on **all 9** upstreams at measurement | `verify_upstream_parity.sh --repo .` → `BEHIND … push owed` ×9, `RESULT: BEHIND-OR-DIVERGED`, exit 1 |
| 7 | **R-34** | No red or orange badge, all green for the release | Computed facts are all green **but the README users see is stale**: it still renders `twins-2%2F7_current-red` and `readiness-blocked-red` | `compute_badges.sh --check` → `BADGES: MISMATCH`, exit 1 (computed row is `twins-7%2F7_current-green`, `readiness-ready-green`) |
| 8 | **R-52** | Harvest everything, plan in SpecKit/Superspec phases, close it all, release, loop llm_catalog until clean | Pipeline and one release exist; the close-out does not | 546 open items; 2 open PRs; llm_catalog pin drifted (`docs/mission/v74/P7_llm_catalog_live_test.md`); parity BEHIND |
| 9 | **R-38** | Jev decision model actually used by every coding agent in regular development | Wired (extension, skill, bootstrap, host package) but 10 open jev items and the live proof's determinism defect | `extensions.tsv`, `scripts/jev/*`, tracker query, R-39 pack |
| 10 | **R-49** | LIVE-test the constitution against the real llm_catalog consumer until no issue remains | The harness ran and its own report records the consumer's gitlink **drifted** behind the constitution | `docs/mission/v74/P7_llm_catalog_live_test.md` §1.1 |
| 11 | **R-50** | No stale open PRs at release | 2 PRs are open (#49, #48); branch-vs-PR coverage is CANNOT-DETERMINE | `gh pr list --state open` exit 0 → 2 rows; `verify_unmerged_have_prs.sh` → exit 2 |
| 12 | **R-40** | Setup/update install the whole agent stack (Pi, Claude Code, OpenCode, Kimi, others) + CodeGraph/Lumen/SpecKit + animated logo | Pieces all exist and are declared per-agent, but no clean-host end-to-end install run is evidenced, and the token stack is explicitly not installed | `extensions.tsv`; `setup.sh:668` LOGO_ASCII; `/.mcp.json`; `.specify/extensions/superspec`; `docs/research/token_efficiency/PLAN.md` |
| 13 | **R-10** | Incorporate the researched token-minimisation stack, and drive CodeGraph+Lumen to their limits | Plan only: `**Status:** research + plan (no installation performed)`; retrieval tiers are wired and measured, not exhausted | `docs/research/token_efficiency/PLAN.md`; `docs/qa/codegraph_lumen_2026-12-05/` |
| 14 | **R-41** | Adopt TOON / HTTP-3 / Brotli where the provider supports them | All three researched and live-probed, **none adopted**: TOON blocked on the absent `toon_format` prerequisite; only `gitlab.com/api/v4` honours Brotli | `docs/operator_decisions/2026-12-05_d15_toon_prerequisite_decision.md`; `docs/qa/http3_brotli_2026-12-04/README.md` |
| 15 | **R-56** | No prompt forgotten, lost or unfinished | The archaeology exists, the outcome does not: this pass alone finds 4 NOT-DONE + 24 PARTIAL, and pre-2026-12-05 intake was never captured | this document; `docs/requests/history.md` |
| 16 | **R-05 / R-06** | Workable-items DB in every upstream, merged on pull with no loss | DB is tracked and gated, but nothing in `scripts/sync/` merges it, and the tree is behind all 9 upstreams | `git ls-files` → `docs/workable_items.db`; gate `cm_workable_items_db_tracked.sh`; parity run |
| 17 | **R-46** | Pi TUI fully performant, no glitches | Root causes documented and mitigations shipped, but a freeze recurred and forced a session kill | `docs/research/tui_glitch_root_cause.md`, `pi_tui_slowdown_root_cause.md`; operator report at `01a23b90:9614` |
| 18 | **R-47** | The freeze must never happen again, on any project | Prevention is a host-package gate, which does not cover the Pi binary's own redraw path | `cm_pi_required_extensions_present.sh` PASS; §11.4.304 still summary-level in AGENTS.md |
| 19 | **R-51** | Root-cause the mistake pattern; never leave a spotted issue unfixed | Analysis is strong; the "never leave one unfixed" half is contradicted by the open tracker | `docs/research/root_cause_mistake_pattern.md`, `docs/research/quality/ROOT_CAUSE_ANALYSIS.md`; tracker |
| 20 | **R-11** | Deliver everything, do not stop until MASTER_TODO is empty | The master list exists and is not empty | `docs/jev/MASTER_TODO.md`; 546 open items |

## 7. What IS genuinely done (24 rows, summarised)

Grouped, so the shape of the delivery is visible without re-reading the TSV:

- **Delivery pipeline**: PR-only flow with independent review and merge (§11.4.297 engine `land_vehicle.sh`), release
  engine (`release_all.sh`) with per-project `release.sh` shim, `/release` command, `--yes` support, partial-provider
  regression test, 9 forge families supported with a provider documentation page. (R-04, R-08, R-26, R-28, R-30, R-31,
  R-33, R-37)
- **Released artifacts**: 16 `helixconstitution-v*` tags, newest `v73.8` (2026-12-04), every tag with a matching
  changelog section, published via the CLI token path. (R-24, R-27, R-32)
- **Intake and durability**: `DECISIONS.md` / `WORK_LOG.md` / `MASTER_TODO.md`, fresh `CONTINUATION.md`
  (`2026-12-07T01:42:31Z`), git-tracked workable-items DB with a gate. (R-05 partial, R-12, R-48)
- **Pi/host hygiene**: the false "Constitution submodule missing" alarm fixed twice (self-detect + no subprocess
  dependency), no-spinner + static-indicator packages present with a PASSing gate, animations-disable script, all
  `.pi/skills/*` names legal. (R-14, R-43, R-44, R-45)
- **Brand and visual proof**: logo below the badges, HTTP-served PNG byte-identical to the committed file, 23/23 PASS.
  (R-23)
- **Agent capacity**: `maxConcurrentSpawns 128` on the host. (R-20)
- **DeepWiki**: badge renders, and the per-project conditional badge injection is wired into the pull hook. (R-35, R-36)
- **Scratch-space safety**: `/mnt/DATA7TB` work-dir resolver. (R-13)

## 8. Anti-bluff notes on this document

1. **Every live command's output is quoted**, not paraphrased — including the two that came back worse than a summary
   would have (pay-as-you-go FAIL, badge MISMATCH, 9 upstreams BEHIND).
2. **The two red badges are reported as red.** The tempting write-up — "computed facts are all green, so the badge
   requirement is met" — is wrong, because the operator's complaint is about what a reader sees, and the reader sees
   red. Recorded as PARTIAL with both numbers.
3. **The 77 subagent dispatch briefs were excluded after measuring the file layout**, not by trusting the brief's
   estimate; the brief predicted ~70 exclusions and the measurement found 77.
4. **Zero LOST is a result, not a default.** The rule required a search before that verdict; every row has at least one
   artifact, and the rows where the artifact exists but does not satisfy are PARTIAL, which is where the truth sits for
   almost half the corpus.
5. **The tree moved during the audit** (another stream committed while this pass ran). Timestamps and the exact SHAs
   observed are recorded per row so a re-run can distinguish a real change from a moving target.

## 9. What Phase 2 should pick up

The four NOT-DONE rows are workable-item candidates with evidence already attached, in impact order: R-42 (pay-as-you-
go tiers — costs money every day), R-15 (forbidden alias roster), R-03/R-29 (the 546-item backlog and the zero-defect
policy it violates). The two PARTIALs with a cheap, high-leverage fix are R-34 (regenerate the README badge row — the
facts are already green) and R-01 (push the 9 behind upstreams).
