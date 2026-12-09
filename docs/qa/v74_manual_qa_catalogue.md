# v74 manual QA catalogue (§11.4.185) — for the operator, before the tag `helixconstitution-v74`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T00:00:00Z |
| Status | draft — prepared, NOT yet run by anyone; no result below is a claim |
| Audience | the operator (a person), at a terminal, in a checkout of this repository on the commit that will be tagged |
| Authority | §11.4.185 (manual QA is the final human gate), §11.4.236 (absence of a verdict blocks), §11.4.262 (machine-created evidence), §11.4.6 (no guessing), §11.4.212 (reachable from README) |
| Issues | none |
| Fixed | none |
| Continuation | the operator returns the result form (section 4); the agent then records it in `docs/qa/release-evidence/manual-qa-latest.confirmed` per the TEMPLATE there — an agent never writes that record itself |

## Table of contents

- [0. How to run this](#0-how-to-run-this)
- [1. Setup and update flows](#1-setup-and-update-flows)
- [2. Gates and the full suite](#2-gates-and-the-full-suite)
- [3. Integrations and tooling](#3-integrations-and-tooling)
- [4. Release tooling and mirror set](#4-release-tooling-and-mirror-set)
- [5. Result form (paste this back)](#5-result-form-paste-this-back)
- [6. What this document does not claim](#6-what-this-document-does-not-claim)

## 0. How to run this

- Work in a throwaway clone for anything marked MUTATING; read-only items may run in the main checkout. Never print or paste a key, token or password; if a command output contains one, replace the value with `REDACTED` in the result form.
- Run from the repository root, `CK` below. Replace `<SCRATCH>` with an empty directory you create (for example under `/mnt/DATA7TB/claude-tmp/`).
- Each item: **Do** (commands), **Expect** (what you should see), **Capture** (what to keep), **Verdict** (you write `PASS`, `FAIL` or `SKIP <reason>`). A `SKIP` is never a pass. An item whose expected text below is marked UNCONFIRMED was not run by the author: judge by the intent line, not the literal text.
- Capture command: `cmd 2>&1 | tee <SCRATCH>/qa_<ID>.log; echo "rc=${PIPESTATUS[0]}" | tee -a <SCRATCH>/qa_<ID>.log`.
- Set `CK=$(git rev-parse --show-toplevel)` once. Record `git rev-parse HEAD` in the result form: the verdicts apply to that commit only.

## 1. Setup and update flows

### QA-01 Bootstrap into a fresh project (MUTATING, scratch only)
- **Do:** `git init <SCRATCH>/proj && cd <SCRATCH>/proj && bash "$CK/scripts/setup.sh" --bootstrap --dry-run` (flag set: `bash "$CK/scripts/setup.sh" --help`).
- **Expect:** a plan that names the carrier files, the nested-submodule step and the hook installer; exit code 0; nothing changed in `proj` (`git status --short` empty). UNCONFIRMED: whether `--dry-run` is accepted in bootstrap mode on this commit; if refused, the refusal text must name the unknown flag, and you mark `SKIP unsupported flag` and use `--help` output as evidence.
- **Capture:** the log and `git status --short`.
- **Verdict:** `PASS` only if no file was created in `proj`.

### QA-02 setup.sh drift check (read-only)
- **Do:** `bash "$CK/scripts/setup.sh" --check-only --project-root "$CK"`.
- **Expect:** a drift report and a verdict line; exit 0 when hooks and skills are current. A reported drift is a `FAIL` unless the text says it is expected.
- **Capture:** the log. **Verdict:** per Expect.

### QA-03 update.sh read-only plan
- **Do:** `bash "$CK/scripts/update.sh" --root "$CK" --dry-run`.
- **Expect:** per-repository lines (root and every submodule) stating fetch result and the planned action; the working tree unchanged (`git -C "$CK" status --short` identical before and after); no push, no force. A repository with local edits must be reported SKIPPED or kept, never overwritten.
- **Capture:** the log and the two status outputs. **Verdict:** `PASS` if tree unchanged and every repository has a stated outcome.

### QA-04 sync-all-upstreams, check mode (needs network; read-only)
- **Do:** `bash "$CK/scripts/sync/sync_all_upstreams.sh" --help`, then run the check form that `--help` documents (mode `check` fetches and reports, never changes).
- **Expect:** a per-repository report with a closed-vocabulary verdict (UPDATES-AVAILABLE / ATTENTION / INCONCLUSIVE / LOCKED / BLIND or a clean one); INCONCLUSIVE or BLIND is never a pass. UNCONFIRMED: exact flag spelling.
- **Capture:** the log. **Verdict:** `PASS` only on a clean report; otherwise `FAIL` or `SKIP no network`.

### QA-05 constitution command family
- **Do:** `bash "$CK/scripts/constitution_cmd/constitution_cmd.sh" status`, then `... doctor`, then `... anchors 288`, then `... gates list`.
- **Expect:** status prints layout and pinned version; doctor is read-only and ends with a verdict; `anchors 288` prints the block of anchor 11.4.288; `gates list` lists `cm_*` gates (hundreds).
- **Capture:** the four logs. **Verdict:** `PASS` if all four exit 0 and print what is described.

## 2. Gates and the full suite

### QA-06 Run representative gates
- **Do:** for each name run `bash "$CK/scripts/constitution_cmd/constitution_cmd.sh" gates run <NAME>`, with NAME in: `cm_payg_default_cheap_tier`, `cm_pi_required_extensions_present`, `cm_helix_deps_manifest_present`, `cm_hub_engine_no_ownorg_nesting`, `cm_guard_class_p_not_overridable`.
- **Expect:** each ends with its verdict; exit codes follow the gate convention (0 PASS, 1 FAIL, 2 BLIND, 3 SKIP where the gate defines it). BLIND and SKIP are not passes.
- **Capture:** each log. **Verdict:** `PASS` per gate only on a PASS verdict; list each separately in the form.

### QA-07 Gate mutation proof (one gate)
- **Do:** `bash "$CK/scripts/gates/cm_payg_default_cheap_tier_mutation_test.sh"`.
- **Expect:** a final result line with zero failed expectations (the author did not run it; no count is claimed here).
- **Capture:** the last 20 lines. **Verdict:** `PASS` if exit 0 and no FAIL lines.

### QA-08 Full-suite manifest census
- **Do:** `bash "$CK/scripts/run_full_suite.sh" --verify-manifest`.
- **Expect:** a census line and a verdict that every test file has exactly one manifest row; exit 0.
- **Capture:** the log. **Verdict:** `PASS` only on exit 0.

### QA-09 Full-suite retest (long; the §11.4.40 prerequisite of a production label)
- **Do:** follow `docs/guides/full_suite_runner_guide.md` for the run form; record start and end time. Run it only on a host with headroom (do not run other heavy work at once).
- **Expect:** a retest record naming the tested commit; every entry PASS; SKIP entries listed with reasons. UNCONFIRMED: duration and entry count on this host.
- **Capture:** the run log and the record path. **Verdict:** `PASS` only if zero FAIL and the record names the commit under test.

### QA-10 Destructive-path guard
- **Do:** `bash "$CK/scripts/hooks/test_guard_destructive_paths.sh"` (read-only; builds its payloads itself).
- **Expect:** all expectations pass, none fail. Do NOT type a destructive command by hand to "try" it.
- **Capture:** the result line. **Verdict:** `PASS` on exit 0.

## 3. Integrations and tooling

### QA-11 Agent-extension wiring (Claude Code, Pi, OpenCode, Kimi, others)
- **Do:** `bash "$CK/scripts/agent_extensions/install_agent_extensions.sh" --help`, then run its documented dry-run or check form against your host.
- **Expect:** a per-platform table taken from `scripts/agent_extensions/platforms.tsv`: each platform detected on this host shows wired / unsupported / UNVERIFIED with a reason; platforms not installed are shown as absent, not as wired.
- **Capture:** the log. **Verdict:** per platform you actually have (Claude Code, Pi, OpenCode, Kimi): `PASS` if the reported state matches what you see on disk, otherwise `FAIL`.

### QA-12 Claude Code guard registration (proves the hook fires)
- **Do:** `bash "$CK/tests/extensions/test_guard_hooks_registration.sh"` (fixture project, does not touch your real settings).
- **Expect:** all assertions pass. The live `claude` dispatch of the hook is recorded in CHANGELOG as NOT exercised, so this test is fixture evidence only.
- **Capture:** result line. **Verdict:** `PASS` on exit 0; note "live dispatch UNCONFIRMED".

### QA-13 Pi extensions (spinner CPU sink remedy)
- **Do:** `bash "$CK/scripts/gates/cm_pi_required_extensions_present.sh"` on a host with the `pi` CLI.
- **Expect:** PASS when the declared package set is installed; SKIP (exit 3) when there is no `pi`; FAIL names the missing package.
- **Capture:** log. **Verdict:** `PASS`, or `SKIP no pi`.

### QA-14 Kimi and OpenCode reachability
- **Do:** `bash "$CK/scripts/agent_extensions/install_agent_extensions.sh" --help` and read the platform rows for `kimi` and `opencode` in `scripts/agent_extensions/platforms.tsv`; then start each CLI once (`kimi --help`, `opencode --help`).
- **Expect:** each CLI starts; the wiring table states what is supported. Known open issue recorded in git history: the Kimi subscription was at its weekly quota and its region was hardcoded; a live Kimi model answer is therefore UNCONFIRMED and expected to possibly FAIL for quota, not for wiring.
- **Capture:** the two help outputs. **Verdict:** `PASS` on startup plus an honest table; a live answer is a separate `SKIP`/`FAIL` line in the form.

### QA-15 Jev decision layer
- **Do:** `bash "$CK/scripts/jev/jev-status.sh"` then `bash "$CK/scripts/jev/jev-status.sh" --json`.
- **Expect:** a mode (`shadow` or `enforce`) with its reason, detection record, calibration age, wiring state. Hosted endpoints never enforce. No key value is printed. A state file that is not valid JSON is named on stderr.
- **Capture:** both outputs, with any key REDACTED. **Verdict:** `PASS` if both exit 0, the JSON parses (`python3 -m json.tool`), and no secret appears. Live decision quality is UNCONFIRMED (fixtures are gate-logic evidence only).

### QA-16 CodeGraph and Lumen
- **Do:** `bash "$CK/scripts/codegraph/codegraph_safe.sh" --project "$CK" status` and `... verify; echo rc=$?`; then `bash "$CK/scripts/lumen/lumen_verify.sh" --help`.
- **Expect:** status prints index state; `verify` exits 0 only when the scope guard holds; the Lumen verifier documents its deterministic benchmark. Both MCP servers failed to connect in the author's session, so MCP reachability from an agent is UNCONFIRMED: test it by asking your agent one structural question.
- **Capture:** outputs. **Verdict:** `PASS` per tool; mark MCP separately.

### QA-17 Workable-items engine and id allocator
- **Do:** `cp "$CK/docs/workable_items.db" <SCRATCH>/wi.db`, then `"$CK/scripts/workable-items/bin/workable-items" validate --db <SCRATCH>/wi.db`, then `... add Task low --db <SCRATCH>/wi.db --title "qa probe" --description "qa probe" --prefix QAP` twice.
- **Expect:** `validate` reports OK; the two `add` calls print two consecutive, distinct ids with the `QAP` key (no collision, no reuse). Work only on the copy. UNCONFIRMED: the exact output text and that the allocator (decision D-27) is complete on this commit: record what you see.
- **Capture:** the outputs and `sqlite3 <SCRATCH>/wi.db "select id from items where id like 'QAP-%'"`. **Verdict:** `PASS` if ids are unique and increasing.

### QA-18 Reporting directive end to end (copy only)
- **Do:** `bash "$CK/scripts/constitution_cmd/constitution_cmd.sh" help` to read the `bug`/`task` form; do NOT run it against the real database during QA.
- **Expect:** help text only. **Verdict:** `SKIP real run — would write the tracker`; record whether the help matches §11.4.202.

## 4. Release tooling and mirror set

### QA-19 Release dry run
- **Do:** `bash "$CK/scripts/release.sh" --dry-run --tag helixconstitution-v74` (the default without `--yes`).
- **Expect:** every action printed, nothing changed (`git status`, `git tag --list 'helixconstitution-v74*'` unchanged); a production label is refused unless `docs/qa/release-evidence/retest-latest.json` and `manual-qa-latest.confirmed` exist for this tree.
- **Capture:** log, plus tag list before and after. **Verdict:** `PASS` if nothing changed and the refusal text appears when the evidence files are absent.

### QA-20 Upstream parity (read-only, network)
- **Do:** `bash "$CK/scripts/sync/verify_upstream_parity.sh" --repo "$CK"`.
- **Expect:** one row per declared upstream with CURRENT / BEHIND / DIVERGED / UNREACHABLE; exit 0 only when all are current; 2 means could-not-determine, never a pass. A lagging mirror is a finding, not an error in the tool.
- **Capture:** the table. **Verdict:** `PASS` only on exit 0.

### QA-21 No-Codeberg mirror set
- **Do:** `git -C "$CK" remote -v | sed -E 's#(://)[^@/]*@#\1#' | awk '{print $2}' | sort -u` and `grep -ril codeberg "$CK/upstreams"`.
- **Expect:** the Constitution's own remote set contains no `codeberg` URL (removal commit `a1580972`, PR 64). `upstreams/codeberg.sh` still exists as consumer support; that is intended. Codeberg is skipped until the full v74 release (operator decision of 2026-12-09), so the absence of the v74 pre-tag there is expected.
- **Capture:** the URL list. **Verdict:** `PASS` if no own remote names codeberg.

### QA-22 Release read-back after the tag (post-cut only)
- **Do:** after the operator cuts the tag, run QA-20 again and list the release on each platform with the commands in `docs/guides/release_publishing_guide.md`.
- **Expect:** tag present on every declared upstream; each platform release shows the tag (a 2xx is a claim, the read-back is the evidence). UNCONFIRMED until the tag exists.
- **Verdict:** `SKIP before tag`.

### QA-23 Operator-only acts (not tests)
- Four items need your decision, not a run: `CON-498`, `CON-574`, `CON-624`, `CON-645`. Read `docs/mission/v74/OPERATOR_ACTIONS.md` and record in the form whether each is DONE, DEFERRED or still open.

## 5. Result form (paste this back)

```text
v74 manual QA result
commit under test (git rev-parse HEAD):
host / date / operator initials (no username, no secrets):
full-suite record path (QA-09):

ID     verdict(PASS|FAIL|SKIP reason)   evidence file / note
QA-01
QA-02
QA-03
QA-04
QA-05
QA-06  gates: payg= pi_ext= deps_manifest= hub_nesting= guard_p=
QA-07
QA-08
QA-09
QA-10
QA-11  platforms present: claude= pi= opencode= kimi=
QA-12
QA-13
QA-14  live Kimi/OpenCode answer: 
QA-15
QA-16  CodeGraph= Lumen= MCP-from-agent=
QA-17
QA-18  SKIP
QA-19
QA-20
QA-21
QA-22  SKIP before tag
QA-23  CON-498= CON-574= CON-624= CON-645=

anything unexpected seen (free text, secrets redacted):
overall: GO / NO-GO for tag helixconstitution-v74 (operator decision)
```

## 6. What this document does not claim

No item here was executed by its author; every "Expect" is derived from `--help` text, guides and the CHANGELOG, or marked UNCONFIRMED. It does not replace the §11.4.40 full-suite retest or write the manual-QA record, and a passing form proves only the listed items on the recorded commit. It is not exhaustive: the 502 items deferred to v75 in `docs/mission/v74/SCOPE_DECISION.md` are out of scope.
