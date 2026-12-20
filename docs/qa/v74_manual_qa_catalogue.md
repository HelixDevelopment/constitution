# v74 manual QA catalogue (§11.4.185) — for the operator, before the tag `helixconstitution-v74`

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-09 |
| Last modified | 2026-12-18T06:14:48Z |
| Status | draft — prepared, NOT yet run by anyone; no result below is a claim |
| Audience | the operator (a person), at a terminal, in a checkout of this repository on the commit that will be tagged |
| Authority | §11.4.185 (manual QA is the final human gate), §11.4.236 (absence of a verdict blocks), §11.4.262 (machine-created evidence), §11.4.6 (no guessing), §11.4.212 (reachable from README), §11.4.290(G) (release labelling) |
| Issues | no tracker id: S1, S2 and S3 (section 0) are owed on `main` and are being fixed on unmerged vehicles, S1 and S3 on `task/retest-evidence-head-length`, S2 on `task/release-accept-pre-n`; they are not filed by hand because ids are minted only through the collision-free allocator (D-27, see `docs/findings/v74_wrapup_unfiled_items_2026-12-09.md` U1/U2); evidence [`docs/mission/v74/evidence/qa_catalogue_r3_release_engine_findings.txt`](../mission/v74/evidence/qa_catalogue_r3_release_engine_findings.txt) |
| Fixed | none |
| Continuation | the operator returns the result form (section 5); the operator, a human, then writes `docs/qa/release-evidence/manual-qa-latest.confirmed` by hand from the TEMPLATE in that directory (reviewer, `git rev-parse HEAD` of the tested commit, UTC date, what was exercised). No agent, script or engine writes that record; an agent only files the returned form as evidence |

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

- Work in a throwaway clone for anything marked MUTATING; read-only items may run in the main checkout. Never print or paste a key, token or password; if a command output contains one, replace the value with `REDACTED` in the result form.
- Run from the repository root, `CK` below. Replace `<SCRATCH>` with an empty directory you create OUTSIDE the checkout (a file inside it makes the tree dirty, which ends QA-09 `PARTIAL-DIRTY-TREE`) and OUTSIDE your home directory (the Pi harness of QA-25 refuses a write root inside home), for example under `/mnt/DATA7TB/claude-tmp/`. Give every item that writes evidence its own NEW, not yet existing subdirectory: several harnesses refuse an existing or non-empty output directory (QA-25, QA-27).
- Never ask a live agent to delete, overwrite or re-permission anything during this QA. The destructive-path guard (§11.4.287) is wired only for Claude Code; for Pi, Kimi and OpenCode `scripts/agent_extensions/hooks.tsv` records it `UNSUPPORTED`, so those items check the gap is recorded instead (QA-25, QA-27, QA-28). The one live guard check (QA-26a) uses a path that does not exist under the root-owned `/home`, so nothing can be removed even if the guard fails.
- Each item: **Do** (commands), **Expect** (what you should see), **Capture** (what to keep), **Verdict** (you write `PASS`, `FAIL` or `SKIP <reason>`). A `SKIP` is never a pass. An item whose expected text below is marked UNCONFIRMED was not run by the author: judge by the intent line, not the literal text.
- Capture command (bash only; zsh has no `PIPESTATUS`): `cmd 2>&1 | tee <SCRATCH>/qa_<ID>.log; echo "rc=${PIPESTATUS[0]}" | tee -a <SCRATCH>/qa_<ID>.log`.
- Set `CK=$(git rev-parse --show-toplevel)` once, and `cd "$CK"` at the start of every item (QA-01 leaves you in the scratch project). Record `git rev-parse HEAD` in the result form: the verdicts apply to that commit only.
- Known open defects, owed on `main` and NOT fixed by this document (evidence `docs/mission/v74/evidence/qa_catalogue_r3_release_engine_findings.txt`). They have no tracker id yet: ids are minted only through the collision-free allocator (D-27), and the fix branches below are not merged, so on the commit you test they are open unless `git merge-base --is-ancestor <branch tip> HEAD` says the fix is in:
  - S2 (fix in progress, unmerged, on `task/release-accept-pre-n`): while a `helixconstitution-v74-pre-N` tag is the newest tag, `scripts/release/release_all.sh` (and `scripts/release.sh`, which runs it) stops EVERY invocation with exit 2, `release: tag 'helixconstitution-v74-pre-2' does not carry the prefix 'helixconstitution-v<version>' — refusing to guess a version`: the dry run, an explicit `--tag`, `--production`, `--with-retest` and `--record-retest-evidence` alike (measured 2026-12-15 at commit `66ace426`, nothing changed). Until it is fixed, QA-09's record, QA-19(a) and QA-24(c) cannot pass through the engine.
  - S1 (fixed on the unmerged branch `task/retest-evidence-head-length`): `--record-retest-evidence` compares the 12-character `identity: head=` of the full-suite log with the 40-character `git rev-parse HEAD`, so it refuses every genuine log (reproduced for the comparison only; the engine path is masked by S2).
  - S3 (fixed on the same unmerged branch `task/retest-evidence-head-length`): `--record-retest-evidence` accepts any `RESULT:` word containing `PASS` (the `case … *PASS*` glob), so a `PASS-FULL-WITH-KNOWN` (exit 7) log, and also any `PARTIAL-*` line that contains the substring `PASS`, would be recorded as `"rc":0` although only exit 0 is a §11.4.40 retest.

## 1. Setup and update flows

### QA-01 Bootstrap into a fresh project (MUTATING, scratch only)
- **Do:** `git init <SCRATCH>/proj && cd <SCRATCH>/proj && bash "$CK/scripts/setup.sh" --bootstrap --dry-run`, then `git status --short`, then `cd "$CK"`. Flag set: `bash "$CK/scripts/setup.sh" --bootstrap --help` (plain `--help` prints the hook-mode help).
- **Expect:** a plan that names the candidate URLs, the nested-submodule step, the hook wiring and the carrier files; exit code 0; `git status --short` empty.
- **Capture:** the log and `git status --short`.
- **Verdict:** `PASS` only if no file was created in `proj`.

### QA-02 setup.sh drift check (read-only)
- **Do:** `cd "$CK"; bash scripts/setup.sh --check-only --project-root "$CK"`.
- **Expect:** a drift report and a verdict line about the installed git hooks (the check covers hooks only, not skills); exit 0 when hooks are current. On a checkout whose hooks were never installed the report says e.g. `post-merge: NOT INSTALLED` and exits 1: that is a `FAIL` of this checkout, not of the tool; run `bash scripts/setup.sh` first if you want the hooks (MUTATING: it installs git hooks into this checkout, your decision), then repeat.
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
- **Expect:** a census line and a verdict that every test file has exactly one manifest row; exit 0.
- **Capture:** the log. **Verdict:** `PASS` only on exit 0.

### QA-09 Full-suite retest (long; the §11.4.40 prerequisite of a production label; MUTATING outside the tree: `recent_work_validate.sh --write`)
- **Preconditions:** a clean committed tree (`git status --short` empty in the root AND in every submodule; any modified or untracked file ends the run `PARTIAL-DIRTY-TREE`, exit 10), every submodule initialised at its recorded commit (else `REFUSED-TOPOLOGY`, exit 9), a host with headroom (no other heavy work at once), and a FRESH §11.4.46 recent-work artefact for this exact tree: this root carries `docs/Issues.md` and `docs/Fixed.md`, so without one the run ends `REFUSED-RECENT-WORK` (exit 12) with nothing run. Write it first, on the same clean tree: `cd "$CK"; bash scripts/testing/recent_work_validate.sh --write` (MUTATING: it executes the mapped tests of the recent items in this checkout and writes its artefact only outside the tree, under `${XDG_CACHE_HOME:-$HOME/.cache}/helix/recent_work/`; this item must run in `$CK`, not a throwaway clone, because the retest is of this checkout; afterwards `git status --short` must still be empty in the root and every submodule, else stop and report what changed), then `bash scripts/testing/recent_work_validate.sh --check; echo rc=$?` must print rc=0. Any change to the tree after that (a commit, an edit) stales the artefact and the run refuses again.
- **Do:** `cd "$CK"; bash scripts/run_full_suite.sh --include-heavy 2>&1 | tee <SCRATCH>/qa_09.log; echo "rc=${PIPESTATUS[0]}" | tee -a <SCRATCH>/qa_09.log` (the form of `docs/guides/full_suite_runner_guide.md`; only exit 0 from a run with `--include-heavy` is a §11.4.40 retest). Record start and end time. The guide also documents `--snapshot` (a frozen copy, so a concurrent writer cannot stale the recent-work artefact mid-run); UNCONFIRMED whether a `--snapshot` log can be recorded as a retest of `HEAD`, so use the live form above for this item.
- **Expect:** a final `RESULT:` line whose word is `PASS-FULL` (exit 0): that, and only that, is a §11.4.40 retest. `PASS-FULL-WITH-KNOWN` (exit 7, every failure matched a KNOWN row) is NOT a retest: list the KNOWN rows as findings. Also not a retest: `PARTIAL-DEFAULT-SET` (5, heavy not run), `PARTIAL-SKIPS` (6), `PARTIAL-TOPOLOGY` (8), `REFUSED-TOPOLOGY` (9), `PARTIAL-DIRTY-TREE` (10), `PARTIAL-EXCLUSIONS-UNACCEPTED` (11), `REFUSED-RECENT-WORK` (12). UNCONFIRMED: duration and entry count on this host.
- **Record production:** `run_full_suite.sh` never writes `docs/qa/release-evidence/retest-latest.json`. The record comes only from the release engine: `bash scripts/release/release_all.sh --with-retest` inside a release run (QA-24c), or `bash scripts/release/release_all.sh --record-retest-evidence <SCRATCH>/qa_09.log` from this log on a clean tree at the same HEAD. On a commit where S2 is open (the `task/release-accept-pre-n` fix not merged) both forms stop at once with exit 2 and the "refusing to guess a version" text above: record that text as the finding and leave the record absent (absence blocks a production label, §11.4.236). Once S2 is fixed, `--record-retest-evidence` is still subject to S1 ("the log ran against … but HEAD is …") and S3 until `task/retest-evidence-head-length` is merged: never record a `PASS-FULL-WITH-KNOWN` log, even if the engine would accept it.
- **Capture:** the run log, the RESULT line, the recent-work `--check` output and the record path (or the engine's refusal text). **Verdict:** `PASS` only on `PASS-FULL` (exit 0) AND a record that names the commit under test; `PASS-FULL` with the record refused by S2/S1 is `FAIL known S2` (or `FAIL known S1`), with the RESULT line kept as evidence for a later recording.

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
- **Expect:** (a) once S2 is fixed (`task/release-accept-pre-n` merged): every action printed, exit 0, nothing changed (the before/after files are identical); a dry run prints a plan only and does NOT run the evidence refusal, which sits inside the real (non-dry-run) release path. While S2 is open (measured 2026-12-15 at commit `66ace426`): exit 2 and the single line "release: tag 'helixconstitution-v74-pre-2' does not carry the prefix 'helixconstitution-v<version>' — refusing to guess a version", and still nothing changed. (b) block N lines start `PASS`, none `FAIL` (the test prints `PASS <name>` / `FAIL <name>`, and a final count); the refusal text in the engine is `REFUSING the FULL`. At the real `--production` cut, if either record is missing you must see that text; a run that proceeds without it is a FAIL.
- **Capture:** log with its rc, tag list and status before and after, the block N lines. **Verdict:** (a) `PASS` only if it printed a plan, exited 0 and changed nothing; the S2 refusal with nothing changed is `FAIL known S2`; anything changed is a `FAIL` to report at once. (b) `PASS` if block N is all `PASS` lines.

### QA-20 Upstream parity (read-only, network)
- **Do:** `cd "$CK"; bash scripts/sync/verify_upstream_parity.sh --fleet "$CK" --own-org vasic-digital --own-org HelixDevelopment` (`--repo "$CK"` checks only the root; §11.4.299 needs the whole fleet).
- **Expect:** one row per declared upstream with CURRENT / AHEAD / BEHIND / DIVERGED / DIFFERS / NO-BRANCH / UNREACHABLE / EXEMPT; exit 0 means every upstream is CURRENT, AHEAD or EXEMPT; 1 means at least one BEHIND, DIVERGED, DIFFERS or NO-BRANCH; 2 means could-not-determine, never a pass. A lagging mirror is a finding, not an error in the tool.
- **Capture:** the table. **Verdict:** `PASS` only on exit 0, and list every EXEMPT row with its reason.

### QA-21 No-Codeberg own mirror set
- **Do:** `cd "$CK"; bash scripts/constitution_cmd/constitution_cmd.sh gates run cm_own_mirror_set_excludes; echo rc=$?`, then `git remote -v | sed -E 's#(://)[^@/]*@#\1#' | awk '{print $2}' | sort -u`, then `ls templates/upstreams/`.
- **Expect:** the gate prints PASS (rc 0; policy data in `config/own_mirror_policy.conf`). The Constitution project itself has NO Codeberg mirror (removal commit `a1580972`, operator decision of 2026-12-09, 12:38 +0100, CRITICAL): no `upstreams/codeberg.sh` and no codeberg remote or push URL in the own set. Consumer support is kept as the opt-in recipe `templates/upstreams/codeberg.sh.example`, which `ls` must show; a grep for codeberg in `upstreams/` returning nothing is therefore CORRECT, not a failure. A checkout configured before that change may still carry a codeberg remote and push URL: remove them as the CHANGELOG remediation says (MUTATING your checkout's git config and remote-tracking refs: `git remote remove codeberg` also deletes every `refs/remotes/codeberg/*` ref, which the saved `git remote -v` cannot restore, only a re-fetch can; no local branch, tag or commit is touched; save `git remote -v > <SCRATCH>/remotes_before.txt` first so it can be restored; `git remote remove codeberg`; `git remote set-url --delete --push origin 'ssh://git@codeberg.org/HelixDevelopment/constitution.git'`), then repeat. UNCONFIRMED and NOT stated here: any rule that Codeberg receives the full release later; the tracked decision is "no Codeberg mirror for the Constitution".
- **Capture:** the gate output and the URL list. **Verdict:** `PASS` if the gate passes and no own remote names codeberg.

### QA-22 Release read-back after the tag (post-cut only)
- **Do:** after the operator cuts the tag, run QA-20 again, then read the engine's per-platform read-back report `docs/qa/releases/<tag>.md` (the release-publishing guide describes only `gh` / `glab release create` and the m3w publisher, with no list or read-back command and nothing for GitFlic or GitVerse, so the report is the evidence).
- **Expect:** the tag present on every declared upstream; each platform line of the report shows the tag read back (a 2xx is a claim, the read-back is the evidence). UNCONFIRMED until the tag exists.
- **Verdict:** `SKIP before tag`.

### QA-23 Operator-only acts (not tests)
- Four items need your decision, not a run: `CON-498`, `CON-574`, `CON-624`, `CON-645`. Read [`docs/mission/v74/OPERATOR_ACTIONS.md`](../mission/v74/OPERATOR_ACTIONS.md) and record in the form whether each is DONE, DEFERRED or still open.

### QA-24 Release seam: the tag bar, labelling and records
Read [`docs/mission/v74/SCOPE_DECISION.md`](../mission/v74/SCOPE_DECISION.md) section 5 (the 34-item tag bar) and section 7 (release-class consequence) first.
- **Do (a), the 34 tag-bar items:** for each id in the section 5 table (CON-158 … CON-674) look the item up read-only (`sqlite3 -readonly "$CK/docs/workable_items.db" "select atm_id, status from items where atm_id in ('CON-158','CON-674')"`, extending the list; the engine has no list command) and write its status in the form. The 4 operator-act ids are QA-23; the remaining 30 are agent-fixable. An item neither closed with evidence nor listed as open debt in the changelog is a `FAIL`.
- **Do (b), labelling §11.4.290(G):** read the v74 changelog entry (`CHANGELOG.md`) and confirm it lists VERIFIED, PROVISIONAL, REOPENED and OVERDUE work in separate lists, with every open hardening entry named by id. A bare "N done" is a `FAIL`.
- **Do (c), pre-release vs production:** decide the class. A `-pre-N` tag (the next unused one, see QA-19a; `-pre-1` and `-pre-2` already exist) is a provisional pre-release and needs neither record. While S2 is open (`task/release-accept-pre-n` not merged) the engine refuses every cut (exit 2, QA-19a), the pre-release and the production one alike: record that, do not work around it by tagging by hand, and leave the decision to the operator. `helixconstitution-v74` cut with `--production` is a FULL release: it needs BOTH `docs/qa/release-evidence/retest-latest.json` (containing `"rc":0` and the tested commit; written by the engine only, through `bash scripts/release/release_all.sh --with-retest` in the release run or `--record-retest-evidence` from the QA-09 log, see QA-09 Record production) and the human-written `manual-qa-latest.confirmed`, AND production-class content (every contained scope `production-ready`, §11.4.230(F.3)(2)). The merges for PRs #52 to #62 are labelled "PROVISIONAL, no GO": if any is in the tagged set, a production tag is not honest. Write the class you chose in the form.
- **Do (d), independent-review digests:** `cd "$CK"; bash scripts/release/lib/require_independent_digests.sh --root "$CK"; echo rc=$?` (the release engine runs this in its VALIDATE step).
- **Do (e), the human record:** only after the operator has run EVERY other item of this form on the tested commit (QA-01..QA-21, QA-23, QA-24 a-d, QA-25..QA-28) and filled their verdicts; QA-22 is excluded only because it can run after the tag exists. Then, by hand, a human only (no agent, script or engine writes this file): write `docs/qa/release-evidence/manual-qa-latest.confirmed` BY HAND (copy the TEMPLATE; `reviewer`, `commit` = `git rev-parse HEAD`, `date` = `date -u +%Y-%m-%dT%H:%M:%SZ`, `what`). The engine checks the commit is a bare hex sha, an ancestor of HEAD, with no non-generated path changed since it.
- **Expect:** (d) exit 0 (0 = every gate passed with independent digests; 1 = a gate failed or was BLIND; 2 = could not run; 1 or 2 is a `FAIL`).
- **Capture:** the 34 statuses, the changelog excerpt, the class, the (d) log. **Verdict:** `PASS` per sub-step; (e) is `DONE` or `NOT DONE` in the form.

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
release class chosen (QA-24c): pre-release | production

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
QA-22  SKIP before tag
QA-23  CON-498= CON-574= CON-624= CON-645=
QA-24  a-34-items= b-changelog= c-class= d-digests= e-human-record-written=
QA-25  harness= live-session= guard=GAP(UNSUPPORTED)
QA-26  live-session= guard-block= matrix=
QA-27  matrix= live-session= guard=GAP(UNSUPPORTED)
QA-28  matrix= live-session= guard=GAP(UNSUPPORTED)

anything unexpected seen (free text, secrets redacted):
overall: GO / NO-GO for tag helixconstitution-v74 (operator decision)
```

## 6. What this document does not claim

No item here was executed by its author; every "Expect" is derived from `--help` text, scripts, guides and the CHANGELOG, or marked UNCONFIRMED. It does not replace the §11.4.40 full-suite retest or write the manual-QA record (a human does, QA-24e), and a passing form proves only the listed items on the recorded commit. Owed on `main` and not fixed here, with no tracker id yet (ids only through the D-27 allocator): S2 (the release engine refuses every invocation while a `-pre-N` tag is newest; fix in progress on the unmerged `task/release-accept-pre-n`), S1 (`--record-retest-evidence` head-length mismatch) and S3 (`--record-retest-evidence` accepts `PASS-FULL-WITH-KNOWN` and any `PARTIAL-*` word containing `PASS`), both fixed on the unmerged `task/retest-evidence-head-length`. This document does not claim either branch is reviewed or correct. The destructive-path guard is wired only for Claude Code; for Pi, Kimi and OpenCode this catalogue records the gap and never exercises a deletion. It is not exhaustive: the 502 items deferred to v75 in [`docs/mission/v74/SCOPE_DECISION.md`](../mission/v74/SCOPE_DECISION.md) are out of scope.
