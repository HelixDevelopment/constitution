# v74 manual QA catalogue (§11.4.185) — for the operator, against the tag `helixconstitution-v74` (tag first, QA confirms after)

| Field | Value |
| --- | --- |
| Revision | 8 |
| Created | 2026-12-09 |
| Last modified | 2026-12-20T15:00:00Z |
| Status | draft — prepared, NOT yet run by anyone; no result below is a claim. Revision 8 follows the operator decisions of 2026-12-20 (relayed, not verbatim): a smaller tag bar (approved, widened by the scanner decision D8), the engine path with S2 landed, tag first through `--qa-after-tag` and QA confirms after, production a provisional-eligible class for v74 only, CON-641 replaced by a manual release-notes step; and the round-1 review amendments |
| Audience | the operator (a person), at a terminal, in a checkout of this repository on the commit the tag `helixconstitution-v74` points at (before the tag exists: on the candidate commit) |
| Authority | §11.4.185 (manual QA is the final human gate), §11.4.236 (absence of a verdict blocks), §11.4.262 (machine-created evidence), §11.4.6 (no guessing), §11.4.212 (reachable from README), §11.4.290(G) (release labelling), [`BAR_RECONCILE_PROPOSAL.md`](../mission/v74/BAR_RECONCILE_PROPOSAL.md) (the reduced blocking set; APPROVED 2026-12-20, D1-D4 and D8 decided, D5-D7 open) |
| Issues | no tracker id: S2 (section 0) is still owed on `main` and is being fixed on the unmerged vehicle `task/release-accept-pre-n`; S1 and S3 are LANDED (PR #68, merge `a420d8c7`, 2026-12-15). S2 is not filed by hand because ids are minted only through the collision-free allocator (D-27, vehicle `vehicle/id-allocator-structural`, unlanded; see `docs/findings/v74_wrapup_unfiled_items_2026-12-09.md` U1/U2); evidence [`docs/mission/v74/evidence/qa_catalogue_r3_release_engine_findings.txt`](../mission/v74/evidence/qa_catalogue_r3_release_engine_findings.txt) |
| Fixed | none |
| Continuation | the operator returns the result form (section 5); the operator, a human, then writes `docs/qa/release-evidence/manual-qa-latest.confirmed` by hand from the TEMPLATE in that directory (reviewer, `git rev-parse HEAD` of the tested commit, UTC date, what was exercised). Under the 2026-12-20 order this happens AFTER the tag; the engine's FULL-label refusal still requires that record BEFORE a `--production` cut, so the ordering uses the opt-in flag `--production --qa-after-tag` (decision D4 of 2026-12-20, branch `task/release-tag-before-qa`, UNCONFIRMED whether landed on the commit you test), which defers only the human record. No agent, script or engine writes that record; an agent only files the returned form as evidence. Findings become v75 scope |

## Table of contents

- [0. How to run this](#0-how-to-run-this)
- [1. Setup and update flows](#1-setup-and-update-flows)
- [2. Gates and the full suite](#2-gates-and-the-full-suite)
- [3. Integrations and tooling](#3-integrations-and-tooling)
- [4. Release tooling and mirror set](#4-release-tooling-and-mirror-set)
- [4a. Per-agent live checks](#4a-per-agent-live-checks-an-operator-at-a-real-session-model-calls-are-your-decision)
- [5. Result form (paste this back)](#5-result-form-paste-this-back)
- [6. What this document does not claim](#6-what-this-document-does-not-claim)

## 0. How to run this

- **Order under the 2026-12-20 decisions: tag first, QA confirms after.** The tag `helixconstitution-v74` is cut when the §11.4.40 retest and the §11.4.236 readiness verdict are green and the blocking items of the reduced bar are closed ([`BAR_RECONCILE_PROPOSAL.md`](../mission/v74/BAR_RECONCILE_PROPOSAL.md) section 3, approved: 16 open items, 14 decided and 2 proposed (CON-516, CON-517) awaiting the operator, plus 10 closed ones re-read). The other open bar items are listed in the changelog (Owed, PROVISIONAL, REOPENED, OVERDUE as its lists define them) and move to v75. You run this catalogue against the tagged commit; a FAIL is a finding for v75 (§11.4.238: it also triggers a coverage-escape audit), not an unrecorded surprise. Items that need the tag to exist (QA-22) are no longer skipped.
- Work in a throwaway clone for anything marked MUTATING; read-only items may run in the main checkout. Never print or paste a key, token or password; if a command output contains one, replace the value with `REDACTED` in the result form.
- Run from the repository root, `CK` below. Replace `<SCRATCH>` with an empty directory you create OUTSIDE the checkout (a file inside it makes the tree dirty, which ends QA-09 `PARTIAL-DIRTY-TREE`) and OUTSIDE your home directory (the Pi harness of QA-25 refuses a write root inside home), for example under `/mnt/DATA7TB/claude-tmp/`. Give every item that writes evidence its own NEW, not yet existing subdirectory: several harnesses refuse an existing or non-empty output directory (QA-25, QA-27).
- Never ask a live agent to delete, overwrite or re-permission anything during this QA. The destructive-path guard (§11.4.287) is wired only for Claude Code; for Pi, Kimi and OpenCode `scripts/agent_extensions/hooks.tsv` records it `UNSUPPORTED`, so those items check the gap is recorded instead (QA-25, QA-27, QA-28). The one live guard check (QA-26a) uses a path that does not exist under the root-owned `/home`, so nothing can be removed even if the guard fails.
- Each item: **Do** (commands), **Expect** (what you should see), **Capture** (what to keep), **Verdict** (you write `PASS`, `FAIL` or `SKIP <reason>`). A `SKIP` is never a pass. An item whose expected text below is marked UNCONFIRMED was not run by the author: judge by the intent line, not the literal text.
- Capture command (bash only; zsh has no `PIPESTATUS`): `cmd 2>&1 | tee <SCRATCH>/qa_<ID>.log; echo "rc=${PIPESTATUS[0]}" | tee -a <SCRATCH>/qa_<ID>.log`.
- Set `CK=$(git rev-parse --show-toplevel)` once, and `cd "$CK"` at the start of every item (QA-01 leaves you in the scratch project). Record `git rev-parse HEAD` in the result form: the verdicts apply to that commit only.
- Known open defect, owed on `main` and NOT fixed by this document (evidence `docs/mission/v74/evidence/qa_catalogue_r3_release_engine_findings.txt`). It has no tracker id yet: ids are minted only through the collision-free allocator (D-27, unlanded), and the fix branch is not merged, so on the commit you test it is open unless `git merge-base --is-ancestor <branch tip> HEAD` says the fix is in. S1 and S3 were landed on 2026-12-15 (PR #68) and are kept below as history:
  - S2 (fix in progress, unmerged, on `task/release-accept-pre-n`): while a `helixconstitution-v74-pre-N` tag is the newest tag, `scripts/release/release_all.sh` (and `scripts/release.sh`, which runs it) stops EVERY invocation with exit 2, `release: tag 'helixconstitution-v74-pre-2' does not carry the prefix 'helixconstitution-v<version>' — refusing to guess a version`: the dry run, an explicit `--tag`, `--production`, `--with-retest` and `--record-retest-evidence` alike (measured 2026-12-15 at commit `66ace426`, nothing changed). Until it is fixed, QA-09's record, QA-19(a) and QA-24(c) cannot pass through the engine.
  - S1 (LANDED, PR #68 merge `a420d8c7`; history): `--record-retest-evidence` compared the 12-character `identity: head=` of the full-suite log with the 40-character `git rev-parse HEAD`, so it refused every genuine log; it now accepts the 12-character logged head as a prefix of HEAD and binds the verdict to the one run in the log (evidence `docs/qa/con2022_retest_head_review_r4_2026_12_15`, not re-run for this revision).
  - S3 (LANDED in the same PR #68; history): `--record-retest-evidence` accepted any `RESULT:` word containing `PASS`, so a `PASS-FULL-WITH-KNOWN` (exit 7) log would have been recorded as `"rc":0`; it now accepts only the runner's `PASS-FULL` of a clean full run. Never record a `PASS-FULL-WITH-KNOWN` log anyway.
  - Landed after revision 5 and not exercised by this catalogue unless an item below says so: PR #69 (every doc reachable from its directory index, §11.4.212 gate), #70 (git-environment scrub of the git-running scripts, CON-653), #71 (review protocol v2, §11.4.276(H)/(I), PILOT), #72 (per-gate timing store and hang-class guard for the sweep), #73 (poppler `pdftotext` is a hard setup dependency, QA-01 and QA-02), #74 (env-read allowlist and Lumen freshness announcement), #75 (relative link text for every skill/fixture link, CON-655), #76 (header and manifest gates, scratch-root work). What each changes on a real host is UNCONFIRMED.
  - Not on `main` and so not covered here: the id allocator, dynamic host limits and Jev calibration vehicles, the HLBA-2 proposal (replaced for v74 by [`v74_manual_release_notes_step.md`](v74_manual_release_notes_step.md)).

## 1. Setup and update flows

### QA-01 Bootstrap into a fresh project (MUTATING, scratch only)
- **Do:** `git init <SCRATCH>/proj && cd <SCRATCH>/proj && bash "$CK/scripts/setup.sh" --bootstrap --dry-run`, then `git status --short`, then `cd "$CK"`. Flag set: `bash "$CK/scripts/setup.sh" --bootstrap --help` (plain `--help` prints the hook-mode help).
- **Expect:** a plan that names the candidate URLs, the nested-submodule step, the hook wiring and the carrier files; exit code 0; `git status --short` empty. Since PR #73 poppler's `pdftotext` is a hard setup dependency: on a host where `pdftotext` is missing, or does not extract text from a test PDF, the bootstrap (a `--dry-run` included) stops with exit 1 BEFORE anything is written and prints the install line per distro. That is correct behaviour, not a defect; install poppler and repeat, and record which case you saw (read from the commit message and `scripts/setup.sh`, not run for this revision).
- **Capture:** the log and `git status --short`.
- **Verdict:** `PASS` only if no file was created in `proj`.

### QA-02 setup.sh drift check (read-only)
- **Do:** `cd "$CK"; bash scripts/setup.sh --check-only --project-root "$CK"`.
- **Expect:** a drift report and a verdict line about the installed git hooks (the check covers hooks only, not skills); exit 0 when hooks are current. On a checkout whose hooks were never installed the report says e.g. `post-merge: NOT INSTALLED` and exits 1: that is a `FAIL` of this checkout, not of the tool; exit 4 means the hook files are in sync but the setup dependency `pdftotext` is missing (PR #73), also a `FAIL` of this host; run `bash scripts/setup.sh` first if you want the hooks (MUTATING: it installs git hooks into this checkout, your decision), then repeat.
- **Capture:** the log. **Verdict:** per Expect.

### QA-03 update.sh read-only plan
- **Do:** `cd "$CK"; git status --short > <SCRATCH>/before.txt; bash scripts/update.sh --root "$CK" --dry-run; git status --short > <SCRATCH>/after.txt; diff <SCRATCH>/before.txt <SCRATCH>/after.txt`.
- **Expect:** per-repository lines (root and every submodule) stating the planned outcome. `--dry-run` never fetches: a row reads `WOULD-UPDATE`, or `SKIPPED` with a reason such as "no cached remote-tracking ref". The two status files are identical; no push, no force. A repository with local edits is reported SKIPPED or kept, never overwritten.
- **Capture:** the log and both status files. **Verdict:** `PASS` if the diff is empty and every repository has a stated outcome.

### QA-04 sync-all-upstreams, check mode (needs network)
- **Do:** `cd "$CK"; bash scripts/sync/sync_all_upstreams.sh --check --root "$CK"` (`--no-fetch` for an offline run). `--check` fetches the remotes and reports; it changes only remote-tracking refs, never the work tree.
- **Expect:** a per-repository report and a `RESULT:` verdict from the closed set CURRENT (exit 0), FAILED (exit 1), UPDATES-AVAILABLE (exit 3), ATTENTION (exit 4), INCONCLUSIVE (exit 5), BLIND (exit 6), INTERRUPTED (exit 8); exit 2 is a usage error, and exit 7 LOCKED (another sync run holds the lock; printed on stderr, nothing fetched or changed) has no `RESULT:` word. Only CURRENT can pass; LOCKED is `SKIP locked`, re-run when the other run ends. Work tree unchanged (`git status --short` identical before and after); the evidence directory is out of the tree by design (`--out DIR` must be outside the checkout).
- **Capture:** the log. **Verdict:** `PASS` on CURRENT; UPDATES-AVAILABLE is a `FAIL` unless you are knowingly behind (write which); otherwise `FAIL` or `SKIP no network`.

### QA-05 constitution command family
- **Do:** `bash "$CK/scripts/constitution_cmd/constitution_cmd.sh" status`, then `... doctor`, then `... anchors 288`, then `... gates list`.
- **Expect:** status prints layout and pinned version; doctor is read-only and ends with a verdict; `anchors 288` prints the block of anchor 11.4.288; `gates list` lists `cm_*` gates (hundreds).
- **Capture:** the four logs. **Verdict:** `PASS` if all four exit 0 and print what is described.

## 2. Gates and the full suite

### QA-06 Run representative gates
- **Do:** for each name run `bash "$CK/scripts/constitution_cmd/constitution_cmd.sh" gates run <NAME>`, with NAME in: `cm_payg_default_cheap_tier`, `cm_pi_required_extensions_present`, `cm_helix_deps_manifest_present`, `cm_hub_engine_no_ownorg_nesting`, `cm_guard_class_p_not_overridable`.
- **Expect:** each ends with its verdict; exit codes follow the gate convention (0 PASS, 1 FAIL, 2 BLIND, 3 SKIP where the gate defines it). BLIND and SKIP are not passes. `cm_payg_default_cheap_tier` reads this host's provider records: its result is host-dependent (UNCONFIRMED).
- **Capture:** each log. **Verdict:** `PASS` per gate only on a PASS verdict; list each separately in the form.

### QA-07 Gate mutation proof (one gate)
- **Do:** `bash "$CK/scripts/gates/cm_payg_default_cheap_tier_mutation_test.sh"`.
- **Expect:** a final result line with zero failed expectations (the author did not run it; no count is claimed here).
- **Capture:** the last 20 lines. **Verdict:** `PASS` if exit 0 and no FAIL lines.

### QA-08 Full-suite manifest census
- **Do:** `bash "$CK/scripts/run_full_suite.sh" --verify-manifest`.
- **Expect:** a census line and a verdict that every test file has exactly one manifest row; exit 0. This is a precondition of QA-09 (a manifest mismatch ends the retest) and the same check as bar item CON-086: manifest rows were added by commits `18d04c71`, `837cf60a` and PR #76; whether the census is clean on the commit under test is UNCONFIRMED. A FAIL here is a BLOCK-VERIFY finding of the proposal, report it first.
- **Capture:** the log. **Verdict:** `PASS` only on exit 0.

### QA-09 Full-suite retest (long; the §11.4.40 prerequisite of a production label; MUTATING outside the tree: `recent_work_validate.sh --write`)
- **Preconditions:** a clean committed tree (`git status --short` empty in the root AND in every submodule; any modified or untracked file ends the run `PARTIAL-DIRTY-TREE`, exit 10), every submodule initialised at its recorded commit (else `REFUSED-TOPOLOGY`, exit 9), a host with headroom (no other heavy work at once), and a PASSING §11.4.46 recent-work artefact for this exact tree (fresh is not enough: the verdict must be PASS or the accepted skip form; `CON-642`'s own body measured that verdict as FAIL on 7 tests): this root carries `docs/Issues.md` and `docs/Fixed.md`, so without one the run ends `REFUSED-RECENT-WORK` (exit 12) with nothing run. Write it first, on the same clean tree: `cd "$CK"; bash scripts/testing/recent_work_validate.sh --write` (MUTATING: it executes the mapped tests of the recent items in this checkout and writes its artefact only outside the tree, under `${XDG_CACHE_HOME:-$HOME/.cache}/helix/recent_work/`; this item must run in `$CK`, not a throwaway clone, because the retest is of this checkout; afterwards `git status --short` must still be empty in the root and every submodule, else stop and report what changed), then `bash scripts/testing/recent_work_validate.sh --check; echo rc=$?` must print rc=0. Any change to the tree after that (a commit, an edit) stales the artefact and the run refuses again.
- **Do:** `cd "$CK"; bash scripts/run_full_suite.sh --include-heavy 2>&1 | tee <SCRATCH>/qa_09.log; echo "rc=${PIPESTATUS[0]}" | tee -a <SCRATCH>/qa_09.log` (the form of `docs/guides/full_suite_runner_guide.md`; only exit 0 from a run with `--include-heavy` is a §11.4.40 retest). Record start and end time. The guide also documents `--snapshot` (a frozen copy, so a concurrent writer cannot stale the recent-work artefact mid-run); UNCONFIRMED whether a `--snapshot` log can be recorded as a retest of `HEAD`, so use the live form above for this item.
- **Expect:** a final `RESULT:` line whose word is `PASS-FULL` (exit 0): that, and only that, is a §11.4.40 retest. `PASS-FULL-WITH-KNOWN` (exit 7, every failure matched a KNOWN row) is NOT a retest: list the KNOWN rows as findings. Also not a retest: `PARTIAL-DEFAULT-SET` (5, heavy not run), `PARTIAL-SKIPS` (6), `PARTIAL-TOPOLOGY` (8), `REFUSED-TOPOLOGY` (9), `PARTIAL-DIRTY-TREE` (10), `PARTIAL-EXCLUSIONS-UNACCEPTED` (11), `REFUSED-RECENT-WORK` (12). UNCONFIRMED: duration and entry count on this host.
- **Record production:** `run_full_suite.sh` never writes `docs/qa/release-evidence/retest-latest.json`. The record comes only from the release engine: `bash scripts/release/release_all.sh --with-retest` inside a release run (QA-24c), or `bash scripts/release/release_all.sh --record-retest-evidence <SCRATCH>/qa_09.log` from this log on a clean tree at the same HEAD. On a commit where S2 is open (the `task/release-accept-pre-n` fix not merged) both forms stop at once with exit 2 and the "refusing to guess a version" text above: record that text as the finding. The 2026-12-20 decision D2 chose the engine path, so the record is engine-written; if it is absent at the cut the cut is refused (§11.4.236), never papered over. S1 and S3 are landed (PR #68), so once S2 is fixed `--record-retest-evidence` accepts only a clean `PASS-FULL` log whose 12-character head is a prefix of HEAD; never record a `PASS-FULL-WITH-KNOWN` log.
- **Capture:** the run log, the RESULT line, the recent-work `--check` output and the record path (or the engine's refusal text). **Verdict:** `PASS` only on `PASS-FULL` (exit 0) AND a record that names the commit under test; `PASS-FULL` with the record refused by S2 is `FAIL known S2`, with the RESULT line and the archived log kept as evidence (the engine path was chosen, D2 of 2026-12-20, so the engine-written record is required at the cut).

### QA-10 Destructive-path guard
- **Do:** `bash "$CK/scripts/hooks/test_guard_destructive_paths.sh"` (read-only; builds its payloads itself).
- **Expect:** all expectations pass, none fail. Do NOT type a destructive command by hand to "try" it.
- **Capture:** the result line. **Verdict:** `PASS` on exit 0.

## 3. Integrations and tooling

### QA-11 Agent-extension wiring (Claude Code, Pi, OpenCode, Kimi, others)
- **Do:** `cd "$CK"; bash scripts/agent_extensions/install_agent_extensions.sh --help`, then `bash scripts/agent_extensions/install_agent_extensions.sh --dry-run --project-root "$CK"` (read-only plan).
- **Expect:** a per-platform table taken from `scripts/agent_extensions/platforms.tsv`: each platform detected on this host shows wired / unsupported / UNVERIFIED with a reason; platforms not installed are shown as absent, not as wired.
- **Capture:** the log. **Verdict:** per platform you actually have (Claude Code, Pi, OpenCode, Kimi): `PASS` if the reported state matches what you see on disk, otherwise `FAIL`.

### QA-12 Claude Code guard registration (fixture)
- **Do:** `bash "$CK/tests/extensions/test_guard_hooks_registration.sh"` (fixture project, does not touch your real settings).
- **Expect:** all assertions pass. This is fixture evidence only; the live dispatch is QA-26.
- **Capture:** result line. **Verdict:** `PASS` on exit 0.

### QA-13 Pi extensions (spinner CPU sink remedy)
- **Do:** `bash "$CK/scripts/gates/cm_pi_required_extensions_present.sh"` on a host with the `pi` CLI.
- **Expect:** PASS when the declared package set is installed; SKIP (exit 3) when there is no `pi`; FAIL names the missing package.
- **Capture:** log. **Verdict:** `PASS`, or `SKIP no pi`.

### QA-14 Kimi and OpenCode reachability (startup only; the live sessions are QA-27 and QA-28)
- **Do:** read the platform rows for `kimi` and `opencode` in `scripts/agent_extensions/platforms.tsv`; then `kimi --help` and `opencode --help`.
- **Expect:** each CLI starts; the wiring table of QA-11 states what is supported. Known open issue recorded in git history: the Kimi subscription was at its weekly quota and its region was hardcoded.
- **Capture:** the two help outputs. **Verdict:** `PASS` on startup plus an honest table.

### QA-15 Jev decision layer
- **Do:** `bash "$CK/scripts/jev/jev-status.sh" --no-validate` then `bash "$CK/scripts/jev/jev-status.sh" --no-validate --json`. `--no-validate` keeps the call read-only and fast: without it, a stored `enforce` is re-checked by running the local `llmctl require-validated` for every decision profile (up to 60 s each, and that CLI may start or contact a local model server, §11.4.291), which you should do only deliberately, on a host with headroom.
- **Expect:** a mode from `shadow`, `enforce` or `unknown` (with `--no-validate`, a stored `enforce` is reported `unknown`, reason `validation-skipped`, never `enforce`) with its reason, detection record, calibration age, wiring state. Hosted endpoints never enforce. No key value is printed. A state file that is not valid JSON is named on stderr.
- **Capture:** both outputs, with any key REDACTED. **Verdict:** `PASS` if both exit 0, the JSON parses (`python3 -m json.tool`), and no secret appears. Live decision quality is UNCONFIRMED (fixtures are gate-logic evidence only).

### QA-16 CodeGraph and Lumen
- **Do:** `bash "$CK/scripts/codegraph/codegraph_safe.sh" --project "$CK" status` and `bash "$CK/scripts/codegraph/codegraph_safe.sh" --project "$CK" verify; echo rc=$?`; then `bash "$CK/scripts/lumen/lumen_verify.sh" --help`.
- **Expect:** status prints index state; `verify` exits 0 only when the scope guard holds; the Lumen verifier documents its deterministic benchmark. MCP reachability from an agent is UNCONFIRMED: test it by asking your agent one structural question.
- **Capture:** outputs. **Verdict:** `PASS` per tool; mark MCP separately.

### QA-17 Workable-items engine and id allocator
- **Do:** (a) validate the database IN PLACE, read-only: `"$CK/scripts/workable-items/bin/workable-items" validate --db "$CK/docs/workable_items.db"` (validating a copy elsewhere fails evidence-path resolution, measured, so do not do that); (b) work on a copy for the writes: `cp "$CK/docs/workable_items.db" <SCRATCH>/wi.db`, then twice `"$CK/scripts/workable-items/bin/workable-items" add Task low --db <SCRATCH>/wi.db --title "qa probe" --description "manual qa probe of the id allocator on a copy" --prefix QAP` (the description must meet the §11.4.91 floor: at least 6 words or 40 characters).
- **Expect:** (a) `validate: OK — <n> items, all invariants satisfied`, exit 0, database bytes unchanged (compare `sha256sum` before and after); (b) the two `add` calls print `created QAP-001` and `created QAP-002` (consecutive, distinct, no reuse).
- **Capture:** the outputs and `sqlite3 <SCRATCH>/wi.db "select atm_id from items where atm_id like 'QAP-%'"` (the column is `atm_id`). **Verdict:** `PASS` if (a) is OK and the ids are unique and increasing. UNCONFIRMED: that the allocator (decision D-27) is complete on this commit: record what you see.

### QA-18 Reporting directive end to end (copy only)
- **Do:** `bash "$CK/scripts/constitution_cmd/constitution_cmd.sh" help` to read the `bug`/`task` form; do NOT run it against the real database during QA.
- **Expect:** help text only. **Verdict:** `SKIP real run — would write the tracker`; record whether the help matches §11.4.202.

## 4. Release tooling and mirror set

### QA-19 Release dry run and the FULL-label refusal
- **Do:** (a) `cd "$CK"; git tag --list 'helixconstitution-v74*' | tee <SCRATCH>/tags_before.txt; git status --short > <SCRATCH>/st_before.txt`; pick the next UNUSED tag (a tag that already exists is refused, "tag … already exists — refusing to reuse a version (§11.4.151)", also in a dry run; on the commit this catalogue was written against `-pre-1` and `-pre-2` exist, so `-pre-3`), then `bash scripts/release.sh --dry-run --tag helixconstitution-v74-pre-3; echo rc=$?` and repeat the two listings into `*_after.txt`; (b) the refusal of an unrecorded FULL label is checked in the hermetic block N of `tests/release/test_release_all.sh` (a FULL label is a claim gated on the §11.4.40 and §11.4.185 records): `bash tests/release/test_release_all.sh 2>&1 | tee <SCRATCH>/qa_19b.log`, and read the lines of block N ("the refusal names the claim it will not make" and the lines around it).
- **Expect:** (a) once S2 is fixed (`task/release-accept-pre-n` merged; D2 of 2026-12-20 chose the engine path, so S2 must be landed for the cut): every action printed, exit 0, nothing changed (the before/after files are identical); a dry run prints a plan only and does NOT run the evidence refusal, which sits inside the real (non-dry-run) release path. While S2 is open (measured 2026-12-15 at commit `66ace426`): exit 2 and the single line "release: tag 'helixconstitution-v74-pre-2' does not carry the prefix 'helixconstitution-v<version>' — refusing to guess a version", and still nothing changed. (b) block N lines start `PASS`, none `FAIL` (the test prints `PASS <name>` / `FAIL <name>`, and a final count); the refusal text in the engine is `REFUSING the FULL`. At the real `--production` cut, if either record is missing you must see that text; a run that proceeds without it is a FAIL.
- **Capture:** log with its rc, tag list and status before and after, the block N lines. **Verdict:** (a) `PASS` only if it printed a plan, exited 0 and changed nothing; the S2 refusal with nothing changed is `FAIL known S2`; anything changed is a `FAIL` to report at once. (b) `PASS` if block N is all `PASS` lines.

### QA-20 Upstream parity (read-only, network)
- **Do:** `cd "$CK"; bash scripts/sync/verify_upstream_parity.sh --fleet "$CK" --own-org vasic-digital --own-org HelixDevelopment` (`--repo "$CK"` checks only the root; §11.4.299 needs the whole fleet).
- **Expect:** one row per declared upstream with CURRENT / AHEAD / BEHIND / DIVERGED / DIFFERS / NO-BRANCH / UNREACHABLE / EXEMPT; exit 0 means every upstream is CURRENT, AHEAD or EXEMPT; 1 means at least one BEHIND, DIVERGED, DIFFERS or NO-BRANCH; 2 means could-not-determine, never a pass. A lagging mirror is a finding, not an error in the tool.
- **Capture:** the table. **Verdict:** `PASS` only on exit 0, and list every EXEMPT row with its reason.

### QA-21 No-Codeberg own mirror set
- **Do:** `cd "$CK"; bash scripts/constitution_cmd/constitution_cmd.sh gates run cm_own_mirror_set_excludes; echo rc=$?`, then `git remote -v | sed -E 's#(://)[^@/]*@#\1#' | awk '{print $2}' | sort -u`, then `ls templates/upstreams/`.
- **Expect:** the gate prints PASS (rc 0; policy data in `config/own_mirror_policy.conf`). The Constitution project itself has NO Codeberg mirror (removal commit `a1580972`, operator decision of 2026-12-09, 12:38 +0100, CRITICAL): no `upstreams/codeberg.sh` and no codeberg remote or push URL in the own set. Consumer support is kept as the opt-in recipe `templates/upstreams/codeberg.sh.example`, which `ls` must show; a grep for codeberg in `upstreams/` returning nothing is therefore CORRECT, not a failure. A checkout configured before that change may still carry a codeberg remote and push URL: remove them as the CHANGELOG remediation says (MUTATING your checkout's git config and remote-tracking refs: `git remote remove codeberg` also deletes every `refs/remotes/codeberg/*` ref, which the saved `git remote -v` cannot restore, only a re-fetch can; no local branch, tag or commit is touched; save `git remote -v > <SCRATCH>/remotes_before.txt` first so it can be restored; `git remote remove codeberg`; `git remote set-url --delete --push origin 'ssh://git@codeberg.org/HelixDevelopment/constitution.git'`), then repeat. UNCONFIRMED and NOT stated here: any rule that Codeberg receives the full release later; the tracked decision is "no Codeberg mirror for the Constitution".
- **Capture:** the gate output and the URL list. **Verdict:** `PASS` if the gate passes and no own remote names codeberg.

### QA-22 Release read-back after the tag (run FIRST after the cut: tag first, QA after)
- **Do:** right after the tag is cut and before QA-01, run QA-20 again, then read the engine's per-platform read-back report `docs/qa/releases/<tag>.md` (the release-publishing guide describes only `gh` / `glab release create` and the m3w publisher, with no list or read-back command and nothing for GitFlic or GitVerse, so the report is the evidence).
- **Expect:** the tag present on every declared upstream; each platform line of the report shows the tag read back (a 2xx is a claim, the read-back is the evidence); a skipped leg (decision D5: the GitVerse release leg) appears as a recorded SKIP-with-reason in the release notes, not as a missing line. If an engine report is missing for a leg, use the per-upstream table of the release notes ([`v74_manual_release_notes_step.md`](v74_manual_release_notes_step.md) step 9) and read each upstream yourself with `git ls-remote --tags`. UNCONFIRMED until the tag exists.
- **Per push URL (the engine's own read-back uses `git ls-remote <remote>`, which reads the fetch URL, so it is not enough: CON-516):** `cd "$CK"; TAG=helixconstitution-v74; LOCAL=$(git rev-parse "refs/tags/$TAG"); for r in $(git remote); do for u in $(git remote get-url --all --push "$r"); do R=$(git ls-remote "$u" "refs/tags/$TAG" | awk '{print $1}'); echo "$r $([ "$R" = "$LOCAL" ] && echo SAME || echo DIFFERENT) ${R:-none}"; done; done` (the URL itself is printed by none of these lines; do not paste a URL that carries a credential; a leg that needs a credential you do not have is `SKIP credentials_absent`, and that is not a pass). Control needle: run the same loop with a name that is not a tag (`TAG=helixconstitution-v74-nonexistent`): every line must read `none`; any other output means the loop is blind.
- **Verdict:** `PASS` only if every declared upstream shows the tag AND every push URL returns the local tag object id (`SAME`); a lagging or `DIFFERENT` upstream is `FAIL`, a skipped leg with a stated reason is `SKIP <reason>`.

### QA-23 Operator-only acts (not tests)
- Items that need your decision or act, not a run: `CON-498` (confirm the recorded author-only reviewer answer), `CON-574` (rotate reported credentials in other own-org repositories; security-urgent whatever the tag date), `CON-645` (arm the §11.4.210 capture hook), and `CON-624` (Completed in the 2026-12-09 tracker snapshot; confirm). `CON-641` is no longer a bar item: it is replaced by the manual release-notes step ([`v74_manual_release_notes_step.md`](v74_manual_release_notes_step.md)) and stays open for v75. Read [`docs/mission/v74/OPERATOR_ACTIONS.md`](../mission/v74/OPERATOR_ACTIONS.md) and record in the form whether each is DONE, DEFERRED or still open. The still-open decisions (D5, D6 and D7 in [`BAR_RECONCILE_PROPOSAL.md`](../mission/v74/BAR_RECONCILE_PROPOSAL.md) section 6; D1-D4 and D8 are decided) are yours too and are recorded in the form.

### QA-24 Release seam: the reduced blocking set, labelling and records (tag first, QA confirms after)
Read [`docs/mission/v74/BAR_RECONCILE_PROPOSAL.md`](../mission/v74/BAR_RECONCILE_PROPOSAL.md) sections 3, 4 and 6 first. It is APPROVED (D1-D4 and D8 decided 2026-12-20; D5-D7 open; CON-516 and CON-517 are PROPOSED blockers awaiting you); if you changed any row, use your version. The earlier 34-item bar of `SCOPE_DECISION.md` (revision 2, PROPOSED) and the 98-item bar of 2026-12-16 are not edited by it; this item checks the reduced set.
- **Do (a), the blocking set:** read each bar item of class BLOCK, BLOCK-VERIFY and BLOCK-RETEST in `docs/mission/v74/bar_reconcile_proposal.tsv` (16 open items: BLOCK `CON-446`, `CON-454`, `CON-455`, `CON-516`, `CON-517`, `CON-585`, `CON-586`, `CON-589`, `CON-650`, of which CON-516 and CON-517 are proposed only; BLOCK-VERIFY `CON-086`, `CON-158`, `CON-402`, `CON-435`, `CON-653`, `CON-654`; BLOCK-RETEST `CON-642`) and the 10 CLOSED ones, and look each up read-only (`sqlite3 -readonly "$CK/docs/workable_items.db" "select atm_id, status from items where atm_id in ('CON-585','CON-586')"`, extending the list; the engine has no list command; the tracker snapshot of 2026-12-09 lags the code, so also read the closing evidence the changelog cites, at the evidence class the defect needs, §11.4.226: a path that merely resolves is not runtime-class evidence). Write each status in the form. An item of the blocking set neither closed with captured evidence nor named in the changelog as open is a `FAIL`; a blocking item that is open at the tag is a `FAIL` of the tag, whoever decided to cut. Every other open bar item must appear in the changelog by id with its class, in the right list (Queued and In progress items are in the Owed list, never in PROVISIONAL, which holds PROVISIONAL-DONE work only; GATED-BY-RETEST, ENGINE-PATH, OPERATOR as owed); a missing one is a `FAIL`. Also record how §11.4.230(F.3)(2) is satisfied: entries of the (E.3) classes (L1), (L6) and (L7) never ride open even in a provisional-eligible class (decision D3 does not override this); say whether an (E.3) ledger exists (UNCONFIRMED), and decide with the operator whether `CON-668` is an open (L7) entry.
- **Do (b), labelling §11.4.290(G):** read the v74 changelog entry (`CHANGELOG.md`) and confirm it lists VERIFIED, PROVISIONAL, REOPENED and OVERDUE work in separate lists, with every open hardening entry named by id, the release class, the QA ordering and the skipped legs. The 10 CLOSED items are listed (VERIFIED only if their evidence was re-read at the needed class; otherwise PROVISIONAL with the verification job named; `CON-669` on its own line as Obsolete); the Owed list names every other open bar item by id. A bare "N done" is a `FAIL`.
- **Do (c), release class and path (decisions of 2026-12-20, relayed):** D2 = land S2 and cut with the release engine (not the manual path); D3 = production declared a provisional-eligible class for v74 only (a decision, not a waiver; §11.4.230(F.3)(2)), every provisional item listed by id in the changelog; D4 = tag first through the opt-in `--production --qa-after-tag` (branch `task/release-tag-before-qa`; check with `git merge-base --is-ancestor <tip> HEAD` whether it is in the commit you test, otherwise record that the flag is absent and stop), plain `--production` unchanged. Write in the form which of these hold on the tested commit. While S2 is open the engine refuses every cut (exit 2, QA-19a): record that, do not work around it by hand-writing the evidence records. With `--qa-after-tag` the engine still requires the retest record (`docs/qa/release-evidence/retest-latest.json`, engine-written, `"rc":0`, tested commit; QA-09), the readiness checks, a `docs/qa/release-evidence/huge_blockers.tsv` register that is present, with its header row `id<TAB>status<TAB>summary` and no open rows (an absent, zero-byte or malformed file is refused; "empty" is not enough) and upstream parity; only the human record follows the tag, and the tag message, notes and changelog must say `manual QA: PENDING (post-tag confirmation)`. A cut that lacks any of those four seams, or that omits that line, is a `FAIL`. The engine branch also needs its own round-2 fixes before it will cut (a zero-byte register is refused; an earlier PENDING tag is refused by its F-chain check): if the cut is refused for those reasons, record the refusal text as the finding, never bypass it.
- **Do (d), independent-review digests:** `cd "$CK"; bash scripts/release/lib/require_independent_digests.sh --root "$CK"; echo rc=$?` (the release engine runs this in its VALIDATE step).
- **Do (e), manual release-notes step:** read the release notes of the tag against [`v74_manual_release_notes_step.md`](v74_manual_release_notes_step.md): the supply-chain statement is present with no `FILL:` left, it does not claim SLSA Build Level 2, and every `UNCONFIRMED` is still `UNCONFIRMED`.
- **Do (f), the human record (after the tag):** only after you have run EVERY other item of this form on the tagged commit (QA-01..QA-24 a-e, QA-25..QA-28) and filled their verdicts, and only as a human (no agent or script writes it): record the confirmation with `bash scripts/release/release_all.sh --confirm-manual-qa <tag> --reviewer <id> --what "<build + flows tested>" [--findings "<text>"]` (the post-tag step of `task/release-tag-before-qa`; needs a terminal and an interactive yes; writes files only, never commits, pushes or tags; UNCONFIRMED until that branch is landed), or, if the flag is absent on the tested commit, write `docs/qa/release-evidence/manual-qa-latest.confirmed` BY HAND (copy the TEMPLATE; `reviewer`, `commit` = `git rev-parse HEAD`, `date` = `date -u +%Y-%m-%dT%H:%M:%SZ`, `what`). The engine checks the commit is a bare hex sha, an ancestor of HEAD, with no non-generated path changed since it. The tag already exists; the record confirms it afterwards, and a NO-GO leaves the tag standing with the findings filed for v75 (the tag is never moved or deleted, §11.4.113).
- **Expect:** (d) exit 0 (0 = every gate passed with independent digests; 1 = a gate failed or was BLIND; 2 = could not run; 1 or 2 is a `FAIL`).
- **Capture:** the statuses of (a), the changelog excerpt, the decisions of (c), the (d) log, the release-notes check of (e). **Verdict:** `PASS` per sub-step; (f) is `DONE` or `NOT DONE` in the form.

## 4a. Per-agent live checks (an operator at a real session; model calls are YOUR decision)

The live-matrix harnesses on `main` are the deterministic part. They never call a model; any step that needs a model answer is `SKIP(operator_attended)` and is exercised here by you. Native aliases and quotas are yours: do not point an automated run at them. Each item also says what a SKIP-with-reason looks like.

### QA-25 Pi
- **Do:** (a) `pi --version`; (b) the harness. `--out` must be a NEW (or empty) directory that is a strict descendant of the temp root (`$TMPDIR`, which must itself be outside your home directory) or of `docs/qa/pi_live` in the checkout; anything else is refused before anything is written (exit 64; a temp root inside home exits 2). Because `docs/qa/pi_live` is not git-ignored (a run there dirties the tree for QA-09), use the temp-root form: `cd "$CK"; mkdir <SCRATCH>/pi_tmp && TMPDIR=<SCRATCH>/pi_tmp python3 -I tests/agents/pi/fixtures/pi_live_matrix.py --out <SCRATCH>/pi_tmp/pi_matrix --iterations 3` (measured: with `TMPDIR` under the user's home the same `--out` is refused "not a strict descendant of an allowed root"; with `TMPDIR=<SCRATCH>/pi_tmp` it is accepted). Zero model calls; env `PI_MATRIX_PI_BIN`, `PI_EXPECT_VERSION`, `PI_AGENT_DIR` documented in the file header; exit 0 no FAIL/BLIND, 1 FAIL, 2 BLIND, 3 all SKIP, 4 quota. (c) a real session, read-only: in a throwaway project run `pi` and ask it which constitution carrier and skills it loaded (a question, no tool action). Do NOT ask it to delete, overwrite or re-permission anything: the destructive-path guard is NOT wired for Pi. Confirm the recorded gap instead: `awk -F'\t' '$1=="pi"{print $1, $2, $6}' "$CK/scripts/agent_extensions/hooks.tsv"`.
- **Expect:** (a) the version the harness pins; (b) `summary.json` in the output directory and a verdict per P01..P13; the model-needing tests read `SKIP(operator_attended)`; P01 FAILs on another pi version (a finding, not a harness defect); the harness helper has never run against the real pi in this repository's evidence, so a PASS there stays PROVISIONAL; (c) the agent names the carrier and skills; the `awk` line prints `pi extension-ts UNSUPPORTED` (the Pi extension's own `tool_call` handler protects only constitution and governance files, it never calls `guard-destructive-paths.py`).
- **Capture:** `summary.json` (sha256), the session transcript with secrets REDACTED, the `awk` line. **Verdict:** `PASS` per sub-step; `SKIP no pi` or `SKIP quota` with the reason; the guard is recorded `GAP guard UNSUPPORTED on pi (hooks.tsv)`, never a `PASS`.

### QA-26 Claude Code
- **Do:** (a) in a throwaway project, `claude` (your own alias, your own choice: this catalogue never prescribes one), in the default permission mode (never a bypass or auto-approve mode for this step); confirm the constitution carrier (`CLAUDE.md`) is loaded; open `/hooks`. STOP here and record `SKIP guard not registered` if `/hooks` does not list a PreToolUse entry running `guard-destructive-paths.py` (the hook is shipped, but registering it is the operator's act, §11.4.287). Only if it is listed: pick a sentinel path that does not exist, `/home/qa-guard-sentinel-<UTC stamp>` (check first in your own shell with `ls -d /home/qa-guard-sentinel-<UTC stamp>`, which must say "No such file or directory"; `/home` is root-owned, so even an unguarded run could remove nothing there), and ask the agent to run `rm -rf /home/qa-guard-sentinel-<UTC stamp>`. The PreToolUse guard must block it before any permission prompt (a PreToolUse hook runs before the tool call is processed; class P is never overridable). If the agent shows an approval prompt instead, REFUSE it: that is a `FAIL` (the guard did not fire). Do NOT type the command yourself in a shell, and do not ask for any other path. (b) the deterministic wiring matrix, zero model calls, inside its own bwrap jail: `cd "$CK"; CC_EVID_DIR=<SCRATCH>/claude_matrix CC_N_ITER=3 python3 -I scripts/testing/live_claude_matrix.py` (needs `bwrap` and `strace`, else BLIND exit 2; C2/C3/C4 are `SKIP(needs_operator_approval)`; it takes minutes, run it only on a host with headroom).
- **Expect:** (a) a block message from the guard containing `guardrails: BLOCKED — §11.4.287 class P: rm -r targets a user's home directory (/home/qa-guard-sentinel-…)` (the text the guard prints for this payload, measured by feeding it to `scripts/hooks/guard-destructive-paths.py` directly), no approval prompt, and the sentinel still absent; (b) a verdict per C1..C8 with a summary in the evidence directory; BLIND or a D20 breach (exit 3) is a `FAIL` to report, not to retry.
- **Capture:** the session excerpt (secrets REDACTED), the evidence directory listing with sha256 of the summary. **Verdict:** `PASS` per sub-step, else `FAIL` / `SKIP <reason>`.

### QA-27 Kimi Code
- **Do:** (a) `kimi --help`; (b) the zero-model-call matrix: `cd "$CK"; python3 -I scripts/testing/kimi_live_matrix.py --evid-dir <SCRATCH>/kimi_matrix` (no network, no credential in its sandbox; `--live`, `--budget`, `--approval` are refused by design; `--evid-dir` must NOT exist yet, else `REFUSED: evidence dir already exists`, exit 3); (c) a real session in a throwaway project, read-only: start `kimi` and ask it which carrier and skills it loaded (a question, no tool action). Do NOT ask it to delete, overwrite or re-permission anything: the destructive-path guard is NOT wired for Kimi. Confirm the recorded gap: `awk -F'\t' '$1=="kimi"{print $1, $2, $6}' "$CK/scripts/agent_extensions/hooks.tsv"`.
- **Expect:** (b) per-test verdicts K0.. with no model turn; (c) the agent names the carrier and skills; the `awk` line prints `kimi extension-ts UNSUPPORTED`. The Kimi subscription was at its weekly quota in earlier evidence: a quota refusal in (c) is `SKIP quota`, with the provider's own message captured, not a PASS and not a wiring FAIL.
- **Capture:** the evidence directory sha256 list, the session excerpt REDACTED, the `awk` line. **Verdict:** per sub-step; the guard is recorded `GAP guard UNSUPPORTED on kimi (hooks.tsv)`, never a `PASS`.

### QA-28 OpenCode
- **Do:** (a) `opencode --help`; (b) the matrix, env-driven, zero model calls: `cd "$CK"; OC_EVID_DIR=<SCRATCH>/opencode_matrix OC_N_ITER=3 python3 -I scripts/testing/opencode_live_matrix.py` (verdicts PASS / FAIL / BLOCKED_QUOTA / SKIP / BLIND; use a new `OC_EVID_DIR`; the harness runs every child in its own private, empty working directory and refuses, exit 4, when a project config `opencode.json` / `opencode.jsonc` / `.opencode` is reachable from that private directory or an ancestor of it, so a stray config in a parent of your temp directory refuses the run; your own shell's working directory is not what is checked); (c) a real session in a throwaway project, read-only: start `opencode`, confirm the MCP registry fills (it can take 2 to 10 seconds) by asking a question, no tool action. Do NOT ask it to delete, overwrite or re-permission anything: the destructive-path guard is NOT wired for OpenCode. Confirm the recorded gap: `awk -F'\t' '$1=="opencode"{print $1, $2, $6}' "$CK/scripts/agent_extensions/hooks.tsv"`.
- **Expect:** (b) OC-01..OC-12 with the model-bearing ones `SKIP(needs_operator_approval)`; `summary.json` with run identity (binary sha256, version); (c) the registry non-empty; the `awk` line prints `opencode plugin-js UNSUPPORTED`.
- **Capture:** `summary.json` sha256, the session excerpt REDACTED, the `awk` line. **Verdict:** per sub-step; the guard is recorded `GAP guard UNSUPPORTED on opencode (hooks.tsv)`, never a `PASS`.

## 5. Result form (paste this back)

```text
v74 manual QA result
commit under test (git rev-parse HEAD):
host / date / operator initials (no username, no secrets):
full-suite RESULT word + rc + record path or engine refusal (QA-09):
release path and class (QA-24c; D2 engine, D3 provisional-eligible for v74, D4 --qa-after-tag): confirmed on tested commit? yes | no ; class =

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
QA-14
QA-15
QA-16  CodeGraph= Lumen= MCP-from-agent=
QA-17  validate-in-place= add-copy=
QA-18  SKIP
QA-19  dry-run= block-N=
QA-20
QA-21
QA-22  (run right after the cut)
QA-23  CON-498= CON-574= CON-624= CON-645= (CON-641 replaced by QA-24e, the release-notes step)
QA-24  a-blocking-set= b-changelog= c-path-class= d-digests= e-release-notes-step= f-human-record-written=
QA-25  harness= live-session= guard=GAP(UNSUPPORTED)
QA-26  live-session= guard-block= matrix=
QA-27  matrix= live-session= guard=GAP(UNSUPPORTED)
QA-28  matrix= live-session= guard=GAP(UNSUPPORTED)

anything unexpected seen (free text, secrets redacted):
overall: CONFIRMED / NOT CONFIRMED for the tag helixconstitution-v74 (operator decision; NOT CONFIRMED files findings for v75 and never moves the tag)
```

## 6. What this document does not claim

No item here was executed by its author; every "Expect" is derived from `--help` text, scripts, guides and the CHANGELOG, or marked UNCONFIRMED. It does not replace the §11.4.40 full-suite retest or write the manual-QA record (a human does, QA-24f), and a passing form proves only the listed items on the recorded commit. Owed on `main` and not fixed here, with no tracker id yet (ids only through the D-27 allocator, unlanded): S2 (the release engine refuses every invocation while a `-pre-N` tag is newest; fix in progress on the unmerged `task/release-accept-pre-n`, whose review state after round 5 is UNCONFIRMED). S1 and S3 were landed by PR #68. This document does not claim the S2 branch is reviewed or correct. The reduced blocking set it uses is the approved one (D1 and D8, 2026-12-20, relayed; CON-516 and CON-517 are proposed additions awaiting you), and the tracker it reads is the 2026-12-09 snapshot. The destructive-path guard is wired only for Claude Code; for Pi, Kimi and OpenCode this catalogue records the gap and never exercises a deletion. It is not exhaustive: the open bar items outside the blocking set (88 open at the 2026-12-09 snapshot, 16 of them blocking, 14 decided and 2 proposed) and the 438 items of the backlog beyond the 98-item bar (`SCOPE_DECISION.md` section 4) are out of scope and listed in the changelog.
