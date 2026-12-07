# v77 Phase 1 — Unbuilt promises: features and changes described in this project's own writing but never built

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T12:40:00Z |
| Status | active |
| Machine index | [`UNBUILT_PROMISES.tsv`](UNBUILT_PROMISES.tsv) (source · line · quote · deliverable · exists · evidence) |
| Scope | `docs/**.md`, `README.md`, `CHANGELOG.md`, `docs/research/**`, `specs/**`, `.specify/**` |
| Method | path-existence measurement over every path-like token in the audited docs, plus direct execution of the repository's own gates; every row's `evidence` column is a command and its observed output, never a repetition of a document's own claim |

This is a read-only discovery pass. Nothing was built and nothing was fixed. Every row below was
verified by measuring the tree, not by believing a document.

## How to read this

`exists` is one of `no` (the named deliverable is absent from the tree entirely), `partial` (a piece
of it exists but the chain the rule requires does not), or `yes` (kept only where a document's own
present-tense claim is contradicted by a wrong path, and the deliverable survives elsewhere).

Rows are ordered by how badly they mislead a reader, worst first:

1. **Present-tense false claims** — a document states, in the present tense, that something is at a
   path or does a thing, and it does not. A reader who follows the document is defeated by it.
2. **Plans and specs carrying unbuilt deliverables** — forward-looking by construction, but each
   names a concrete artefact and each artefact is absent.
3. **Measured gaps behind "done" claims** — the proof a rule requires was never built, proven by
   running the repository's own gate rather than by asserting it.

## 1. Present-tense false claims

These are the highest-severity class: they are not plans, they are statements of fact that fail.

### 1.1 A companion doc names a replay entry point that is not there (two occurrences)

`docs/scripts/fc_supervisor.md:45` shows, under "Usage examples":

```bash
# normal use is through the replay script, not directly
bash scripts/fastcycle/verify/baseline_replay.sh --config fastcycle.yaml ...
```text

and `:93` states it again as a fact: *"`scripts/fastcycle/verify/baseline_replay.sh` — the entry
point that `exec`s into this module."*

Measured: `scripts/fastcycle/verify/` contains `.gitkeep`, `gate_determinism_sweep.py`,
`plan_struct_check.py` and `repo_verify.py`, and nothing else. The script exists at
`scripts/fastcycle/cycle/baseline_replay.sh`. The doc's own "Prerequisites" section reasons about the
`exec` into the supervisor, so the mechanism is real; only the documented path is wrong. The doc is
the §11.4.18 operator guide for `fc_supervisor.py`, so the wrong path is the one a reader is told to
type.

### 1.2 The shipped scheduled-work MCP registrations launch a binary that does not exist

`mcp/scheduled-work-mcp.json:6` declares

```json
"command": "scripts/scheduled-work-engine/bin/scheduled-work",
```text

and `plugins/scheduled-work/.mcp.json:4` declares the same path rooted at
`${CLAUDE_PLUGIN_ROOT}/../../`.

Measured: `scripts/scheduled-work-engine/` holds `cmd/` (including the `cmd/scheduled-work`
source package), `internal/`, `test/`, `DESIGN.md`, `README.md`, `go.mod`, `go.sum`. There is no `bin/`
directory at all, so the registered command is absent on every fresh clone. The build does exist —
`plugins/scheduled-work/build.sh` — and `.claude-plugin/marketplace.json` says so honestly
(*"Requires the scheduled-work-engine binary: bash plugins/scheduled-work/build.sh"*). The defect is
that neither `.mcp.json` invokes it, so both registrations declare a live server
(`mcp/scheduled-work-mcp.json` even sets `"disabled": false`) whose command only exists after a build
nobody in that path performs. label-sync, codegraph and lumen all ship a build-on-demand launcher;
this one does not.

Secondary defect in the same file: `mcp/scheduled-work-mcp.json` declares `"type": "command"`. The
two working registrations in this repository (`.mcp.json` for codegraph and lumen) declare
`"type": "stdio"`, which is the MCP transport; `"command"` is not one.

### 1.3 The README tooling map places three scripts in a directory that does not contain them

`README.md:459`:

> `| scripts/jev/ | the decision-layer wizard and tools (§11.4.279–§11.4.286): `bootstrap.sh`, `jev-setup.sh`, `jev-gate.sh`, `jev-calibrate.sh`, `jev-stats.sh` |`

Measured: `scripts/jev/` contains `bootstrap.sh`, `jev-calibrate.sh`,
`jev-calibrate-schedule.sh`, `jev-place.sh`, `jev-probe.sh`, `jev-report.sh`, `jev-start-gate.sh`,
`jev-status.sh`, `jev-token-proof.sh`, `jev-banner.sh`, `lib_keys.sh`, `lib_decide.sh`,
`lib_calibrate_rows.sh`, plus `hooks/`, `systemd/`, `workloads/`. `jev-setup.sh`, `jev-gate.sh` and
`jev-stats.sh` are **not** in that directory; they exist only at
`submodules/claude_toolkit/scripts/`. Two of the five named files are correct and three are not, so
the row is accurate just often enough to be trusted.

### 1.4 Four generated companion docs document an invocation with a double extension

Four §11.4.18 companion docs carry the same generated "Usage examples" block, each citing a path that
cannot exist because its own name ends `.sh.sh`:

| Doc | Line | Documented command |
| --- | --- | --- |
| `docs/scripts/cm_binding_doc_in_repo_mutation_test.md` | 33 | `scripts/gates/cm_binding_doc_in_repo_mutation_test.sh.sh` |
| `docs/scripts/cm_code_index_agent_accessible_mutation_test.md` | 33 | `scripts/gates/cm_code_index_agent_accessible_mutation_test.sh.sh` |
| `docs/scripts/cm_constitution_never_enables_llmctl_mutation_test.md` | 33 | `scripts/gates/cm_constitution_never_enables_llmctl_mutation_test.sh.sh` |
| `docs/scripts/cm_continuation_doc_insync_mutation_test.md` | 33 | `scripts/gates/cm_continuation_doc_insync_mutation_test.sh.sh` |

All four real files end in a single `.sh`. The defect is shared, so it is a generator defect, not four
typos: whatever renders these usage blocks appends `.sh` to a name that already carries it.

### 1.5 A timing-tool example runs a gate name that does not exist

`docs/scripts/fc_timer.md:65`:

```bash
bash scripts/gates/cm_zero_findings_sweep.sh
```text

Measured: no file named `cm_zero_findings_sweep.sh` exists. The real zero-findings artefacts are
`scripts/audit/zero_findings_sweep.sh` (the §11.4.261 sweep, whose companion doc is
`docs/scripts/zero_findings_sweep.md`), `scripts/gates/cm_zero_findings_audit_sweep.sh`,
`cm_zero_findings_monotone_ratchet.sh` and `cm_zero_findings_sweep_selftest.sh`. The example's path
matches none of them: it is the sweep's own name with a `gates/cm_` prefix grafted on, which is why it
looks plausible enough that nobody has retyped it.

## 2. Plans and specs carrying unbuilt deliverables

### 2.1 The entire v74 production-readiness plan is unstarted

`specs/001-v74-production-readiness/tasks.md` — Revision 1, created 2026-12-06, Status `active` —
declares 60 tasks across 13 phases and 10 user stories. Measured by parsing the file: **60 checklist
tasks, 0 checked, 60 unchecked.** T001 is at line 70, T060 at line 237; not one carries `[x]`.

The plan's own preamble sets the bar the file fails: *"A task is not done when the code exists; it is
done when **Accept** passes and its evidence is captured."* No task has been started, so no `Accept`
has been satisfied.

Within it, these tasks name artefacts that are absent from the tree entirely (verified by `find`, not
by reading the task):

| Task | Line | Named artefact | Measured |
| --- | --- | --- | --- |
| T005 | 85 | `scripts/gates/ledger_per_gate_custody.py` + its doc + its mutation test | absent; `find . -name 'ledger_per_gate_custody*'` returns nothing |
| T017 | 119 | `scripts/gates/cm_requests_proper_form.sh` | absent; no gate of that name |
| T024 | 135 | `scripts/hooks/request_capture.sh` | absent |
| T025 | 136 | tracked `.workable-items-sync.yaml` with `enabled: true` | absent; only `templates/workable-items-sync.yaml.template` (`enabled: false`) exists |
| T031–T036 | 160–165 | registered actions `/deblock`, `/solo`, `/continue`, `/check_progress`, `/create_command`, `/report_issue` | absent; `actions/registry.yaml` registers 23 different names and `grep -riw` finds none of the six anywhere under `actions/` |
| T038 | 176 | `config/agent_caps.conf` + concurrency cap engine | absent; `find . -name 'agent_caps*'` returns nothing |
| T039 | 177 | `scripts/heartbeat/` producer and subscriber | absent; `find . -type d -name heartbeat` returns nothing |

Two further rows are path defects rather than absences: line 174 declares the lane as
`scripts/dispatch_stamp.sh` and `config/agent_caps.conf` (the stamp lives at
`scripts/fastcycle/tokens/dispatch_stamp.sh`), and T005 quotes
`scripts/gates/gate_ledger_deferrals.tsv` as 634 rows where the file measures 801 today. The plan is
four days old; it has already drifted from the tree it plans against.

T024 deserves its own note because the rule it implements is not optional. §11.4.210 makes the
operator-request capture hook a mandatory wired seam. The hook that is actually registered in
`.claude/settings.json` is `scripts/label-sync/hooks/label-sync-prompt.sh`, and it appends the
`docs/requests/history.md` row **only when `LABEL_SYNC_REQUEST_LEDGER` is set** — a variable the
settings file does not set. `scripts/gates/cm_request_capture_hook_wired.sh` nonetheless returns
`PASS — .claude/settings.json wires a UserPromptSubmit capture hook that resolves in-tree and
appends the §11.4.208 request-history ledger`. The gate is satisfied by the hook's own header
comment; the ledger row is not written on this host. That is a §11.4.201 false-positive inside the
instrument, and it is why T024 is still open rather than wrongly closed.

### 2.2 A 16-week implementation roadmap whose deliverables are 0% present

`docs/research/extensions/speckit_superpowers/implementation/IMPLEMENTATION_PLAN.md` lays out four
phases over sixteen weeks and, at line 153, a milestone whose completion criterion is a gate:
*"Phase 2 milestone review — nano-task engine DECLARED READY | All | `CM-NANO-TASK-ENGINE` GREEN"*.

Measured: apart from this pass's own two output files, `CM-NANO-TASK-ENGINE` appears in exactly one
file in the whole tree — this plan. No gate script, no deferral row, no mention anywhere else.

The Phase 2 deliverable block (line 156) names nine artefacts:
`lib/nano_bridge_common.sh`, `lib/anti_bluff_oracle.sh`, `lib/test_nano_bridge.sh`,
`lib/test_anti_bluff_oracle.sh`, `bin/helix-nano-bridge-{decompose,execute,graph,status,retry}`,
`spec/nano-tasks.schema.json` and `qa-results/week8/*`. A `find` for any of them returns nothing —
`nano_bridge*`, `helix-nano-bridge*`, `nano-tasks*` and `anti_bluff_oracle*` have zero matches in the
tree. Across the whole plan, 28 of 43 path-like deliverables are absent.

The plan is honest about being a roadmap, so this is not a lie; it is the largest concentration of
written, concrete, unbuilt deliverables in `docs/research/**`, and nothing in the tree records that it
was abandoned (§11.4.197 requires a started effort to reach a documented terminal state).

### 2.3 The release engine's production gate cannot be satisfied on this tree

`docs/PRODUCTION_READINESS.md:128` records the row `release engine **T** | **Red**`:

> `--production` is refused without `docs/qa/release-evidence/retest-latest.json` and
> `manual-qa-latest.confirmed`; neither exists, so the engine's own production gate cannot pass on
> this tree.

Independently measured: `docs/qa/release-evidence/` contains `README.md`,
`retest-latest.json.TEMPLATE` and `manual-qa-latest.confirmed.TEMPLATE` — templates, never a
produced artefact. Row `:33` adds the consequence: the production-readiness gauge *"currently reads
green while `docs/qa/release-evidence/` does not exist, i.e. while no §11.4.40 retest"* has been run.
So the release machinery documents a production path that has never been walked, and the four
consecutive PROVISIONAL pre-releases the row cites (v73.3, v73.4, v73.5, v73.6) are the shape of that.

### 2.4 The scheduled-work MCP finding is already recorded as a red row

`docs/PRODUCTION_READINESS.md:105` reaches the same conclusion as §1.2 above, from its own angle
(`scheduled-work **D** | **Red**`, citing CON-643). Listed here so the reader sees that the defect in
§1.2 is known and still open, not newly invented by this pass.

## 3. Measured gaps behind "done" claims

### 3.1 Custody: 105 items claim done, 49 hold the chain, 11 are unguarded entirely

§11.4.146(D3) requires a done-claim to carry the chain *registry row → executable guard → §11.4.115(F)
RED+GREEN verdict pair → class-matched evidence*. The repository ships the sweep that checks it.
Running it on this tree:

```bash
$ bash scripts/gates/cm_status_custody_sweep.sh ; echo "exit=$?"
CUSTODY-FINDING[RATCHET-GROWTH]: CON-313 unguarded and not in the ratchet snapshot: a done-claim may not join the backlog
CUSTODY-FINDING[L2-NO-GUARD]: CON-313 no guard_registry row keyed to this exact id
   … (the same pair for CON-096, CON-009, CON-271, CON-008, CON-399, CON-252, CON-176, CON-436, CON-171, CON-673)
CUSTODY: done=105 complete=49 evidence_only=0 incomplete=56 ratchet=45 new=11
VERDICT: FAIL
exit=1
```text

Read plainly: of 105 items claiming a done-ish status, 49 hold the full chain, 56 do not, and 11
done-claims have no guard at all and are not even in the ratchet snapshot that is supposed to hold the
backlog steady. Those 11 are, precisely, changes declared complete whose proof was never built — the
class this pass exists to inventory, measured by the repository's own instrument rather than asserted.

This is not new information: `specs/001-v74-production-readiness/tasks.md` T010–T013 (lines 101–104)
are the plan to populate it, and they are all unchecked. The point of listing it here is that the gap
is *measurable and currently failing*, so a claim that custody is in force on this tree is false today.

## 4. What was checked and found sound

Recorded so the negative result is auditable and the next pass need not repeat it.

- **README "Facts at a glance".** `bash scripts/badges/compute_badges.sh --facts` exits 0 and prints
  every key the table cites (`VERSION`, `CANON_SHA`, `INDEX_SHA`, `CATALOG_SHA`, `INDEX_ANCHORS`,
  `INDEX_GROUPS`, `GATES`, `GATES_PAIRED`, `MUTATION_TESTS`, `SUBMODULES_DECLARED`,
  `SUBMODULES_LINKED`). The gate counts have moved (the table says 345 gates / 342 paired / 3
  unpaired / 351 mutation tests; measured 347 / 347 / 0 / 356) but the table disclaims exactly this —
  *"a dated measurement taken with the badge row — the fleet grows every wave, so re-derive rather
  than quote"* — so it is stale, not false.
- **README "Verification" block.** All ten commands it documents exist and are executable:
  the five `scripts/gates/cm_badge_*` / `cm_readme_badge_row_at_top.sh` /
  `cm_constitution_index_fresh.sh` gates and the five `progressive/validate_*.py` validators.
- **The other MCP registrations.** `.mcp.json` (codegraph, lumen), `mcp/codegraph-mcp.json`,
  `mcp/label-sync-mcp.json` and `mcp/media-validator-mcp.json` all resolve to files that exist, and
  all but the scheduled-work entry declare a real transport.
- **`progressive/`.** Every path the README's table names exists: `core.md`, `catalog.json`,
  `rules_manifest.json`, `mcp_server.py`, `mutation_matrix.py`, `token_harness.py`, the five
  `validate_*.py` validators, `evidence/MUTATIONS.json`, `evidence/TOKENS_BEFORE.json`,
  `evidence/TOKENS_AFTER.json`, `evidence/DISCREPANCIES.md`.
- **Script-path sweep.** Of 1,241 distinct repo paths referenced from fenced code blocks across the
  audited docs, only 17 did not resolve, and the findings above are the subset of those that are real
  defects rather than illustrative placeholders (`some_suite.sh`, `cm_my_check_mutation_test.sh`),
  consumer-side paths, or `bin/llm-alias-health` (a documented `go build -o` output, not a source
  file).
- **Companion-doc coverage.** The §11.4.18 `docs/scripts/*.md` set is essentially complete; the four
  `.sh.sh` rows in §1.4 came out of that sweep and are the only systematic defect in it.

## 5. What this pass did not do

- It did not read agent transcripts; that is the requirements agent's lane.
- It did not attempt to fix anything. Every row is a finding for a later phase to act on.
- It did not adjudicate severity beyond the reader-impact ordering in the preamble. Two findings are
  environment-dependent and are stated as such: `LABEL_SYNC_REQUEST_LEDGER` being unset is a property
  of *this* host's `.claude/settings.json` (the mechanism exists and works when the variable is set),
  and `cm_request_capture_hook_wired.sh` returning PASS is a property of the gate's check, which is
  host-independent.
- It did not verify the ~800 rows of `scripts/gates/gate_ledger_deferrals.tsv`. That register is the
  single largest written inventory of unimplemented gates in the tree and deserves its own pass;
  T005 of the v74 spec is precisely that instrument and it does not exist yet.
