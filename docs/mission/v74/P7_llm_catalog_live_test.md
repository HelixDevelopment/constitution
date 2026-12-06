# P7 — LLM_CATALOG LIVE INTEGRATION TEST (v74)

**Revision:** 1
**Last modified:** 2026-12-06T01:43:00Z
**Phase:** P7 ACCEPTANCE LOOP
**Mission:** `docs/mission/v74/MISSION.md` (v74 Production-Readiness)
**Produced by:** P7 live-test worker (subagent)
**Consuming project under test:** `/mnt/DATA1TB/projects/llm_catalog` (Go 1.26 movie-library cataloguer, module `llm-catalog`, 227 tracked files, 111 `.go`)
**Constitution snapshot tested:** `8c65c8c5a879dd2f8c0f57492dd236838b1d27dc`
**Constitution local `main` at snapshot:** `fce6556f7494` (see §1.3 — it moved three times during the audit)

---

## 0. Verdict

The constitution's **consumer-facing plumbing works** and its **gates do not**.

| Area | Result |
|---|---|
| Pin bump to a fetchable constitution tip, committed + pushed to all 6 upstreams with read-back | **PASS** |
| `setup.sh --check-only` (hook wiring, drift) | **PASS** (before and after) |
| Dependency-manifest gates (`verify_helix_deps_manifests.sh`, `cm_helix_deps_manifest_present.sh`) | **PASS** (before and after) |
| `verify-all-constitution-rules.sh` | **PASS at old pin → FAIL at new pin** (regression) |
| `update_constitution.sh --check` truthfulness | **FAIL** (cannot see upstream `main`) |
| `verify_constitution_latest.sh` at a provably perfect pin | **FAIL** (false-positive refusal) |
| Consumer's own CI (`scripts/ci-local.sh`) | **FAIL** — 3 Go stages, caused entirely by the constitution |

**10 issues found: 7 constitution-side, 3 llm_catalog-side.** One of them (I5) breaks `go build`, `go vet`, `go test` **and** `go list` for every consuming Go project, and is unfixed at the published tip, at the local HEAD, and at the older pin.

---

## 1. Pin delta

### 1.1 Recorded state — llm_catalog's gitlink was **drifted**

The briefing's premise ("the submodule's pinned gitlink is `52248269…`") was only half true. The repository had **two different values**:

```
$ git ls-tree HEAD submodules/constitution | awk '{print $3}'
2c0b3ad16a12799eefa7d8a59cdd5544857ce277          # committed gitlink

$ git ls-files -s submodules/constitution
160000 52248269f22dced252c1168f282201f6fec7ce93 0  submodules/constitution   # index / staged

$ git -C submodules/constitution rev-parse HEAD
52248269f22dced252c1168f282201f6fec7ce93          # checkout

$ git diff --cached -- submodules/constitution
-Subproject commit 2c0b3ad16a12799eefa7d8a59cdd5544857ce277
+Subproject commit 52248269f22dced252c1168f282201f6fec7ce93
```

A previous session had **staged** a bump and never committed it. So the pin the repository *records* (`2c0b3ad1`) was far older than the pin it was *running* (`52248269`).

### 1.2 How far behind

Measured against the codeberg upstream; the upstream-relative numbers are stable, the HEAD-relative ones drifted (§1.3):

| Commit | Date | Behind published tip (`8c65c8c5`) | Behind local HEAD at snapshot |
|---|---|---|---|
| `2c0b3ad1` — **committed** gitlink | 2026-11-26 11:21 | **561** | 602 |
| `52248269` — **staged/checked-out** pin | 2026-12-05 15:23 | **94** | 135 |
| `8c65c8c5` — published upstream tip | 2026-12-05 22:34 | 0 | 41 |

`git describe` for the staged pin: `helixconstitution-v73.8-278-g52248269f`.

**Pin delta applied by this task: 94 commits** (`52248269` → `8c65c8c5`).

### 1.3 The constitution's own `main` is unpublished and was moving during the audit

The briefing instructed a bump "to current constitution HEAD". That is **not possible for a consuming project**, because the local HEAD is on no upstream at all:

```
$ git rev-list --count codeberg/main..HEAD
41
$ git merge-base --is-ancestor HEAD codeberg/main && echo ON || echo NOT-ON-UPSTREAM
NOT-ON-UPSTREAM
```

Every constitution upstream was probed (`git ls-remote <remote> refs/heads/main`):

| Remote | `refs/heads/main` |
|---|---|
| codeberg, github, github_helixdevelopment, gitlab_vasic_digital, gitverse, m3w, upstream | `8c65c8c5a879dd2f8c0f57492dd236838b1d27dc` |
| github_vasic_digital, gitlab_helixdevelopment1 | `7ce5ff76f82663ef9e66a8dcd70b85f76cbe0898` (ancestor of `8c65c8c5` — mirror lag) |
| gitflic | unreachable during the probe (emitted a post-quantum key-exchange warning, then no line) |

`44d49e65` (HEAD at session start) was on **none** of them. During the audit the local `main` advanced three times by a concurrent writer — `44d49e65` → `06fba752` → `fce6556f` — so "current constitution HEAD" is neither fetchable nor stable. **I therefore pinned to `8c65c8c5`, the highest commit that is actually reachable on every upstream.** The constitution's own tool agrees this is mandatory (I1 quotes it refusing the alternative).

---

## 2. Method

Every check below was run **against the real llm_catalog clone**, through the constitution's own scripts, with output captured to files. No check was inferred. Where a tool produced a suspicious empty/negative result, a **control needle** was run through the same instrument before the result was believed (§11.4.201(7)(b)).

Environment note: llm_catalog's `scripts/ci-local.sh` redirects `GOCACHE`/`TMPDIR`/`GOTMPDIR` to `/mnt/DATA7TB/llm_catalog` because this host's root filesystem has previously hit 100%. I reused those paths for my own `go` invocations rather than letting anything write to `/`.

---

## 3. Commands run, with real exit codes

### 3.1 Before the bump (pin `52248269`)

| # | Command | Exit | Result |
|---|---|---|---|
| 1 | `bash submodules/constitution/scripts/update_constitution.sh --check` | **0** | `UPDATE_AVAILABLE=no` — **wrong**, 94 commits behind |
| 2 | `bash submodules/constitution/scripts/setup.sh --check-only` | **0** | PASS, hooks in sync |
| 3 | `bash submodules/constitution/scripts/deps_manifest/verify_helix_deps_manifests.sh --root .` | **0** | `VERDICT: PASS (pass=12 fail=0 blind=0 skip_third_party=19 known=0)` |
| 4 | `bash submodules/constitution/scripts/gates/cm_helix_deps_manifest_present.sh` | **0** | `✅ CM-HELIX-DEPS-MANIFEST-PRESENT: PASS` |
| 5 | `bash submodules/constitution/scripts/verify-all-constitution-rules.sh` | **0** | `SWEEP-RESULT\|PASS\|checks=6\|pass=6\|fail=0` |
| 6 | `bash submodules/constitution/scripts/sync/verify_constitution_latest.sh --root .` | **1** | `BEHIND … NOT-LATEST (22 finding(s))` |
| 7 | `bash scripts/ci-local.sh` | **1** | go build/vet/test FAIL |

Command 1 output, verbatim:

```
[update-constitution] project: /mnt/DATA1TB/projects/llm_catalog
[update-constitution] submodule: submodules/constitution
[update-constitution] before: 52248269f22dced252c1168f282201f6fec7ce93
[update-constitution] target: helixconstitution-v73.8 = 7fa68731e2bf9263973011f8c4a044c8d8c83518
UPDATE_AVAILABLE=no
[update-constitution] already up to date: current 52248269f22dced252c1168f282201f6fec7ce93 is ahead of helixconstitution-v73.8
```

The **same** command with an explicit `--ref` to the actual upstream tip, on the same repository seconds later:

```
$ bash submodules/constitution/scripts/update_constitution.sh --check --ref 8c65c8c5a879dd2f8c0f57492dd236838b1d27dc
[update-constitution] before: 52248269f22dced252c1168f282201f6fec7ce93
[update-constitution] target: 8c65c8c5a879dd2f8c0f57492dd236838b1d27dc = 8c65c8c5a879dd2f8c0f57492dd236838b1d27dc
UPDATE_AVAILABLE=yes
[update-constitution] 94 new commit(s) up to 8c65c8c5a879dd2f8c0f57492dd236838b1d27dc
EXIT=0
```

### 3.2 The bump (sanctioned path)

| # | Command | Exit | Result |
|---|---|---|---|
| 8 | `bash submodules/constitution/scripts/update_constitution.sh --ref 8c65c8c5a879…` | **0** | checkout moved; gitlink staged; post-update hook ran **with errors** (I3/I4/I6) |
| 9 | `git commit -- submodules/constitution` | **0** | `61d88756d34ce9d6418e10bdc68866f356e3432b` |
| 10 | `bash submodules/constitution/scripts/sync/push_all_upstreams.sh --repo . --sha 61d88756 --branch main` (dry run) | **1** | 6 × `BEHIND … push owed (fast-forward)`; `DRY-RUN: nothing pushed` |
| 11 | `… push_all_upstreams.sh … --apply` | **0** | 6 × `PUSHED`, read-back 6 × `CURRENT`; `RESULT: every upstream carries the sha -- exit 0` |

Command 11 read-back, verbatim:

```
-- read-back --
== .  branch=main sha=61d88756d34c
  CURRENT      ssh://codeberg.org/milosvasic/llm_catalog.git  61d88756d34ce9d6418e10bdc68866f356e3432b
  CURRENT      git@gitflic.ru:milosvasic/llm_catalog.git  61d88756d34ce9d6418e10bdc68866f356e3432b
  CURRENT      git@github.com:milos85vasic/llm_catalog.git  61d88756d34ce9d6418e10bdc68866f356e3432b
  CURRENT      git@gitlab.com:milos85vasic/llm_catalog.git  61d88756d34ce9d6418e10bdc68866f356e3432b
  CURRENT      git@gitverse.ru:milosvasic/llm_catalog.git  61d88756d34ce9d6418e10bdc68866f356e3432b
  CURRENT      ssh://git.m3w.org:2222/milos85vasic/llm_catalog.git  61d88756d34ce9d6418e10bdc68866f356e3432b
RESULT: every upstream carries the sha -- exit 0
```

The commit contained **only** the gitlink. llm_catalog's pre-existing staged `QWEN.md` and `helix-deps.yaml` were deliberately left staged and uncommitted (§11.4.293 scope discipline):

```
$ git diff --cached --name-status     # after the commit
A	QWEN.md
A	helix-deps.yaml
$ git ls-tree HEAD submodules/constitution
160000 commit 8c65c8c5a879dd2f8c0f57492dd236838b1d27dc	submodules/constitution
```

### 3.3 After the bump (pin `8c65c8c5`)

| # | Command | Exit | Result |
|---|---|---|---|
| 12 | `update_constitution.sh --check` | **0** | `UPDATE_AVAILABLE=no` — now *accidentally* correct, still blind (I1) |
| 13 | `setup.sh --check-only` | **0** | PASS, hooks in sync |
| 14 | `verify_helix_deps_manifests.sh --root .` | **0** | `VERDICT: PASS (pass=12 fail=0 blind=0 skip_third_party=19 known=0)` |
| 15 | `cm_helix_deps_manifest_present.sh` | **0** | `✅ … PASS (root=/mnt/DATA1TB/projects/llm_catalog)` |
| 16 | `verify-all-constitution-rules.sh` | **1** | `SWEEP-RESULT\|FAIL\|checks=7\|pass=6\|fail=1` — **regression** (I3) |
| 17 | `verify_constitution_latest.sh --root .` | **1** | `NOT-LATEST (21 finding(s))` at a *perfect* pin (I2) |
| 18 | `scripts/ci-local.sh` | **1** | go build/vet/test FAIL — unchanged (I5) |
| 19 | `go list ./...` (control) | **1** | 0 packages, 4 errors — enumeration itself broken (I5) |
| 20 | `go list ./pkg/...` + `go build ./pkg/... ./cmd/...` (control needle) | **0** | instrument and llm_catalog's own code both work (I5) |

Command 17 output, verbatim — the tool's **own lines contradict each other**:

```
CURRENT   gitlink == checkout 8c65c8c5a879
CURRENT   constitution == upstream main 8c65c8c5a879
NESTED   31 submodule row(s), 21 not initialised/at pin
RESULT: NOT-LATEST (21 finding(s), 0 undetermined) -- exit 1
```

Command 18 summary, verbatim:

```
===== CI SUMMARY =====
STAGE                            RESULT TIME
gofmt (tracked .go files)        PASS   0s
go build                         FAIL   0s
go vet                           FAIL   1s
go test                          FAIL   35s
api contract drift               PASS   3s
python reference provider conformance PASS   0s
readme logo                      PASS   2s
shellcheck                       PASS   0s
phase1 suite (test_phase1.sh)    SKIP   0s

SKIP means the check did not run; it is not evidence of a pass.

RESULT: FAIL — at least one stage failed.
```

---

## 4. Issues

### Constitution-side (7)

#### I1 — `update_constitution.sh` targets a stale release tag and can never see upstream `main`

- **What:** the update path resolves its target from the newest **release tag** (`helixconstitution-v*`), falling back to `origin/main` only when no tag exists. `helixconstitution-v73.8` is **372 commits** behind upstream `main`, so the consumer is told it is current while it is 94 commits stale.
- **Command:** `bash submodules/constitution/scripts/update_constitution.sh --check`
- **Output:** `target: helixconstitution-v73.8 = 7fa68731…` / `UPDATE_AVAILABLE=no` / `already up to date: current 52248269… is ahead of helixconstitution-v73.8`
- **Code:** `scripts/update_constitution.sh:553` selects the tag; `:15` documents it.
- **Classification:** **CONSTITUTION defect.** The sanctioned consumer update path is a §11.4.201 false-negative — it cannot report staleness for any pin at or after the newest tag. It also makes §11.4.299(H) ("the constitution submodule itself is always the latest upstream main") unreachable through the sanctioned path.

#### I2 — `verify_constitution_latest.sh` fails a provably-perfect pin

- **What:** the tool counts the constitution's own **UNINITIALISED nested submodules** as blocking findings. At the moment the pin *is* upstream `main`, it still reports `NOT-LATEST` and exits 1, because the consumer never initialises the constitution's 27 nested submodules (and should not have to).
- **Command:** `bash submodules/constitution/scripts/sync/verify_constitution_latest.sh --root /mnt/DATA1TB/projects/llm_catalog`
- **Output:** `CURRENT constitution == upstream main 8c65c8c5a879` … `NESTED 31 submodule row(s), 21 not initialised/at pin` … `RESULT: NOT-LATEST (21 finding(s), 0 undetermined) -- exit 1`
- **Code:** `scripts/sync/verify_constitution_latest.sh:47` (`UNINITIALISED` → `F1++`) and `:61` (`F1 > 0` → exit 1).
- **Classification:** **CONSTITUTION defect.** §11.4.201(1) false-positive refusal: it red-flags a correct state, and it contradicts its own `CURRENT` lines in the same output. Structurally incapable of returning 0 for a normal consumer.

#### I3 — README badges diverge from computed values; `CON-707` fails on the constitution's own tree (regression)

- **What:** at `8c65c8c5` the §11.4.32 sweep gained a 7th check (`CON-707-readme-badges-match-computed`) and it **fails on the constitution's own committed tree**. The sweep passed at the old pin (6/6) and fails at the new one (6/7) — a regression introduced within the 94 commits.
- **Command:** `bash submodules/constitution/scripts/verify-all-constitution-rules.sh`
- **Output:** `SWEEP|CON-707-readme-badges-match-computed|FAIL|1|§11.4.259 / §11.4.260 / §11.4.227(A)` / `SWEEP-RESULT|FAIL|checks=7|pass=6|fail=1|blind=0|skip=0`
- **Direct gate detail** (`scripts/gates/cm_readme_badges_match_computed.sh`, exit **1**): computed `gates-228/228`, `mutation_tests-236`; README says `gates-227/227`, `mutation_tests-235`.
- **Classification:** **CONSTITUTION defect.** Compounded by §11.4.259 self-contradiction: the `Readiness` badge reads `ready-green` while a gate in its own sweep is FAILing.

#### I4 — `CM-FULL-SUITE-MANIFEST-COMPLETE` fails on the constitution's own committed tree

- **What:** 7 manifest problems in the tree at `8c65c8c5`: six census files with no manifest row, plus a stale guide block.
- **Surfaced by:** the post-update hook during command 8.
- **Output (verbatim):**
```
CM-FULL-SUITE-MANIFEST-COMPLETE: FAIL — census file without manifest row: scripts/gates/cm_covenant_114_304_propagation_mutation_test.sh
CM-FULL-SUITE-MANIFEST-COMPLETE: FAIL — census file without manifest row: scripts/gates/cm_pi_required_extensions_present_mutation_test.sh
CM-FULL-SUITE-MANIFEST-COMPLETE: FAIL — census file without manifest row: scripts/gates/cm_readme_badges_match_computed_mutation_test.sh
CM-FULL-SUITE-MANIFEST-COMPLETE: FAIL — census file without manifest row: scripts/gates/cm_unchecked_throwing_call_ratchet_mutation_test.sh
CM-FULL-SUITE-MANIFEST-COMPLETE: FAIL — census file without manifest row: tests/extensions/test_pi_required_packages.sh
CM-FULL-SUITE-MANIFEST-COMPLETE: FAIL — census file without manifest row: tests/extensions/test_pi_required_packages_mutation.sh
CM-FULL-SUITE-MANIFEST-COMPLETE: FAIL — docs/guides/full_suite_runner_guide.md: census block is stale (run --sync-guide)
CM-FULL-SUITE-MANIFEST-COMPLETE: FAIL — … (HEAD 8c65c8c5a879): 7 manifest problem(s) in the committed tree.
```
- **Control needle:** the gate printed `control needle seen (missing row, stale row, unaccepted excluded set, stale guide block, duplicated row)` — so the FAIL is a real observation, not a blind instrument.
- **Classification:** **CONSTITUTION defect.** §11.4.227(A) self-custody: a gate shipped in a state that fails its own repository, which is exactly the gate-debt the anchor exists to refuse.

#### I5 — **The constitution ships `package main` Go files that break every Go consumer's build** (highest severity)

- **What:** four tracked `.go` files under `docs/qa/proxy_eval_2026_12_05/` — `package main`, **no build tags**, importing a third-party CGO driver and using `//go:embed schema_embed.sql` (the file is absent from three of the four directories). The constitution has **no root `go.mod`**, so there is no module boundary and a consuming Go module's `./...` descends into them.

```
$ git ls-tree -r --name-only HEAD | grep '^docs/qa/.*\.go$'
docs/qa/proxy_eval_2026_12_05/inputs/P6_source_read_db.go
docs/qa/proxy_eval_2026_12_05/outputs/llmslim_default/P6_source_read_db.go
docs/qa/proxy_eval_2026_12_05/outputs/llmslim_mcp_optin/P6_source_read_db.go
docs/qa/proxy_eval_2026_12_05/outputs/tokan/P6_source_read_db.go
```

- **Commands / output:**
  - `bash scripts/ci-local.sh` → **exit 1**, `go build FAIL`, `go vet FAIL`, `go test FAIL`
```
=== go build ===
submodules/constitution/docs/qa/proxy_eval_2026_12_05/inputs/P6_source_read_db.go:19:2: no required module provides package github.com/mattn/go-sqlite3; to add it:
	go get github.com/mattn/go-sqlite3
submodules/constitution/docs/qa/proxy_eval_2026_12_05/inputs/P6_source_read_db.go:25:12: pattern schema_embed.sql: no matching files found
… (4 directories, same two errors)
--- go build: FAIL (0s)
```
  - `go test` → `FAIL llm-catalog/submodules/constitution/docs/qa/proxy_eval_2026_12_05/{inputs,outputs/*} [setup failed]` (4 packages)
  - `go list ./...` → **exit 1**, **0 packages listed** — enumeration itself fails, so every downstream Go tool (lint, coverage, test runners) is broken too, not just compilation.
- **Control needles (§11.4.201(7)(b)):** the instrument and llm_catalog's own code are healthy —
  - `go list ./pkg/...` → **exit 0**, lists 3 packages (`llm-catalog/pkg/plugin`, `…/provider`, `…/sdk`)
  - `go build ./pkg/... ./cmd/...` → **exit 0**
  - ⇒ the failure is caused **solely** by the constitution's files, not by the consumer and not by a broken instrument.
- **Not fixed in newer work:** the 4 files are present at `52248269`, at `8c65c8c5` **and** at local `main` `fce6556f` — 3 of 3 snapshots.
- **Classification:** **CONSTITUTION defect, blocking.** Generic across every Go consumer. Needs a build tag (`//go:build ignore`), a non-`.go` extension, or a `go.mod` at the fixture root. No constitution gate guards against shipping consumer-breaking `.go` fixtures (`grep` over `scripts/gates/*.sh` for such a rule finds nothing).

#### I6 — `CM-AGENT-EXTENSION-SURFACE-COMPLETE` fails a consumer because of a *different* checkout on the host

- **What:** the gate resolves the host-installed pi extension and compares its bytes with the **consumer's** submodule copy. On this host the extension resolves to the constitution's own dev checkout, so the consumer is failed for another tree's content.
- **Surfaced by:** the post-update hook during command 8.
- **Output (verbatim):**
```
PASS A1 all 4 entries of /home/milosvasic/.pi/agent/extensions are declared (managed or external)
FAIL A2	pi-jev-gate.ts resolves to '/home/milosvasic/Projects/constitution/plugins/pi-jev-gate/pi-jev-gate.ts' whose CONTENT differs from the canonical source '/mnt/DATA1TB/projects/llm_catalog/submodules/constitution/plugins/pi-jev-gate/pi-jev-gate.ts' (hijacked, stale or a different extension)
VERDICT:FAIL (1 invariant violation(s))
```
- **Classification:** **CONSTITUTION defect.** A host-global extension can point at exactly one checkout, so byte-equality against *every* consumer's submodule is unsatisfiable on a multi-project host; and a consumer must not fail because of an unrelated project's working-tree state. The message's own hypothesis ("hijacked") is wrong here: the differing content is simply newer unpushed constitution work (I7).

#### I7 — The constitution's local `main` is unpublished (41 commits ahead of every upstream) and moved three times during the audit

- **What:** the constitution tags its own release/landing on commits no consumer can fetch. During this single audit local `main` advanced `44d49e65` → `06fba752` → `fce6556f`.
- **Commands / output:**
```
$ git rev-list --count codeberg/main..HEAD
41
$ git merge-base --is-ancestor HEAD codeberg/main && echo ON || echo NOT-ON-UPSTREAM
NOT-ON-UPSTREAM
$ git log --oneline -1
fce6556f fix(lint): clear all 29 ruff findings in the suite runner, behaviour proven unchanged
```
- **Classification:** **CONSTITUTION defect.** §11.4.299 (merged is not delivered until pushed) / §11.4.288 landing parity. It is also the root enabler of I6 and it makes "bump to current HEAD" impossible for any consumer.

### llm_catalog-side (3)

#### I8 — Gitlink drift: a bump was staged and never committed

- **What:** `HEAD` recorded `2c0b3ad1` while the index and checkout were at `52248269` (561 vs 94 commits behind the published tip). The repo's recorded pin and its running pin disagreed by 467 commits.
- **Command / output:** `git ls-tree HEAD submodules/constitution` → `2c0b3ad1…`; `git ls-files -s submodules/constitution` → `52248269…`; `git diff --cached` shows the two.
- **Classification:** **llm_catalog defect.** *Resolved by this task* — the new pin is committed (`61d88756`) and pushed to all 6 upstreams.

#### I9 — `helix-deps.yaml` and `QWEN.md` are staged but never committed

- **What:** a fresh clone of llm_catalog has **no** dependency manifest, yet the manifest gates PASS locally because they read the working tree/index.
- **Command / output:** `git cat-file -e HEAD:helix-deps.yaml` → not in HEAD; `git ls-files --stage helix-deps.yaml` → `100644 da9864fc…`; gates 14 and 15 both **exit 0 / PASS**.
- **Classification:** **llm_catalog defect** (the staged-not-committed state is the consumer's). Worth noting for the constitution too: `cm_helix_deps_manifest_present.sh` does not distinguish a **tracked** manifest from a merely **staged/untracked** one, while §11.4.31(F) requires *tracked*. Left uncommitted deliberately (§11.4.293 — out of my task's scope).

#### I10 — No sanctioned commit wrapper in llm_catalog

- **What:** neither `scripts/commit_all.sh` nor any equivalent exists (`ls scripts/` → `ci-local.sh`, `release.sh`, `verify-logo.py`; a `find -name 'commit_all*'` finds nothing in either the consumer or the constitution). AGENTS.md rule 5 requires commits to go through the project's wrapper, so there was no compliant path; I committed directly with a pathspec scoped to the gitlink only.
- **Classification:** **llm_catalog defect** (missing wrapper). The constitution no longer ships one either — noted, not separately filed.

---

## 5. Blocked / not run (never reported as PASS)

| Item | Status | Reason |
|---|---|---|
| `scripts/ci-local.sh --phase1` | **SKIP (by design)** | Needs a live SMB share and real credentials; the script itself reports `SKIP: … this SKIP is not a pass — nothing was tested` |
| `CM-WAIVER-ROSTERED-EXPIRY-TRACKED` | **SKIP (rc=4)** | No waiver-register binding on this host; gate correctly refuses to call it a pass |
| `CM-AF-FIREBASE-REVIEW-CADENCE` | **SKIP (rc=4)** | `firebase_review_not_bound`; gate's own selftest passed (34 assertions, 0 failures) |
| The constitution's full `run_full_suite.sh` | **NOT RUN** | Out of scope for a single-consumer integration pass; would be the next widening of the loop |
| `gitflic` remote reachability | **UNCONFIRMED** | Probe emitted only a post-quantum key-exchange warning and no ref line; not counted as either pass or fail |
| Pin to the true constitution `main` HEAD | **BLOCKED** | Impossible while it is unpublished (I7); pinning to it would create an unfetchable gitlink that `update_constitution.sh:559` itself refuses |

### Incidental observation, explicitly **not** filed as a finding

`pi-lens` (a Pi harness linter, **not** a constitution gate) reported lint findings in `submodules/constitution/scripts/full_suite/run_full_suite.py`. I **never edited that file**; it changed under me, and constitution commit `06fba752` ("restore the known-known good suite runner; record its 29 lint findings as tracked debt") already records this as known debt. Excluded from the issue list because it was neither produced nor caused by this live test.

---

## 6. What this test proves about the acceptance loop

The loop **found things** — that is the point of running a real consumer rather than a synthetic one:

1. The constitution's **consumer plumbing** (pin, hooks, setup check, dependency manifests, upstream push with read-back) is solid: everything in that column passed at both pins and the bump landed cleanly on 6 upstreams.
2. The constitution's **gates do not yet pass on the constitution itself**. Three of the seven constitution-side issues (I3, I4, I6) are a gate failing its own tree or another tree's state; one (I2) fails a perfect state; one (I1) cannot detect the state it is named for.
3. The single highest-value fix is **I5**: four stray `.go` fixtures silently break the build/test/list path of every Go project that consumes the constitution. It is trivially fixable (a build tag) and completely invisible from inside the constitution's own repository, because the constitution is not a Go module and never sees the breakage.

Because I5 is unfixed at three snapshots, and because I1/I2 leave no trustworthy way for a consumer to learn it is stale, the next iteration of this loop should **re-run P7 after I5 is fixed** and expect the `go build`/`go vet`/`go test` stages to flip to PASS.

---

## 7. Recommendations (report only — nothing here was fixed)

| Issue | Recommended owner action |
|---|---|
| I5 | Add `//go:build ignore` to the 4 fixture files (or rename them `.go.txt`, or add a `go.mod` at the fixture root). Add a gate that refuses a tracked `*.go` outside an intentional module. |
| I1 | Make upstream `main` the default target (tag as opt-in via `--release-tag`), or make `--check` report both the tag delta and the upstream delta. |
| I2 | Stop counting the constitution's own uninitialised nested submodules as blocking for a consumer; they are the constitution's inventory, not the consumer's. |
| I3 | `bash scripts/testing/update_readme_badges.sh`, then regenerate the README twins in the same commit (the gate prints this repair), and land it. |
| I4 | `bash scripts/run_full_suite.sh --generate-manifest --write && bash scripts/run_full_suite.sh --sync-guide`, review, commit. |
| I6 | Compare the host extension against the checkout it actually resolves from, or record it as `external` rather than failing the consumer. |
| I7 | Push constitution `main` to every upstream (§11.4.299). Until then no consumer can pin to it. |
| I8/I9/I10 | Commit the staged `helix-deps.yaml` + `QWEN.md`; add a sanctioned commit wrapper. |

---

## 8. Provenance

- llm_catalog bump commit: `61d88756d34ce9d6418e10bdc68866f356e3432b` (only `submodules/constitution`), pushed to 6 upstreams, all read back `CURRENT`.
- llm_catalog pre-existing staged files `QWEN.md`, `helix-deps.yaml` left untouched and uncommitted on purpose.
- No constitution defect was fixed; the constitution working tree was not written to by this task. (During the audit, three files — `docs/custody.db`, `scripts/custody/record_custody_pairs.sh`, `scripts/full_suite/run_full_suite.py` — were modified by a **concurrent** writer, not by this task, and local `main` advanced three times; see I7.)
- Concrete claims cite a command and its captured output; anything that could not be established is marked **UNCONFIRMED** or **BLOCKED** in §5 rather than assumed.
