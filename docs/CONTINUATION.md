# CONTINUATION — resume point for a fresh session (type just: `continue`)

| Field | Value |
| --- | --- |
| Revision | 17 |
| Created | 2026-11-05 |
| Last modified | 2026-12-07T01:42:31Z |
| Status | active |
| Mandates | §12.10 continuation, §11.4.131 session-resumption |
| Supersedes | Revision 7 header (2026-12-03 22:29 UTC), whose `main` claim (`101ea690`) was 166 commits behind HEAD when this revision was written |

## Table of contents

- [READ THIS FIRST](#read-this-first)
- [CURRENT STATE](#current-state)
  - [The two findings that change the picture](#the-two-findings-that-change-the-picture)
  - [Why NO release tag yet](#why-no-release-tag-yet)
  - [Standing constraint on every parallel wave](#standing-constraint-on-every-parallel-wave)
  - [Release state of `helixconstitution-v73.6`](#release-state-of-helixconstitution-v736)
  - [What the last cycles actually did (`git log --oneline -25`)](#what-the-last-cycles-actually-did-git-log---oneline--25)
  - [Outstanding work — counted, not remembered](#outstanding-work-counted-not-remembered)
  - [Known blockers (stated honestly)](#known-blockers-stated-honestly)
- [RESUMPTION CHECKLIST — run these before acting on anything above](#resumption-checklist-run-these-before-acting-on-anything-above)
- [HISTORY — dated records, kept for the decision trail, NOT current state](#history-dated-records-kept-for-the-decision-trail-not-current-state)
- [HISTORY — REV 12, 2026-12-04 21:45 UTC (§11.4.294 reproduction-state remediation)](#history-rev-12-2026-12-04-2145-utc-114294-reproduction-state-remediation)
- [HISTORY — Revision 7 body (2026-12-03 22:29 UTC; superseded)](#history-revision-7-body-2026-12-03-2229-utc-superseded)
  - [RESTART NOTE (read first)](#restart-note-read-first)
  - [OPERATOR CONSTRAINT IN FORCE](#operator-constraint-in-force)
  - [State at write time (rev 7)](#state-at-write-time-rev-7)
  - [In flight at write time (rev 7)](#in-flight-at-write-time-rev-7)
  - [Owed at write time (rev 7), in priority order](#owed-at-write-time-rev-7-in-priority-order)
  - [Host facts (rev 7)](#host-facts-rev-7)
- [HISTORY — REV 7 ADDENDUM, 2026-12-03 18:10 UTC (state after the verification wave)](#history-rev-7-addendum-2026-12-03-1810-utc-state-after-the-verification-wave)
- [HISTORY — REV 8, 2026-12-03 19:20 UTC (autonomous overnight mode, operator AFK)](#history-rev-8-2026-12-03-1920-utc-autonomous-overnight-mode-operator-afk)
  - [Landed since rev 7](#landed-since-rev-7)
  - [Owed at rev 8, in priority order](#owed-at-rev-8-in-priority-order)
  - [Needed the OPERATOR at rev 8 (as recorded then)](#needed-the-operator-at-rev-8-as-recorded-then)
- [HISTORY — REV 9, 2026-12-04 00:40 UTC (overnight cycle, second stretch)](#history-rev-9-2026-12-04-0040-utc-overnight-cycle-second-stretch)
  - [Landed since rev 8 — the release was then code-complete](#landed-since-rev-8-the-release-was-then-code-complete)
  - [Gate state at rev 9](#gate-state-at-rev-9)
  - [Release v73.5 as it then stood: three operator acts (`docs/qa/release-runbook.md`)](#release-v735-as-it-then-stood-three-operator-acts-docsqarelease-runbookmd)
  - [Still owed to the operator at rev 9](#still-owed-to-the-operator-at-rev-9)
- [HISTORY — 2026-12-04 ~22:00 UTC, CON-583: `fc_timer` selftest — two root causes, both fixed](#history-2026-12-04-2200-utc-con-583-fc_timer-selftest-two-root-causes-both-fixed)


## CORRECTIONS — 2026-12-07 (read before trusting any older count below)

Five blockers carried in earlier revisions were **stale or self-inflicted**. Each was
re-measured; the older text is kept, but these supersede it.

### 1. "31 recent-work failures" was an artifact of a blind instrument — not the tree
The artefact carrying those FAILs had `fingerprint: {"head": "nogit"}` and a `root` that
was a temp snapshot **already deleted**. Every artefact with a real 40-char SHA is
`verdict=PASS`. The validator had run against a root that is not a git work tree, where
dozens of ENOENTs belong to no tree — and published them as tree failures.
**Fixed at root**: `do_write()` now refuses with `RECENT-WORK: BLIND`, exit 2, *before*
running tests. A validator that cannot establish WHICH TREE it measured has produced no
measurement; reporting its noise as failures is the inverse of §11.4.201(4).

### 2. GitVerse 415 was fixed long before this session
`Accept: application/vnd.gitverse.object+json;version=1`, a python `json.dumps` payload
(no trailing newline) and a duplicate-tag probe are all in `release_all.sh` since
`71b7c185`. This was carried as an open blocker for several revisions after it closed.

### 3. The GitHub release is UNBLOCKED
The recorded unblock condition — `gh repo view HelixDevelopment/constitution` exits 0 —
is met: `env -u GITHUB_TOKEN -u GITHUB_TOKEN_PR_WRITE gh api /user` → `milos85vasic`,
exit 0. **7 of 10 provider tokens are SET** (Gitea, Bitbucket absent → honest SKIP).
The fine-grained-PAT requirement was scoped to *creating* a fine-grained PAT; the host's
classic PATs satisfy the same release call.

### 4. `artefact=0` was never measured — it is now 2, honestly
The mutation ratchet read `artefact=0` while **94 of 347 gates were `unknown`**. "No gate
is artefact-class" was a consequence of not looking. Reading 30 real mutation-test bodies
surfaced 2 GENUINE artefact-class pairs, verified by hand:
  - `cm_unchallenged_capability_blocks_release` — fixture does only `mkdir -p "$D/docs"`,
    ZERO constructs create `tests/` or any runnable challenge, yet T1 PASSES. The gate
    resolves a VERDICT ROW, never a challenge.
  - `cm_bridge_layer_presence` — mutates a JSON declaration; never touches a Bridge layer.
Ceiling corrected 0→2 with evidence (one-time); `unknown` **234→64** and locked, because a
ceiling above the measured value lets the count grow straight back.

### 5. Pi TUI is not an animation problem
Pi ships **no** `setInterval` or render loop. The cost is repainting a **40.5 MB /
10,013-line transcript** on every streamed chunk, because `compaction.enabled` and
`hideThinkingBlock` were both false. `hideThinkingBlock: true` measured **95% → 38% CPU**.
Durable via `scripts/agent_extensions/tune_pi_render_budget.sh`. **A fresh session or
`/compact` is required** — compaction cannot shrink an existing transcript.
Five hypotheses died first: no-spinner (already installed), pi-static-working-indicator
(50→48%), pi-lens (needs restart), pi-subagents 50 ms interval (= `#replyTimer`), and
"Pi has a render timer" (no such code).
**Instrument lesson**: `ps -eo pcpu` is a LIFETIME AVERAGE; current CPU must be sampled
from `/proc/<pid>/stat` fields 14+15 over a window.

### 6. Removed a 0-byte tracked DB that shadowed the real one
`docs/workable-items.db` (0 bytes, 0 tables) sat beside `docs/workable_items.db`
(3 MB, 637 items, 400 references) — one character apart. Nothing live opened it, which is
exactly why it survived; the day something did, it would have reported an empty tracker.

### 7. Docs index had no generator
`docs/scripts/README.md` was hand-maintained with **no generator anywhere**, so every
generated guide got a file and no index row. Generator written test-first
(`scripts/testing/gen_scripts_docs_index.py`); orphans under `docs/scripts/` **197 → 0**,
repo-wide **210 → 18**.

**The pattern across all seven**: the instrument's *aim*, not its soundness, kept failing.
Every correction came from running the command and reading its actual output — never from
re-examining reasoning.


## READ THIS FIRST

**Every fact in CURRENT STATE was measured with the command printed beside it, at
2026-12-04T14:02:38Z.** Everything under HISTORY is a dated record kept for the decision trail; a commit
hash quoted there is that cycle's hash and **must not** be treated as the current tree. If this file and
`git rev-parse HEAD` disagree, the command wins (§11.4.6) — and this file is then stale and must be
regenerated, not trusted.

This header was written by hand during a full rewrite of this document. `scripts/doc_revision_bump.sh`
exists (a §11.4.44 forwarder to `scripts/testing/doc_revision_bump.sh`) and recognises this table form; it
was deliberately **not** run afterwards, because it would fight the timestamp written above.

## CURRENT STATE


> **REV 13 (2026-12-06) — mission v75; live rows RE-MEASURED at REV 14.** The sections below REV 13 are
> the 2026-12-04 state and are kept for the decision trail. Read this block first: it supersedes their
> counts. The zero-findings, ratchet, test-type and custody rows were re-measured at REV 14 because the
> 2026-12-06 waves replaced the single `TOTAL` with two metrics, proved the remaining seven test types,
> and moved custody `complete` from 4 to 22 — a resuming session that read the REV 13 numbers would have
> started from four false premises.

| Fact | Value | Command |
| --- | --- | --- |
| HEAD at this revision | `5a134534` | `git rev-parse --short HEAD` |
| Mission plan | `docs/mission/v75/MISSION.md` | — |
| Phase 2 findings | `docs/mission/v75/PHASE2_FINDINGS.md` | — |
| Spec 001 Phase 1 evidence | `docs/mission/v75/spec001/` (T001–T004) | — |
| Zero-findings debt | **two metrics, no single `TOTAL`**: `CODE_TOTAL` (findings an auditor found in the tree) + `UNIMPLEMENTED_GATE_DEBT` (gate names registered as owed). Last measured 2026-12-06T19:30Z: `CODE_TOTAL` 695 / `UNIMPLEMENTED_GATE_DEBT` 569. Re-measure — the tree moves every wave | `bash scripts/audit/zero_findings_sweep.sh --summary-only` (emits per-class rows, then `CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT`; a bare `TOTAL` is retired, and `docs/findings/zero_findings_class_kinds.tsv` decides which class is which) |
| Ratchet | live-by-DEFAULT, re-baselined per metric (`CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT` each with its own ceiling; neither borrows the other's headroom), wired into `verify-all-constitution-rules.sh`. It is **RED at this revision**: `class='shortcoming' live=6 > ceiling=5` — the gate working, not a licence | `bash scripts/gates/cm_zero_findings_monotone_ratchet.sh` |
| Test types COVERED-with-proof | **13 of 15** carry a proof (a paired mutation test or an observed-RED record); **2 PARTIAL** (`full-automation`, `HelixQA`), **0 SKIPPED**, **0 unproven**. The 2026-12-06 proof-of-failure pass took unproven 11 -> 0 | `bash tests/test_type_coverage.sh` |
| Custody | done=104, **complete=22**, `evidence_only=0`, incomplete=82, ratchet=52, new=30 — the gate is **RED** on this tree | `bash scripts/gates/cm_status_custody_sweep.sh` |
| Instrument false positives | recorded so they stop being re-litigated | `docs/research/lens_known_false_positives.md` |

### The two findings that change the picture

**1. Four "green" gates were measuring artefacts, not the tree.** `cm_zero_findings_monotone_ratchet`
read the checked-in ledger and printed it as `total_live=`; the ledger said 1311 == the ceiling, so it
PASSed by construction while the tree carried **1899**. It was also **never run by anything** — there is
no `scripts/pre_build_verification.sh` (a discovery lane cited one that does not exist); the real seam is
`scripts/verify-all-constitution-rules.sh`, and the gate was absent from its registry. `tests/test_type_coverage.sh`
validated the manifest's TEXT and reported `ddos 1 COVERED ok` for a file that has never existed.
`CM-DOC-REVISION-HEADER-PRESENT` was mandated by §11.4.44 and had **no implementation at all**.
All four are now fixed; the ratchet is live-by-default, registered, and reads the tree truthfully —
since the 2026-12-06 split it reports **two** metrics (`CODE_TOTAL` + `UNIMPLEMENTED_GATE_DEBT`) and no
single `TOTAL`, and at this revision it is RED on `class='shortcoming' live=6 > ceiling=5` (see the
CURRENT STATE table above for the live numbers and the command that re-derives them).

**2. Custody is blocked by an instrument defect, not by discipline.** `config/custody.conf` sets
`evidence_floor.Bug = runtime` and `evidence_floor.Feature = runtime`, but `record_custody_pairs.sh` — the
only harness that writes RED/GREEN pairs — hardcodes `evidence_class: source` and accepts no
`--evidence-class` flag. So **47 of the 86 guard-required items are unclosable by construction**: a
perfect guard and a perfect pair still trip `L5-EVIDENCE-CLASS-BELOW-FLOOR`. That is why `complete` froze
at 4 across every remediation wave — those 4 are exactly the `Task` items whose floor is `source`.

> **SUPERSEDED later on 2026-12-06 (kept for the decision trail).** The instrument defect in finding 2
> was fixed: the harness now **derives** the evidence class from the machine fields it actually
> observes instead of hardcoding `source`, and the custody blocker was cleared on a real item. Measured
> since: `complete` 4 → 5 → 10 → 22 (`CUSTODY: done=104 complete=22 evidence_only=0 incomplete=82` in
> the table above). So "complete froze at 4" describes the earlier state of this revision, not the
> current one; the sweep is still RED, but now because the live tracker genuinely carries unguarded
> `done` items, not because the harness cannot record them.

### Why NO release tag yet

`helixconstitution-v74.0` is **not** cut. A tag in this state would ship precisely the class of bluff the
operator originally reported. The preconditions are: custody unblocked and its chain real, every one of
the 15 test types resolved honestly (registered mutation / observed-RED / PARTIAL-with-reason), and the
§11.4.40 full-suite retest green on the release candidate. Two of the three have moved since this note
was written: the test-type matrix is **13 COVERED-with-proof / 2 honest PARTIAL / 0 unproven** (the
2026-12-06 proof-of-failure pass cleared the 11 unproven), and the custody harness records evidence
classes again (`complete` 22). Custody itself is still RED on the live tracker, and the release-blocking
condition that remains is the §11.4.40 retest on a release candidate.

### Standing constraint on every parallel wave

Closing an item without producing its guard row in the SAME unit of work makes the release gate redder.
Measured: `done` went 88 -> 102 while `complete` stayed at 4. Waves must close+guard atomically.

---

| Fact | Value | Command that produced it |
| --- | --- | --- |
| Branch | `main` | `git branch --show-current` |
| HEAD | `1f59f176412aa81a1e15916e0dcb38406bb60cd7` | `git rev-parse HEAD` |
| HEAD (short) | `1f59f176` | `git rev-parse --short HEAD` |
| Newest tags | `v1.0.0`, `helixconstitution-v73.7`, `helixconstitution-v73.6`, `helixconstitution-v73.5`, `helixconstitution-v73.4` | `git tag --sort=-v:refname \| head -5` |
| Latest release | `helixconstitution-v73.6` — annotated tag object `94be1545`, tagging commit `553e82cc` | `git cat-file -t helixconstitution-v73.6`, `git rev-parse 'helixconstitution-v73.6^{commit}'`, `git show-ref --tags` |
| Open release candidate | `helixconstitution-v73.7` (cycle opened by `df372fc9`) | `git log --oneline -25` |

### Release state of `helixconstitution-v73.6`

Two independent readings are given because they answer different questions: what the release engine
recorded when it published, and what the platform answers **now** to a read-only request from this host.
The second is stronger; it is also subject to authentication, which is stated where it applies.

| Target | Recorded at release | Re-checked 2026-12-04T12:33Z (read-only) |
| --- | --- | --- |
| `github:HelixDevelopment/constitution` | PASS (`gh`), `22c7aed0` | **200** — `curl -sL https://api.github.com/repos/HelixDevelopment/constitution/releases/tags/helixconstitution-v73.6` |
| `github:HelixDevelopment/HelixConstitution` (old name) | PASS (`gh`), `22c7aed0` | **200** via the API's own redirect to repository id `1238419173` |
| `github:vasic-digital/HelixConstitution` | PASS (`gh`), `22c7aed0` | **404** unauthenticated **and** 404 with the org token → `UNCONFIRMED:` whether the release exists there or the repository moved/was renamed |
| `gitlab:helixdevelopment1/helixconstitution` | PASS (HTTP 201), `df372fc9` | **200** |
| `gitlab:vasic-digital/HelixConstitution` | PASS (HTTP 201), `df372fc9` | **200** |
| `codeberg` (`HelixDevelopment/constitution`) | PASS (HTTP 201), `df372fc9` | **200** |
| `m3w` (`git.m3w.org/Helix/constitution`) | PASS (HTTP 201), `df372fc9` | **403** unauthenticated — the forge requires auth for its API, so the current state is `UNCONFIRMED:` from here |
| `gitflic:helixdevelopment/helixconstitution` | FAIL 422 at `12:20:27Z`, then **PASS (HTTP 200)** at `12:22:40Z` after the payload fix (`a5979c27`) | **403** unauthenticated — `UNCONFIRMED:` from here, but the engine's own 200 is recorded |
| `gitverse:helixdevelopment/HelixConstitution` | FAIL — gateway refusal | **415** re-measured today, unauthenticated: `curl https://api.gitverse.ru/repos/helixdevelopment/HelixConstitution/releases/tags/helixconstitution-v73.6`. The `d00e1eab` commit message records 415 to every request shape, with and without credentials — **not a token problem** |

Recorded evidence lives in `docs/qa/releases/helixconstitution-v73.6.md` and in the publish-evidence
commits `df372fc9`, `22c7aed0`, `6a52e411`, `a5979c27` (the report was rewritten once per attempt, so its
HEAD version shows only the last `--publish-only` run against GitFlic — the per-attempt states above are
read from each commit's own copy of that file).

### What the last cycles actually did (`git log --oneline -25`)

1. **The release engine was built, reviewed and then proven by releasing.** `b1d54317` landed one command
   for every project — a project-agnostic engine (`scripts/release/release_all.sh`) behind a per-project
   shim (`scripts/release.sh`, a symlink), plus the `/release` command, the interactive consent gate that
   lists every platform before it publishes, and fallbacks for absent `gh`/`glab`. `cfefe817` closed a full
   independent review: one blocking, six important, eight minor findings. `43be4afb`, `4fc7b895`
   (`--platforms` filter and `--publish-only`, so one platform can be re-published without cutting a new
   tag), `fc5d5bb7` (real GitFlic publishing against `api.gitflic.ru`), `bce69b4c` (GitVerse implemented to
   its real contract), `5456f1c5` (the tagger requires the tag heading first — CHANGELOG surgery as a
   tested tool) and `afdc785b` (the PREPARE phase called tools with flags they do not take — found by
   running it) followed.
2. **`helixconstitution-v73.6` was then released for real and the real run found four publisher defects no
   dry run had shown** — `d00e1eab`: GitHub's 125 000-character release-body limit (bodies now capped at
   100 000 with a pointer to the CHANGELOG), GitHub's 307 redirect on the renamed repository (curl now
   follows redirects), a GitFlic payload file that was silently EMPTY because a hardcoded `/tmp` path
   survived an earlier edit (written via stdout now), GitFlic's own `description` cap (8000 characters,
   measured), and a GitVerse 422 that was being mis-reported as "already exists" (now only 409, or a 422
   whose body says already/exists, is a skip). Also `PUSH_REMOTES`: URL comparison cannot detect a GitHub
   rename. The engine reports `RELEASE PARTIAL` while any platform fails — never `COMPLETE`.
3. **Earlier in the same stretch**: `73db7ecc` paired `CM-ESCAPE-RATCHET` with a real mutation test and
   stopped the suite from failing on harness noise; `57265650` filed CON-637; `3f5eede4` released
   `helixconstitution-v73.5` as a PROVISIONAL pre-release with that status stated in its changelog;
   `73f42154` recorded the measured v73.5 publication.

### Outstanding work — counted, not remembered

| Source | Count | Command |
| --- | --- | --- |
| `docs/Issues.md` items | **553** | `grep -c '^## ' docs/Issues.md` |
| — `Queued` | **492** | `grep '^\*\*Status:\*\*' docs/Issues.md \| sed 's/.*Status:\*\* *//' \| sort \| uniq -c` |
| — `In progress` | **41** | same |
| — `Ready for testing` | **16** | same |
| — `Reopened` | **2** | same (CON-255, CON-257 — demoted 2026-12-04, see HISTORY) |
| — `Operator-blocked` | **2** | same |
| `docs/Fixed.md` closed items | **52** | `grep -c '^## ' docs/Fixed.md` |

Measured 2026-12-04T21:45Z, after the §11.4.294 remediation recorded in the newest HISTORY entry (it moved
two Bug items out of `Fixed.md` back to `Reopened`). The previous revision's numbers for `Issues.md` (556) and
`Fixed.md` (46) did not match the tree at HEAD either — that drift predates this cycle and is not claimed fixed
here beyond restating the measured counts.

`docs/jev/MASTER_TODO.md` is **Revision 1, 2026-12-01** — the older Jev activation plan ("the decision layer
is actively used (TypeSafe primary), calibrated, reported, token-saving"). Its two `Backlog` tables are
**empty at HEAD** and its `Log` holds one 2026-12-01 line plus the 2026-12-04 cycle narrative, whose
worktree rows (`feat/setup-sh`, `feat/update-sh`, `task/j09b-resolver-parity`) are recorded as landed
elsewhere in the log. So MASTER_TODO contributes no countable backlog; the live backlog is `docs/Issues.md`.
`UNCONFIRMED:` whether the M-series goal in that file is still the active one.

### Known blockers (stated honestly)

- **GitVerse** refuses every publish request at its gateway with HTTP 415, re-measured today. Not a token
  problem (the release commit records the same 415 with and without credentials). The platform is reported
  as a FAIL in every release report until its gateway accepts the request shape.
- **Two `Operator-blocked` items**, both waiting on a rostered human, not on an agent:
  `CON-091` (two orphan reference copies under `scripts/fastcycle/lib/` diverge from the copies the test
  uses — awaiting operator decision O2) and `CON-263` (accept two excluded-lock rows).
- **`REVIEW-OWED` reviews are still owed.** `git log -80 --format='%B' | grep -c REVIEW-OWED` = **12**.
  The HISTORY sections record why (decision D20 banned the claude-native aliases that §11.4.209 requires
  for Opus-xhigh review); **`UNCONFIRMED:` whether D20 is still in force** — confirm with the operator
  before concluding reviews can or cannot run.
- **GitHub organisation token policy.** A read-only `gh api` call against the `HelixDevelopment`
  organisation returns HTTP **403**: "forbids access via a fine-grained personal access tokens if the
  token's lifetime is greater than 366 days". Unauthenticated reads of public endpoints work (200 above);
  `gh`-mediated work does not until the token lifetime is shortened or a classic token is installed.
- **Host at write time** (`df -h /`, `free -g`, `nproc`): `/` 1.8 T with **440 G free (75% used)**,
  **16** cores, **12 G** memory available of 30 G. Disk-heavy suites run one at a time.

## RESUMPTION CHECKLIST — run these before acting on anything above

```bash
cd /home/milosvasic/Projects/constitution
git fetch --all --prune                                   # §11.4.37: fetch before any edit
git log --oneline HEAD..@{u}                              # empty = no upstream work to integrate
git rev-parse HEAD && git branch --show-current
git tag --sort=-v:refname | head -3
bash scripts/run_full_suite.sh --verify-manifest          # must print RESULT: MANIFEST-OK
bash scripts/release.sh --help                            # the supported release path and every flag
grep '^\*\*Status:\*\*' docs/Issues.md | sed 's/.*Status:\*\* *//' | sort | uniq -c
```

Last measured state of that suite check (2026-12-04T12:31Z):
`census: go/entry=5 js/entry=1 js/excluded=5 py/entry=32 py/excluded=49 py/fixture=22 py/member=37
runall/entry=12 sh/entry=435 sh/excluded=34 sh/fixture=118 sh/member=383 total=1133` then
**`RESULT: MANIFEST-OK`**. It does **not** refuse on an excluded-set diff any more; the roster-accept step
the older revisions describe is no longer the blocker (see `docs/qa/release-runbook.md`).

---

## HISTORY — dated records, kept for the decision trail, NOT current state

> Everything below this line was written during earlier cycles. The hashes, counts and blocker lists in it
> are that cycle's, not today's. Read it for *why* decisions were taken (D17–D27, the alias ban, the
> toolkit snapshot), never for *what is true now*.

## HISTORY — REV 12, 2026-12-04 21:45 UTC (§11.4.294 reproduction-state remediation)

An independent audit reported that six Bug items sat closed as fixed with `reproduction_state = UNSET`. The list
was re-derived rather than trusted, and the scope was checked against the rule before anything was changed:
§11.4.294(E) scopes the two state fields to a defect, and the engine agrees (`states.go` `closureReproProblems`
scopes C2 to `Type == "Bug"`). So the nineteen Feature/Task rows also carrying `UNSET` are compliant and were
left alone — demoting them would have been an over-correction.

`validate` passed ON THE GAP, and that is the finding worth keeping: the closure gate is armed
(`meta.repro_gate_armed_at = 2026-12-04T16:16:36Z`) but exactly these six rows sit in `repro_gate_exemptions`
frozen at the same instant. The grandfathering that protects work closed before the gate existed is the same
mechanism that made this defect invisible.

Two dispositions, decided from evidence that exists, never by inventing it:

| Item | Disposition | Why |
| --- | --- | --- |
| CON-023 | kept closed, state recorded | RED `116 passed / 1 failed` in the item; GREEN `117 passed, 0 failed` re-run on this tree |
| CON-631 | kept closed, state recorded | RED `uncovered=2` FAIL and GREEN `uncovered=0` PASS both captured; re-run now, `needle=ok` |
| CON-636 | kept closed, state recorded | T17 GREEN re-run and the suite's `result_sha256` is byte-identical to the recorded value; M15 still kills the blind probe |
| CON-637 | kept closed, state recorded | RED refusal JSON captured; S1/S4/S6 PASS re-run now, S6 proving S2 can still fail |
| CON-255 | **demoted to `Reopened`** | the fix appears present (`fc_timer.sh` lines 789-799 accept both spellings) but NO captured RED exists |
| CON-257 | **demoted to `Reopened`** | no artefact, no commit, no in-source record of the fix — nothing supports the closure |

All four recorded items are `reproduced-host-fixture` on a `host-only` surface. None is a live-device
observation, so none was recorded as `reproduced-live`. Evidence: `docs/qa/repro-gate-unset-2026-12-04/VERIFICATION.md`
plus each item's own artefact.

After the change: `validate` OK (605 items), and `SELECT count(*) ... type='Bug' AND status LIKE '%Fixed.md%' AND
reproduction_state='UNSET'` returns **0**. `scripts/testing/sync_issues_docs.sh` regenerated the trackers and
exported all four §11.4.60 classes.

The two demotions are NOT claims that the defects are broken again. They say the closure was unsupported, which
is all the evidence supports.

## HISTORY — Revision 7 body (2026-12-03 22:29 UTC; superseded)

### RESTART NOTE (read first)
The Pi extension `~/.pi/agent/extensions/pi-constitution.ts` was FIXED on 2026-12-03 ~16:40 and is byte-identical to `plugins/pi-constitution/pi-constitution.ts` (md5 `77d0da36…`). A Pi session started BEFORE that time runs the OLD in-memory module and still shows the false "Constitution submodule missing … Proceed anyway (risking governance drift)?" prompt. **Restart Pi; the correct line afterwards is `Constitution: self (canonical root at /home/milosvasic/Projects/constitution)` with no prompt.** Evidence: `plugins/pi-constitution/detect.test.mjs` = 11/11 PASS, including case `i` that reproduces the exact production failure (git probe returns null → state must stay `self`, `gitRootSource=.git-entry`).

### OPERATOR CONSTRAINT IN FORCE
**D20 (verbatim):** "Do not trigger or use any of Claude Toolkit claude native aliases (claude1, claude2, claude3, claude4, claude5) since we are using them now heavily on different project(s) !!!" — all such workers were terminated 16:04; `~/.cache/jev-safety/{run_worker,launch}.sh` are renamed `*.DISABLED-claude-aliases-forbidden`. Consequence: the mandatory independent Opus/Sonnet reviews (§11.4.209) CANNOT run until the operator lifts the ban or quota frees (claude1 was at 0.96 seven-day utilization, reset ≈ 2026-12-08 05:00 UTC). Items needing a review park as REVIEW-OWED — never reported done.

### State at write time (rev 7)
- `main` = **101ea690**, ff-landed, and **all 9 upstreams read CURRENT** (`scripts/sync/push_all_upstreams.sh --apply` → `RESULT: every upstream carries the sha -- exit 0`). Upstream PR #51 (`docs/requests/constitution_requests.md`, items CON-600..628) is merged in; `docs/workable_items.db` resolved to the upstream copy (593 items, integrity ok, max CON-628).
- Landed that cycle (4 commits + merge, all PROVISIONAL-labelled):
  1. `3f70f795` temp-hygiene (CON-616/617/622) — subshell-safe registration, `$BASHPID` re-raise, caller-trap chaining, three-part leak oracle, sweep guard.
  2. `1d8d6088` Jev bundle round-2 fixes (CON-600/602/604/607) — one calibration-state schema + contract test, shared row selection, bounded hook path, honest live test, rank precedence, OpenRouter key/base guard, unguarded `rm -rf` loop in `tests/jev/lib_assert.sh`.
  3. `c862ed32` governance self-detection (CON-624) — extension + shared resolver + runtime-derived pointer + `pi_ran` crash-vs-timeout + manifest gate refuses a non-roster acceptor.
  4. `75677692` cycle docs (DECISIONS D17..D21, MASTER_TODO wave results).
- Worktrees (NOT landed at that time; their own branches): `~/.cache/claude-tmp/wt-setup` (`feat/setup-sh`, round-4 commits) and `wt-update` (`feat/update-sh`, round-3 commits). `wt-basegates` (`fix/base-gates`) was GO-with-follow-ups from round 1.
- `submodules/claude_toolkit`: 48 uncommitted paths (J-09b resolver + the MCP raw-state-to-hosted parity fix T2, RED→GREEN 52/0 verified by the killed worker before it stopped). **Not committed, not reviewed, pointer unchanged.** Snapshot exists at `/mnt/DATA7TB/helix-work/evidence/toolkit-wip2-*.tgz`.

### In flight at write time (rev 7)
1. Suite-manifest regeneration + `--verify-manifest` + `CM-FULL-SUITE-MANIFEST-COMPLETE` (writes only `config/full_suite_manifest.tsv`).
2. tmp-leak ROUND 4 structural fix (S-1…S-6, renamed-interpreter blindness, guard-SIGKILL, T1 precision, RM-D) in `scripts/lib/tmp_run_dir.sh` + `tests/lib/*`.
3. `update.sh` round-3 verification (R2-1 assume-unchanged data loss; R2-2 fail-open walk) in `wt-update`.
4. `setup.sh` round-4 verification (C1 critical rollback data loss; I1 identity on incoming content; I2 dangling marker; I3 orphan gitlink; I4 codegraph false "finished") in `wt-setup`.

### Owed at write time (rev 7), in priority order
1. Collect the four agents' evidence; commit the manifest change; commit the tmp-leak round 4; land the two worktrees only after their verification passes.
2. **Commit the claude_toolkit J-09b work** (48 paths) once a review is possible — or commit it as a PROVISIONAL branch commit purely to stop loss, without landing it on its `main`.
3. Reviews owed (§11.4.209 blocked by D20): bundle round 2, tmp-leak round 4/5, base-gates round 3, update round 4, setup round 5, toolkit J-09b round 1.
4. Then: J-15 (`update.sh`/`setup.sh` post-update codegraph+lumen SYNC, user-space pinned installs, `HELIX_WORK_DIR`/`HELIX_TOOLS_DIR` path configuration per D17), live acceptance on a COPY of `/mnt/DATA1TB/projects/naked_but`, §11.4.40 full-suite retest, then the release tag `helixconstitution-v73.5` (decimal carry from v73.4) with the provisional labelling of §11.4.290(G).
5. Backlog then: 593 workable items — 492 Queued, 57 In progress, 30 Ready for testing.

### Host facts (rev 7)
`/` was at 100% (893M free) at 11:12 and at ~70% (≈470G free) at 17:00 that day after the reclamation pass; all agent working data lived under `/mnt/DATA7TB/helix-work/`. Host load ~66 during the cycle (Lumen bulk index kept running by D13). Disk-heavy suites must run one at a time.

## HISTORY — REV 7 ADDENDUM, 2026-12-03 18:10 UTC (state after the verification wave)

- `main` = **669614e9**, all 9 upstreams CURRENT (`RESULT: every upstream carries the sha -- exit 0`).
- Also landed since rev 6: `6dc28dc7` manifest census 1079→1114 rows (+35, −0, 0 dup, guide resynced);
  `6d62aa1b` pi-constitution detection now uses `node:fs` instead of `pi.exec("test"/"grep"/"readlink")`
  (a gated/failed probe used to produce the false "submodule missing" prompt);
  `669614e9` temp-hygiene round-4 test precision (no_leak 8/0, sweep guard 66/0).
- `--verify-manifest` then exited 3 on ONE problem only: the excluded-set lock diff
  (`tests/jev_live/lib.sh`, `tests/jev_live/run_matrix.sh`, `tests/pi-constitution/lib.sh`).
  Accepting an excluded-set change is a **rostered human** act (§11.4.240 / D5) and was deliberately NOT forged.
  *(No longer the state of the tool — see CURRENT STATE.)*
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

## HISTORY — REV 8, 2026-12-03 19:20 UTC (autonomous overnight mode, operator AFK)

`main` = **d610a578**, all 9 upstreams CURRENT. Nothing uncommitted except two test files owned by a
running agent (`scripts/fastcycle/tests/test_consumer_required_*.sh` — the harness-precondition fixer).

### Landed since rev 7
- `54132152` **toolkit J-09b pinned** — submodule `main` = `0f2101c`, verified identical on all FOUR of its
  upstreams; the change is the one shared endpoint/key resolution contract + MCP skeleton parity.
- `dc04a773` **base gates landed** (account-name-free, manifest census 1114) including `69c16f5f` census rows
  for that day's new tests + guide resync; pushed after the agent's merge (it had not published).
- `a06ba5f9` **summary generators** (§11.4.12/.53/.60) + `sync_issues_docs.sh` + 13/13 tests.
- `e85aaee1` + `d3158063` **12 workable items closed** with evidence (9 Tasks, 3 Bugs with full §11.4.294
  records; the engine refused the Bug closures twice until `env`+`signature` were real). Ready-for-testing 30→18.
- `d610a578` **D17 wired into a real consumer** — `generate_summaries.sh` now resolves the work root via
  `helix_work_dir.sh` when `TMPDIR` is unset (proved with `env -u TMPDIR … --check` rc 0).

### Owed at rev 8, in priority order
1. `a85bc807` setup.sh review+merge was STILL RUNNING (91+ min; the 570-test suite on a loaded host). Its
   verification already stood: C1 data-loss guard PASS, I1/I2/I3 PASS, I4 PASS with 2 residuals.
2. `4f585ccc` update.sh review+merge (R2-1/R2-2 verified PASS; RM1/RM5/RM6 killed) — awaiting its verdict.
3. `7ce76d25` harness precondition → unblocks CON-183, CON-184, CON-224.
4. `42f712a1` CON-627 (2 gates with no seam) + CON-628 (4 UNCONFIRMED rows) — docs only.
5. `05a90371` toolkit skeleton-parity FAIL-CLOSED (a mutant leaked raw state to a hosted origin while green).
6. `68496b83` CON-618 label switch, **default OFF** so the canon shape is untouched; flipping needs an
   operator amendment to §11.4.182 ext (8) — a proposal doc is part of that deliverable.
7. Then: §11.4.40 full-suite retest → `helixconstitution-v73.5`.

### Needed the OPERATOR at rev 8 (as recorded then)
- `gh` PR creation blocked org-wide by the fine-grained-token lifetime policy (>366 d) → every landing records
  `PR OWED`. Unblock: shorten that token, or install a classic token.
- Rostered `--accept-excluded-change <id>` for the 3 helper files (excluded-set lock).
- CON-615: §12.9 is cited 4× in `Constitution.md` with NO heading — authoring the missing rule is an
  operator act; only a proposal may be produced autonomously.
- CON-602/606/613/614/625/626 per the intake report's "Needs the OPERATOR" list.

## HISTORY — REV 9, 2026-12-04 00:40 UTC (overnight cycle, second stretch)

`main` = **4c46a50e**, **all 9 upstreams CURRENT**. Backlog: **598 items**, `validate: OK`. Nothing
uncommitted except work owned by three running agents (two bug-audit batches and the env-read/ledger job).

### Landed since rev 8 — the release was then code-complete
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
  copies first). `update_readme_doc_links.sh --check` became rc 0 for the first time.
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
- Decisions **D22–D27** recorded, including D26: a `git reset --hard` destroyed uncommitted work and made a
  commit message describe work its tree no longer contained — now banned on a dirty tree, and commit messages
  go through `-F <file>` because backticks in a double-quoted `-m` have bitten this repo twice.

### Gate state at rev 9
badge self-validated PASS · zero-findings sweep PASS · zero-findings ratchet PASS (1311 = ceiling, zero headroom
— so that night's work had to not add findings) · gate-ledger ratchet PASS (391 unimplemented < 394) · escape
ratchet honest `BASELINE SKIP operator_decision_pending` · manifest down to the **excluded-set lock only** ·
`tests/update` full scenario sweep **UNCONFIRMED** (did not finish inside a 1 500 s bound on this host) ·
§11.4.40 heavy retest **NOT RUN**.

### Release v73.5 as it then stood: three operator acts (`docs/qa/release-runbook.md`)
1. `bash scripts/run_full_suite.sh --verify-manifest --accept-excluded-change <rostered-id>` — the suite then
   REFUSED to start until a rostered human accepted the excluded set.
   *(Superseded: `--verify-manifest` answers `RESULT: MANIFEST-OK` today; see CURRENT STATE.)*
2. `TMPDIR=/tmp bash scripts/run_full_suite.sh --include-heavy` — the §11.4.40 retest (TMPDIR choice justified
   by D27: 17 ms vs 277 ms for a trivial SQLite WAL write, and >300 s blocks in the engine tests on that mount).
3. `bash scripts/tag_and_release.sh helixconstitution-v73.5` then push with `--tags`. No manual badge edit is
   needed: the badge computer reads the version from the tag. *(Superseded as the supported path by
   `scripts/release.sh`; see `docs/qa/release-runbook.md`.)*

### Still owed to the operator at rev 9
PR creation (fine-grained-token lifetime, org-wide), the §11.4.209 independent reviews (D20 bans the aliases),
CON-629 (escape-ratchet ceiling), CON-630 (verifier-seam ledger row), CON-615 (the §12.9 text has no heading).

## HISTORY — 2026-12-04 ~22:00 UTC, CON-583: `fc_timer` selftest — two root causes, both fixed

Landed in an isolated worktree (not the CURRENT STATE above; that stays the conductor's).

1. **Candidate fingerprint resolved to a non-repository.** `fc_timer.sh` took a FIXED four levels above
   its own directory as the default repo root — correct only for the VENDORED layout. Self-hosted (this
   canon's own checkout) that is the PARENT of the repository (`/home/milosvasic/Projects`, not a git
   checkout), so every row carried `candidate_fingerprint=UNKNOWN` — rows the metatest V3-m6 guard
   refuses. Now resolved through the canon's ONE two-layout resolver (`scripts/lib/constitution_layout.sh`,
   `cl_owner_project_of`) + a `--show-superproject-working-tree` fallback, lazily so `FC_TIMING=0` stays a
   pure no-op. The selftest's own expectation was loosened by the same defect (its `ROOT` was the same
   parent) and is now derived independently from git.
2. **A wall-clock bound standing in for a state question.** The F-A signal-deferral assertions measured
   elapsed time from process start against `< 1500 ms`; ambient scheduling delay inflates that without
   bound (captured: 4944 ms for `F-A-run-XFSZ` while ten other signals in the same loop were 773–1141 ms;
   and 906 → 1105 ms for the same case under 16 extra spinners). The assertion now reads the property as
   STATE: the 3 s foreground child appends a marker after it finishes and python samples the marker the
   instant the case process is reaped — deferral ⇒ present, immediate ⇒ absent; the deferring variant of
   the same child is the per-signal control needle. Elapsed is printed for the record, never asserted.
