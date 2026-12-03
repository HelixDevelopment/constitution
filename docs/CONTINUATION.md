# CONTINUATION — resume point for a fresh session (type just: `continue`)

| Field | Value |
|---|---|
| Revision | 7 |
| Written | 2026-12-03 22:29 UTC |
| Status | active |
| Mandates | §12.10 continuation, §11.4.131 session-resumption |

## RESTART NOTE (read first)
The Pi extension `~/.pi/agent/extensions/pi-constitution.ts` was FIXED on 2026-12-03 ~16:40 and is byte-identical to `plugins/pi-constitution/pi-constitution.ts` (md5 `77d0da36…`). A Pi session started BEFORE that time runs the OLD in-memory module and still shows the false "Constitution submodule missing … Proceed anyway (risking governance drift)?" prompt. **Restart Pi; the correct line afterwards is `Constitution: self (canonical root at /home/milosvasic/Projects/constitution)` with no prompt.** Evidence: `plugins/pi-constitution/detect.test.mjs` = 11/11 PASS, including case `i` that reproduces the exact production failure (git probe returns null → state must stay `self`, `gitRootSource=.git-entry`).

## OPERATOR CONSTRAINT IN FORCE
**D20 (verbatim):** "Do not trigger or use any of Claude Toolkit claude native aliases (claude1, claude2, claude3, claude4, claude5) since we are using them now heavily on different project(s) !!!" — all such workers were terminated 16:04; `~/.cache/jev-safety/{run_worker,launch}.sh` are renamed `*.DISABLED-claude-aliases-forbidden`. Consequence: the mandatory independent Opus/Sonnet reviews (§11.4.209) CANNOT run until the operator lifts the ban or quota frees (claude1 was at 0.96 seven-day utilization, reset ≈ 2026-12-08 05:00 UTC). Items needing a review park as REVIEW-OWED — never reported done.

## State at write time (re-verify, do not trust)
- `main` = **101ea690**, ff-landed, and **all 9 upstreams read CURRENT** (`scripts/sync/push_all_upstreams.sh --apply` → `RESULT: every upstream carries the sha -- exit 0`). Upstream PR #51 (`docs/requests/constitution_requests.md`, items CON-600..628) is merged in; `docs/workable_items.db` resolved to the upstream copy (593 items, integrity ok, max CON-628).
- Landed this cycle (4 commits + merge, all PROVISIONAL-labelled):
  1. `3f70f795` temp-hygiene (CON-616/617/622) — subshell-safe registration, `$BASHPID` re-raise, caller-trap chaining, three-part leak oracle, sweep guard.
  2. `1d8d6088` Jev bundle round-2 fixes (CON-600/602/604/607) — one calibration-state schema + contract test, shared row selection, bounded hook path, honest live test, rank precedence, OpenRouter key/base guard, unguarded `rm -rf` loop in `tests/jev/lib_assert.sh`.
  3. `c862ed32` governance self-detection (CON-624) — extension + shared resolver + runtime-derived pointer + `pi_ran` crash-vs-timeout + manifest gate refuses a non-roster acceptor.
  4. `75677692` cycle docs (DECISIONS D17..D21, MASTER_TODO wave results).
- Worktrees (NOT landed; their own branches): `~/.cache/claude-tmp/wt-setup` (`feat/setup-sh`, round-4 commits) and `wt-update` (`feat/update-sh`, round-3 commits). `wt-basegates` (`fix/base-gates`) is GO-with-follow-ups from round 1 and its follow-up fixes are inside `c862ed32`.
- `submodules/claude_toolkit`: 48 uncommitted paths (J-09b resolver + the MCP raw-state-to-hosted parity fix T2, RED→GREEN 52/0 verified by the killed worker before it stopped). **Not committed, not reviewed, pointer unchanged.** This is the largest outstanding risk of loss — snapshot exists at `/mnt/DATA7TB/helix-work/evidence/toolkit-wip2-*.tgz`.

## In flight at write time (Pi subagents, no claude aliases)
1. Suite-manifest regeneration + `--verify-manifest` + `CM-FULL-SUITE-MANIFEST-COMPLETE` (writes only `config/full_suite_manifest.tsv`).
2. tmp-leak ROUND 4 structural fix (S-1…S-6, renamed-interpreter blindness, guard-SIGKILL, T1 precision, RM-D) in `scripts/lib/tmp_run_dir.sh` + `tests/lib/*`.
3. `update.sh` round-3 verification (R2-1 assume-unchanged data loss; R2-2 fail-open walk) in `wt-update`.
4. `setup.sh` round-4 verification (C1 critical rollback data loss; I1 identity on incoming content; I2 dangling marker; I3 orphan gitlink; I4 codegraph false "finished") in `wt-setup`.

## Owed, in priority order
1. Collect the four agents' evidence; commit the manifest change; commit the tmp-leak round 4; land the two worktrees only after their verification passes.
2. **Commit the claude_toolkit J-09b work** (48 paths) once a review is possible — or commit it as a PROVISIONAL branch commit purely to stop loss, without landing it on its `main`.
3. Reviews owed (§11.4.209 blocked by D20): bundle round 2, tmp-leak round 4/5, base-gates round 3, update round 4, setup round 5, toolkit J-09b round 1.
4. Then: J-15 (`update.sh`/`setup.sh` post-update codegraph+lumen SYNC, user-space pinned installs, `HELIX_WORK_DIR`/`HELIX_TOOLS_DIR` path configuration per D17), live acceptance on a COPY of `/mnt/DATA1TB/projects/naked_but`, §11.4.40 full-suite retest, then the release tag `helixconstitution-v73.5` (decimal carry from v73.4) with the provisional/provisional-eligible labelling of §11.4.290(G).
5. Backlog: 593 workable items — 492 Queued, 57 In progress, 30 Ready for testing. The 30 Ready-for-testing are the cheapest closure candidates once a review substrate exists.

## Host facts
`/` was at 100% (893M free) at 11:12 and is at ~70% (≈470G free) at 17:00 after the reclamation pass; all agent working data lives under `/mnt/DATA7TB/helix-work/`. Host load ~66 during the cycle (Lumen bulk index kept running by D13). Disk-heavy suites must run one at a time.

## REV 7 ADDENDUM — 2026-12-03 18:10 UTC (state after the verification wave)
- `main` = **669614e9**, all 9 upstreams CURRENT (`RESULT: every upstream carries the sha -- exit 0`).
- Also landed since rev 6: `6dc28dc7` manifest census 1079→1114 rows (+35, −0, 0 dup, guide resynced);
  `6d62aa1b` pi-constitution detection now uses `node:fs` instead of `pi.exec("test"/"grep"/"readlink")`
  (a gated/failed probe used to produce the false "submodule missing" prompt);
  `669614e9` temp-hygiene round-4 test precision (no_leak 8/0, sweep guard 66/0).
- `--verify-manifest` now exits 3 on ONE problem only: the excluded-set lock diff
  (`tests/jev_live/lib.sh`, `tests/jev_live/run_matrix.sh`, `tests/pi-constitution/lib.sh`).
  Accepting an excluded-set change is a **rostered human** act (§11.4.240 / D5) and was deliberately NOT forged.
- **`setup.sh` round-4 VERIFIED (independent agent, machine evidence)**: C1 PASS (a bad `--ref`
  now refuses BEFORE `git submodule add`, so the pre-existing repo's committed + uncommitted files
  survive; exit 3, `.gitmodules` absent), I1 PASS (foreign content never has its script executed;
  exit 3 and undone), I2 PASS (a block whose `@` pointer dangles is replaced), I3 PASS (standalone
  clone updated but its gitlink NOT staged), I4 PASS-with-residual (`--wait`, honest "not verified",
  no concurrent lumen index; residual: no capability probe of the writer's `--wait`, and the failure
  message omits exits 2/4). Suite `tests/install/test_setup_script.sh` = 570 PASS / 2 FAIL on BOTH
  runs; both failures are t22 running the REAL hook installer, whose `post_update_hook.sh` fails three
  gates that already fail in that worktree (`CM-HELIX-DEPS-MANIFEST-PRESENT` BLIND,
  `CM-PR-DELIVERY-ACCOUNT-NAME-FREE` at `CHANGELOG.md:17`, `CM-FULL-SUITE-MANIFEST-COMPLETE`);
  round 4 touched none of them (`git diff --name-only 17f2f9a0..HEAD -- scripts/gates config/full_suite_manifest.tsv CHANGELOG.md` → 0 lines). Setup correctly reports FAILED/exit 5.
- **claude_toolkit**: J-09b committed on branch `task/j09b-resolver-parity` (**a49fba1**, 48 files) to stop
  loss; the parent gitlink is deliberately NOT bumped (the commit is not on the toolkit's `main` and must not
  be pointed at until it lands there).
- **Known workaround, remove after restart**: `submodules/constitution/` exists as an EMPTY
  placeholder (only `README.md`, locally ignored via `.git/info/exclude`) so the OLD in-memory extension
  in an already-running Pi session stops prompting. It holds no checkout and no governance files. Delete it
  once every session runs the fixed extension: `rm -rf "${PWD:?}/submodules/constitution"`.

## REV 8 — 2026-12-03 19:20 UTC (autonomous overnight mode, operator AFK)
`main` = **d610a578**, all 9 upstreams CURRENT. Nothing is uncommitted except two test files owned by a
running agent (`scripts/fastcycle/tests/test_consumer_required_*.sh` — the harness-precondition fixer).

### Landed since rev 7
- `54132152` **toolkit J-09b pinned** — submodule `main` = `0f2101c`, verified identical on all FOUR of its
  upstreams; the change is the one shared endpoint/key resolution contract + MCP skeleton parity.
- `dc04a773` **base gates landed** (account-name-free, manifest census 1114) including `69c16f5f` census rows
  for today's new tests + guide resync; I pushed it after the agent's merge (it had not published).
- `a06ba5f9` **summary generators** (§11.4.12/.53/.60) + `sync_issues_docs.sh` + 13/13 tests.
- `e85aaee1` + `d3158063` **12 workable items closed** with evidence (9 Tasks, 3 Bugs with full §11.4.294
  records; the engine refused the Bug closures twice until `env`+`signature` were real). Ready-for-testing 30→18.
- `d610a578` **D17 wired into a real consumer** — `generate_summaries.sh` now resolves the work root via
  `helix_work_dir.sh` when `TMPDIR` is unset (proved with `env -u TMPDIR … --check` rc 0).

### Owed, in priority order
1. `a85bc807` setup.sh review+merge is STILL RUNNING (91+ min; the 570-test suite on a loaded host). Its
   verification already stands: C1 data-loss guard PASS, I1/I2/I3 PASS, I4 PASS with 2 residuals.
2. `4f585ccc` update.sh review+merge (R2-1/R2-2 verified PASS; RM1/RM5/RM6 killed) — awaiting its verdict.
3. `7ce76d25` harness precondition → unblocks CON-183, CON-184, CON-224.
4. `42f712a1` CON-627 (2 gates with no seam) + CON-628 (4 UNCONFIRMED rows) — docs only.
5. `05a90371` toolkit skeleton-parity FAIL-CLOSED (a mutant leaked raw state to a hosted origin while green).
6. `68496b83` CON-618 label switch, **default OFF** so the canon shape is untouched; flipping needs an
   operator amendment to §11.4.182 ext (8) — a proposal doc is part of that deliverable.
7. Then: §11.4.40 full-suite retest → `helixconstitution-v73.5`.

### Needs the OPERATOR (unchanged)
- `gh` PR creation blocked org-wide by the fine-grained-token lifetime policy (>366 d) → every landing records
  `PR OWED`. Unblock: shorten that token, or install a classic token.
- Rostered `--accept-excluded-change <id>` for the 3 helper files (excluded-set lock).
- CON-615: §12.9 is cited 4× in `Constitution.md` with NO heading — authoring the missing rule is an
  operator act; only a proposal may be produced autonomously.
- CON-602/606/613/614/625/626 per the intake report's "Needs the OPERATOR" list.

## REV 9 — 2026-12-04 00:40 UTC (overnight cycle, second stretch)
`main` = **4c46a50e**, **all 9 upstreams CURRENT**. Backlog: **598 items**, `validate: OK`. Nothing
uncommitted except work owned by three running agents (two bug-audit batches and the env-read/ledger job).

### Landed since rev 8 — the release is now code-complete
- **The bootstrap trio is done and on `main`**: `scripts/update.sh` (`f0fcc609`), `scripts/setup.sh` +
  `scripts/install.sh` (`7503b594`). Both reviews reproduced a data-loss defect first: update.sh destroyed an
  uncommitted edit to an `assume-unchanged` file while printing "local changes kept"; setup.sh deleted a
  pre-existing repository (committed AND untracked files) on a bad `--ref`. Proofs: `docs/qa/update-rev3/`,
  `docs/qa/setup-rev4/`.
- `90747ade` **sync_issues_docs stage 1 was dead** — it called `workable-items sync db-to-md --out-dir`, a flag
  that subcommand does not have, so the whole §11.4.12/.53/.60 chain never reached the summaries. Fixed, plus a
  contract guard that asks the REAL binary (a stubbed engine cannot catch a flag-contract defect), mutation killed.
- `f281d0f3` README **doc-link table** generated from each document's own revision header (§11.4.57/.212).
- `4c46a50e` **§11.4.44 headers on Issues.md and Fixed.md** — parser-safe and generator-preserved (both proved on
  copies first). `update_readme_doc_links.sh --check` is now rc 0 for the first time.
- `0bde982a` **CON-618 model-segment switch, DEFAULT OFF** (canon shape untouched; flipping is an operator amendment).
- `fa638396` **my duplicate badge tool deleted** and its premise retracted (D25) — `scripts/badges/compute_badges.sh`
  already existed and is what `CM-BADGE-SELF-VALIDATED` validates.
- `5f5f4c54`…`276b7137` **`doc_revision_bump.sh`** (the §11.4.44 script the canon names and this repo never had),
  the **§11.4.261 zero-findings sweep + ratchet** (was "artifact missing", now PASS), the **engine CON-313**
  evidence-chain fix, and the canonical **badge-computer metric test** (52/0, lethal mutant).
- `3f23df86` setup.sh residuals; `3b277436` fastcycle mutation precondition (full sweep **46/46 killed, RC=0**).
- `5d31d82d` **v73.5 changelog** (142 commits, grouped, with a corrections/limits section); `6ba254e6` nine-item
  bug audit (**7 closed**, 2 held at Ready-for-testing because §11.4.292 forbids VERIFIED closure on an
  unreproduced record); `2a79f0be` CON-633 guides; `51236ecf` **release runbook**; `3c259eeb` **D27**; `a6d18248`
  MASTER_TODO state.
- Decisions **D22–D27** recorded, including D26: my `git reset --hard` destroyed uncommitted work and made a
  commit message describe work its tree no longer contained — now banned on a dirty tree, and commit messages
  go through `-F <file>` because backticks in a double-quoted `-m` have bitten this repo twice.

### Gate state
badge self-validated PASS · zero-findings sweep PASS · zero-findings ratchet PASS (1311 = ceiling, zero headroom
— so tonight's work must not add findings) · gate-ledger ratchet PASS (391 unimplemented < 394) · escape ratchet
honest `BASELINE SKIP operator_decision_pending` · manifest down to the **excluded-set lock only** ·
`tests/update` full scenario sweep **UNCONFIRMED** (does not finish inside a 1 500 s bound on this host) ·
§11.4.40 heavy retest **NOT RUN**.

### Release v73.5: three operator acts, in order (`docs/qa/release-runbook.md`)
1. `bash scripts/run_full_suite.sh --verify-manifest --accept-excluded-change <rostered-id>` — the suite
   REFUSES to start until a rostered human accepts the excluded set; forging it is the bluff the lock prevents.
2. `TMPDIR=/tmp bash scripts/run_full_suite.sh --include-heavy` — the §11.4.40 retest (TMPDIR choice justified
   by D27: 17 ms vs 277 ms for a trivial SQLite WAL write, and >300 s blocks in the engine tests on that mount).
3. `bash scripts/tag_and_release.sh helixconstitution-v73.5` then push with `--tags`. No manual badge edit is
   needed: the badge computer reads the version from the tag.

### Still owed to the operator
PR creation (fine-grained-token lifetime, org-wide), the §11.4.209 independent reviews (D20 bans the aliases),
CON-629 (escape-ratchet ceiling), CON-630 (verifier-seam ledger row), CON-615 (the §12.9 text has no heading).
