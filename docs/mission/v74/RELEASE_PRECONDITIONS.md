# v74 — §11.4.40 Release Preconditions Assessment

| Field | Value |
| --- | --- |
| Revision | 2 |
| Last modified | 2026-12-09T18:00:00Z |
| Status | active |
| Scope | READ-ONLY assessment of the four preconditions a §11.4.40 full retest + release tag depends on. **Nothing was tagged, pushed, built, flashed, or retested to produce this document.** |
| Assessed tree | `main` @ `1cc641dc19a43b168ecd90569fb8fd8fb680ba6d` (sha12 `1cc641dc19a4`) |
| Verdict summary | **3 NO-GO, 1 GO-with-caveat.** The release phase must not start yet. |

## Why this assessment exists

Both release blockers this session carried were STALE, and the real obstacle was something else
entirely, so the next phase was about to start on assumptions:

| Assumed blocker | Measured reality (this session) |
| --- | --- |
| GitVerse Accept-header rejects the API | **Already fixed.** `scripts/forge/providers/gitverse.sh:7-9` documents the versioned `Accept` and a live GET proof. Re-proved below: HTTP 200. |
| GitHub classic PATs do not work | **False.** Both GitHub release read-backs answered with real release objects. |
| — | **The real blocker is TREE CHURN from concurrent agents** (item 3), plus an un-pushed `main` (item 1). |

## Item 1 — Upstream parity: **NO-GO**

Command (exactly as run, read-only):

```bash
bash scripts/sync/verify_upstream_parity.sh --repo .
```

Quoted result, verbatim:

```text
== .  branch=main sha=1cc641dc19a4
  BEHIND       ssh://codeberg.org/HelixDevelopment/constitution.git  tip 62b528f0ae355a8dc62734a714c9f8fb7d6c978d, push owed (fast-forward)
  BEHIND       git@gitflic.ru:helixdevelopment/helixconstitution.git  tip 62b528f0ae355a8dc62734a714c9f8fb7d6c978d, push owed (fast-forward)
  BEHIND       git@github.com:HelixDevelopment/constitution.git  tip 62b528f0ae355a8dc62734a714c9f8fb7d6c978d, push owed (fast-forward)
  BEHIND       git@github.com:HelixDevelopment/HelixConstitution.git  tip 62b528f0ae355a8dc62734a714c9f8fb7d6c978d, push owed (fast-forward)
  BEHIND       git@github.com:vasic-digital/HelixConstitution.git  tip 62b528f0ae355a8dc62734a714c9f8fb7d6c978d, push owed (fast-forward)
  BEHIND       git@gitlab.com:helixdevelopment1/helixconstitution.git  tip 62b528f0ae355a8dc62734a714c9f8fb7d6c978d, push owed (fast-forward)
  BEHIND       git@gitlab.com:vasic-digital/HelixConstitution.git  tip 62b528f0ae355a8dc62734a714c9f8fb7d6c978d, push owed (fast-forward)
  BEHIND       git@gitverse.ru:helixdevelopment/HelixConstitution.git  tip 62b528f0ae355a8dc62734a714c9f8fb7d6c978d, push owed (fast-forward)
  BEHIND       ssh://git.m3w.org:2222/Helix/constitution.git  tip 62b528f0ae355a8dc62734a714c9f8fb7d6c978d, push owed (fast-forward)
RESULT: BEHIND-OR-DIVERGED (9 finding(s), 0 undetermined) -- exit 1
```

**Reading the result correctly (the coarse label is misleading).** The script's top-line verdict is
`BEHIND-OR-DIVERGED`, but its per-remote line says `push owed (fast-forward)`, and the underlying git
relationship confirms which one it is:

| Check | Command | Result |
| --- | --- | --- |
| Is the upstream tip an ancestor of local `HEAD`? | `git merge-base --is-ancestor 62b528f0ae35 HEAD` | **YES** |
| Commits upstream has that local does not | `git log --oneline HEAD..62b528f0ae35` | **empty** |
| Commits local has that upstream does not | `git rev-list --count 62b528f0ae35..HEAD` | **18** |

So this is **not divergence**: local `main` is 18 commits AHEAD of the upstream tip and every one of
the 9 remotes is a fast-forward away from parity. `0 undetermined` means every remote was actually
read (no unreachable/BLIND legs).

Why this blocks: §11.4.299 — merged is not delivered until pushed; §11.4.40 step 6/7 cannot be
attested for a tree whose `main` exists on no mirror. A tag cut now would be pushed onto remotes that
do not carry the commits the tag's notes describe.

**Exact next action**
1. `bash scripts/sync/push_all_upstreams.sh` — dry run; read the plan.
2. `bash scripts/sync/push_all_upstreams.sh --apply` — sanctioned fast-forward push path (§2.1,
   §11.4.113; never force).
3. Re-run `bash scripts/sync/verify_upstream_parity.sh --repo .` and require
   `RESULT: CURRENT` / exit 0 before the release phase resumes.

## Item 2 — Tree state: **GO (clean) — with a live-churn caveat**

| Measurement | Value |
| --- | --- |
| `git status --porcelain \| wc -l` | **0** dirty files (measured twice, before and after all probes; still 0) |
| Branch / HEAD | `main` / `1cc641dc19a4` |
| Build or flash process running | **None.** No `mkimage`, `packer`, `gradle`, `bitbake`, `podman build`, `docker build`, or `flash` process exists |
| Full suite lock (`.full_suite.lock`) | absent |
| Load average | `5.04 3.27 4.13` |

**Caveat — concurrent agents are live even though the tree is clean:**

```text
$ ps -eo pid,pcpu,etime,args --sort=-pcpu
1826180 109   00:06  node .../bash-language-server start
1820580 55.5  00:28  node .../pi-subagents/.../subagent-runner-bootstrap.js async-cfg-52df3331...
1820588 52.9  00:28  node .../pi-subagents/.../subagent-runner-bootstrap.js async-cfg-d7c1e1a5...
1820564 50.2  00:29  node .../pi-subagents/.../subagent-runner-bootstrap.js async-cfg-646cd987...
1820573 48.2  00:28  node .../pi-subagents/.../subagent-runner-bootstrap.js async-cfg-89bc3b86...
2070867 37.2  03:32:20 pi
2996022 1.8   02:57:40 claude --resume 4324cfbf-... --name constitution
1831299        timeout 900 bash tests/test_run_full_suite.sh      <-- ran DURING this assessment
```

Four pi-subagent runners plus an active `test_run_full_suite.sh` were executing while this document
was written. A clean tree is a *snapshot* fact, not a steady state: any writer touching the checkout
between artefact creation and retest turns the §11.4.46 marker `STALE` and the retest
`REFUSED-RECENT-WORK (exit 12)` — which is precisely the failure mode item 3 quantifies.

**Exact next action:** none for cleanliness. Do all remaining measurement against a frozen tree
(`--snapshot`, item 3) so a concurrent writer cannot invalidate it.

## Item 3 — §11.4.46 recent-work precondition: **NO-GO**

The official checker, run read-only:

```text
$ bash scripts/testing/recent_work_validate.sh --check
RECENT-WORK: MISSING -- no validation artefact at
  /home/milosvasic/.cache/helix/recent_work/constitution-1cc641dc19a4/recent_work_validated.json.
  Run scripts/testing/recent_work_validate.sh --write first (11.4.46).
RECENT-WORK: MISSING
```

There is **no artefact for the current HEAD**. The four real `constitution-*` artefacts on disk all
cover *other* commits, and all four are `FAIL`:

| Artefact dir | Covers HEAD | Generated (UTC) | TTL | Verdict | items / pass / fail |
| --- | --- | --- | --- | --- | --- |
| `constitution-1a1692dafcef` | `611e878e5402` | 2026-12-07T10:31:29Z | 24h | FAIL | 60 / 31 / 7 |
| `constitution-5737dd09075b` | `f23514c05c06` | 2026-12-07T02:16:41Z | 24h | FAIL | 60 / 29 / 9 |
| `constitution-8a34f1e38a9b` | `549451ce962e` | 2026-12-06T10:16:42Z | 24h | FAIL | 60 / 24 / 13 |
| `constitution-be66a31a677a` | `efc5b8f74895` | 2026-12-05T12:51:54Z | 24h | FAIL | 60 / 24 / 13 |

Two independent reasons for NO-GO: **(a) HEAD mismatch** — none covers `1cc641dc19a4` (8 commits of
drift since the newest); **(b) the verdict itself is FAIL on every one of them** — 7 non-passing
recent-work items at best, so a retest launched off the newest artefact would rest on a failed
precondition even if the HEAD happened to match.

Scope note, measured, so this refusal is not a false positive: `--check` is an *inspection* mode and
correctly exits 0 while reporting MISSING. The refusing seam is the runner's run modes — from
`scripts/run_full_suite.sh:158-166`, exit **12 REFUSED-RECENT-WORK** fires when the root carries a
tracker (`docs/Issues.md` / `docs/Fixed.md`, both present here) and no fresh artefact covers this
exact tree (HEAD + working-tree state).

**Known cost:** `--write` takes **over 1200 s** (>20 min). It must NOT be run concurrently with the
agents now writing to this checkout, or the artefact will bind to a tree that has already moved by
the time it finishes.

**Exact next action (two admissible paths, in order of preference for churn):**
1. **Snapshot path (churn-proof, recommended).** Add the `--snapshot` option to the retest so the
   runner freezes `git archive HEAD` and invokes the validator with `--root <snapshot>`; the artefact
   then binds to the freeze's own fingerprint and no concurrent writer can stale it. Quiesce the four
   pi-subagent runners first so the freeze is not taken mid-write.
2. **Live-tree path.** Quiesce all concurrent agents (including `test_run_full_suite.sh`), then
   `bash scripts/testing/recent_work_validate.sh --write` (budget >1200 s), then confirm the artefact
   reads `verdict` = PASS **and** its `fingerprint.head` equals the then-current HEAD. Expect the
   recent-work items themselves to still need triage: the last four runs carried 7–13 failures, so
   `--write` may faithfully report FAIL rather than PASS.

## Item 4 — Per-platform release readiness: **GO (8/8 present)**

Targets are taken from `config/release.conf` (8 `TARGET=` rows). Existence of the most recent release
object, `helixconstitution-v73.8`, was probed read-only on every target. Credentials were read from
`~/api_keys.sh` **by variable name only** — no value was printed, logged or stored (§11.4.10).

Local tag fact for reference: `helixconstitution-v73.8` exists, annotated object `8fdff21b`,
peeled to commit `7fa68731e2bf`, creator date `2026-12-04 15:11:04 +0100`.

| # | Platform | Target repo | Tool on PATH | Token (by name) | v73.8 release object | Probe evidence |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | github | `HelixDevelopment/constitution` | `gh` → `/usr/bin/gh` | `GITHUB_TOKEN_PR_WRITE` PRESENT | **PRESENT** | `{"createdAt":"2026-12-04T14:11:04Z","isDraft":false,"tagName":"helixconstitution-v73.8"}` |
| 2 | github | `vasic-digital/helix_constitution` | `gh` → `/usr/bin/gh` | `GITHUB_TOKEN_PR_WRITE` PRESENT | **PRESENT** | `{"createdAt":"2026-12-04T14:11:04Z","isDraft":false,"tagName":"helixconstitution-v73.8"}` |
| 3 | gitlab | `helixdevelopment1/helixconstitution` | `glab` → `/snap/bin/glab` | `GITLAB_TOKEN` PRESENT | **PRESENT** | HTTP 200, `"tag_name":"helixconstitution-v73.8"` |
| 4 | gitlab | `vasic-digital/HelixConstitution` | `glab` → `/snap/bin/glab` | `GITLAB_TOKEN` PRESENT | **PRESENT** | HTTP 200, `"tag_name":"helixconstitution-v73.8"` |
| 5 | codeberg | `HelixDevelopment/constitution` | `curl` → `/usr/bin/curl` (gitea REST) | `CODEBERG_GITEA_TOKEN` PRESENT | **PRESENT** | HTTP 200, `{"id":14227914,"tag_name":"helixconstitution-v73.8",...}` |
| 6 | m3w | `Helix/constitution` | `curl` (gitea REST) | `M3W_GITEA_TOKEN` PRESENT | **PRESENT** | HTTP 200, `{"id":2071,"tag_name":"helixconstitution-v73.8",...}` |
| 7 | gitflic | `helixdevelopment/helixconstitution` | `curl` (REST) | `GITFLIC_TOKEN` PRESENT | **PRESENT** | HTTP 200; `v73.8` matched in `releaseTagModelList` |
| 8 | gitverse | `helixdevelopment/HelixConstitution` | `curl` (REST, versioned `Accept`) | `GITVERSE_TOKEN` PRESENT | **PRESENT** | HTTP 200, `id=549043368 tag=helixconstitution-v73.8 draft=false created=2026-12-04T14:09:49Z` |

Supporting tools: `gh`, `glab`, `curl`, `jq`, `python3` all present. **`tea` is MISSING** — it is not
required: the gitea-family targets (codeberg, m3w) are driven through the gitea REST API with `curl`,
which is what the table above exercised successfully.

**Note on the GitVerse 415 (worth preserving, it is the stale blocker restated).** A naive probe
`GET /releases/tags/<tag>` with `Accept: application/json` answers **HTTP 415
UNSUPPORTED_MEDIA_TYPE**. That is content negotiation, not an outage — the provider requires
`Accept: application/vnd.gitverse.object+json;version=1`, which answers **200**. This is documented
in-source at `scripts/forge/providers/gitverse.sh:7-9` and is why the "GitVerse Accept fix" blocker is
closed. Anyone re-probing with a plain `Accept:` header will re-invent the same false blocker.

**Exact next action:** none. All 8 targets were release-capable when measured on 2026-12-07. Since 2026-12-09 the Constitution's own set has 7 targets: Codeberg was removed by operator decision (`docs/forges_and_mirrors.md`). Re-probe only if the release window
slips past the operator's token-rotation cadence.

## Consolidated verdict

| # | Precondition | Verdict | Blocking? | Exact next action |
| --- | --- | --- | --- | --- |
| 1 | Upstream parity (§11.4.299) | **NO-GO** — 18 commits ahead on 9/9 remotes, fast-forward push owed | **YES** | `push_all_upstreams.sh` dry run → `--apply` → re-run parity, require exit 0 |
| 2 | Tree state | **GO** — 0 dirty files, no build/flash running | No | None; take all further measurement from a frozen snapshot |
| 3 | §11.4.46 recent-work artefact | **NO-GO** — MISSING for `1cc641dc19a4`; nearest 4 artefacts are FAIL on other HEADs | **YES** | Quiesce agents, then `recent_work_validate.sh --write` (>1200 s) **or** prefer the `--snapshot` retest path |
| 4 | Per-platform release readiness | **GO** — 8/8 targets has tool + token + v73.8 object | No | None |

**The release phase must not start.** Two hard blockers, in dependency order: **(1) push `main` to
all 9 mirrors**, then **(3) produce a PASS recent-work artefact against a tree that cannot move under
the run**. Item 3 is the one that burned earlier attempts — treat the concurrent pi-subagent runners
as the primary adversary and use the snapshot path rather than racing them.

## Honest boundary (§11.4.6)

This document records **point-in-time, read-only measurements**, and only those four axes:

- It does **not** prove the tree correct, releasable, or §11.4.40-compliant. No retest was run; §11.4.40
  itself (full pre-build sweep, post-build sweep, full mutation sweep, Challenge sweep, tracker audit,
  CONTINUATION sync) remains entirely unexecuted and unattested.
- Item 2's "0 dirty files" is a snapshot, already invalidated as a steady-state claim by the live
  agent processes captured alongside it. It says nothing about whether those agents will write next.
- Item 4 proves a release object **exists** on each platform. It does not prove its body, notes,
  assets or assets-integrity are correct, nor that a *new* tag would publish successfully — only that
  the tooling, the credentials and the read path are live, which is what the preconditions need.
- The `--write` duration (>1200 s) and the concurrent-agent count are operator-reported/measured
  facts of this host at this moment, not constants.
- No tag was created, no push performed, no build or flash run, and no file outside this document was
  modified in producing it.
