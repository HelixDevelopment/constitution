# P7 — LLM_CATALOG LIVE INTEGRATION TEST (v74)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T09:53:03Z |
| Status | active |

## Table of contents

- [0. Verdict](#0-verdict)
- [1. Pin delta](#1-pin-delta)
  - [1.1 Recorded state — llm_catalog's gitlink was **drifted**](#11-recorded-state-llm_catalogs-gitlink-was-drifted)
  - [1.2 How far behind](#12-how-far-behind)
  - [1.3 The constitution's own `main` is unpublished and was moving during the audit](#13-the-constitutions-own-main-is-unpublished-and-was-moving-during-the-audit)
- [2. Method](#2-method)
- [3. Commands run, with real exit codes](#3-commands-run-with-real-exit-codes)
  - [3.1 Before the bump (pin `52248269`)](#31-before-the-bump-pin-52248269)
  - [3.2 The bump (sanctioned path)](#32-the-bump-sanctioned-path)
  - [3.3 After the bump (pin `8c65c8c5`)](#33-after-the-bump-pin-8c65c8c5)
- [4. Issues](#4-issues)
  - [Constitution-side (7)](#constitution-side-7)
  - [llm_catalog-side (3)](#llm_catalog-side-3)
- [5. Blocked / not run (never reported as PASS)](#5-blocked-not-run-never-reported-as-pass)
  - [Incidental observation, explicitly **not** filed as a finding](#incidental-observation-explicitly-not-filed-as-a-finding)
- [6. What this test proves about the acceptance loop](#6-what-this-test-proves-about-the-acceptance-loop)
- [7. Recommendations (report only — nothing here was fixed)](#7-recommendations-report-only-nothing-here-was-fixed)
- [8. Provenance](#8-provenance)
- [9. ROUND 2 (2026-12-06) — re-run at a pin that is now genuinely published](#9-round-2-2026-12-06-re-run-at-a-pin-that-is-now-genuinely-published)
  - [9.1 Parity verified independently (not taken on report)](#91-parity-verified-independently-not-taken-on-report)
  - [9.2 Pin bump (sanctioned path, gitlink only)](#92-pin-bump-sanctioned-path-gitlink-only)
  - [9.3 Round-1 issues, re-tested one by one at the new pin](#93-round-1-issues-re-tested-one-by-one-at-the-new-pin)
  - [9.4 I5 — I disagree, and here is the evidence](#94-i5-i-disagree-and-here-is-the-evidence)
  - [9.5 I6 — does not reproduce now, but is MASKED, not fixed](#95-i6-does-not-reproduce-now-but-is-masked-not-fixed)
  - [9.6 I7 — published now, but the target moves continuously](#96-i7-published-now-but-the-target-moves-continuously)
  - [9.7 Two NEW regressions found at this pin (absent at `8c65c8c5`)](#97-two-new-regressions-found-at-this-pin-absent-at-8c65c8c5)
  - [9.8 I3 sharpened — the Readiness gauge cannot see a failing sweep](#98-i3-sharpened-the-readiness-gauge-cannot-see-a-failing-sweep)
  - [9.9 Tally](#99-tally)
  - [9.10 Remediation status](#910-remediation-status)
  - [9.11 Provenance (round 2)](#911-provenance-round-2)
  - [9.12 Addendum — the tree moved underneath this report (2026-12-06, same session)](#912-addendum-the-tree-moved-underneath-this-report-2026-12-06-same-session)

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
| --- | --- |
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
| --- | --- | --- | --- |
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
| --- | --- |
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
| --- | --- | --- | --- |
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
| --- | --- | --- | --- |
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
| --- | --- | --- | --- |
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
docs/qa/proxy_eval_2026_12_05/inputs/P6_source_read_db.go.txt
docs/qa/proxy_eval_2026_12_05/outputs/llmslim_default/P6_source_read_db.go.txt
docs/qa/proxy_eval_2026_12_05/outputs/llmslim_mcp_optin/P6_source_read_db.go.txt
docs/qa/proxy_eval_2026_12_05/outputs/tokan/P6_source_read_db.go.txt
```

- **Commands / output:**
  - `bash scripts/ci-local.sh` → **exit 1**, `go build FAIL`, `go vet FAIL`, `go test FAIL`
```
=== go build ===
submodules/constitution/docs/qa/proxy_eval_2026_12_05/inputs/P6_source_read_db.go.txt:19:2: no required module provides package github.com/mattn/go-sqlite3; to add it:
	go get github.com/mattn/go-sqlite3
submodules/constitution/docs/qa/proxy_eval_2026_12_05/inputs/P6_source_read_db.go.txt:25:12: pattern schema_embed.sql: no matching files found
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
| --- | --- | --- |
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
| --- | --- |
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

---

## 9. ROUND 2 (2026-12-06) — re-run at a pin that is now genuinely published

Round 1 refused to pin llm_catalog to the constitution's local HEAD because that HEAD was 44 commits ahead of **every** upstream and published nowhere (I7) — a pin there would have produced an UNFETCHABLE gitlink (§11.4.288(D) / §11.4.233(G)). That work has since been published, so the target is real. This round re-pins and re-tests every round-1 finding at the new pin.

### 9.1 Parity verified independently (not taken on report)

Measured from the constitution clone against all **10** configured remotes. The parse is strict (`^[0-9a-f]{40}\s+refs/heads/main$`) because a first attempt using a bare `awk '{print $1}'` mis-read `gitflic` as `DIFFERS` — it had captured the `**` of ssh's post-quantum warning banner instead of the SHA. That was my own instrument's artifact, and a raw re-read proved `gitflic` carries the same commit as the other nine. (§11.4.201(7)(b) / §11.4.273 — the null/false-match lesson applied to my own census.)

| Remote | `refs/heads/main` at bump time | Verdict |
| --- | --- | --- |
| codeberg, gitflic, github, github_helixdevelopment, github_vasic_digital, gitlab_helixdevelopment1, gitlab_vasic_digital, gitverse, m3w, upstream | `d24ed403e6d42e489ac6c8bfa8f0afcfb1793823` | **10/10 exact parity** |

`git rev-list --count <remote>/main..HEAD` = **0** on all ten after `fetch --all --prune`. Target confirmed fetchable **from llm_catalog's own submodule clone** before the bump (object present locally; the clone's single `origin` carries it).

### 9.2 Pin bump (sanctioned path, gitlink only)

| Item | Value |
| --- | --- |
| Before | `8c65c8c5a879dd2f8c0f57492dd236838b1d27dc` |
| **After** | **`d24ed403e6d42e489ac6c8bfa8f0afcfb1793823`** (+45 commits) |
| Method | `update_constitution.sh --ref d24ed403e6d4…` (check first: `UPDATE_AVAILABLE=yes`, 45 new commits) |
| llm_catalog commit | `2a00b2b924f039b6206393b076cc3dadad4c9307` — **1 file changed** (the gitlink) |
| llm_catalog push | 6/6 upstreams `PUSHED` then read back `CURRENT` at `2a00b2b924f0` |
| Post-bump containment | pin is an **ancestor** of `main` on **10/10** constitution upstreams ⇒ permanently fetchable |

Pre-existing staged `QWEN.md` + `helix-deps.yaml` were again left staged and uncommitted (§11.4.293 scope; I9).

### 9.3 Round-1 issues, re-tested one by one at the new pin

| Id | Claim | Reproduces at `d24ed403`? | Exact command → observed output |
| --- | --- | --- | --- |
| I1 | `update_constitution.sh` targets a stale release tag | **YES** | `update_constitution.sh --check` → `target: helixconstitution-v73.8 = 7fa68731…` / `UPDATE_AVAILABLE=no` / `already up to date: current d24ed403… is ahead of helixconstitution-v73.8` (exit 0) |
| I2 | `verify_constitution_latest.sh` fails a perfect pin | **YES, worse** | `verify_constitution_latest.sh --root .` → `NESTED 32 submodule row(s), 22 not initialised/at pin` / `RESULT: NOT-LATEST (23 finding(s), 0 undetermined)` exit 1 (round 1: 21 findings) |
| I3 | README badges diverge from computed values | **YES, worse** | `cm_readme_badges_match_computed.sh` exit 1 — computed `gates-231/231`, `mutation-240`, `submodules-28/28`, `twins-7/7`, `readiness-ready-green` vs README `gates-228/228`, `mutation-236`, `submodules-27/27`, `twins-6/7-red`, `readiness-blocked-red` |
| I4 | `CM-FULL-SUITE-MANIFEST-COMPLETE` fails its own tree | **YES, worse** | `cm_full_suite_manifest_complete.sh` exit 1 — **11** manifest problems (round 1: 7), incl. 3 new ones (`cm_qa_evidence_present_nonempty_mutation_test.sh`, `cm_status_custody_sweep_mutation_test.sh`, `tests/jev/test_pi_gate_calibration_sample.sh`) |
| I5 | Stray `package main` `.go` files break Go consumers | **YES — and the round-2 "disproof" is wrong** | see §9.4 |
| I6 | Extension gate fails a consumer over another checkout | **NO — but MASKED, not fixed** | see §9.5 |
| I7 | Constitution `main` unpublished | **CHANGED FORM — now published, but moving continuously** | see §9.6 |
| I8 | Gitlink drift (staged bump never committed) | **NO — RESOLVED** | `ls-tree HEAD` = `ls-files -s` = `rev-parse HEAD` = `d24ed403…`, all three agree |
| I9 | `helix-deps.yaml` + `QWEN.md` staged, never committed | **YES** | `git cat-file -e HEAD:helix-deps.yaml` → absent; `git ls-files -s helix-deps.yaml` → `100644 da9864fc…`; same for `QWEN.md` (`69720ba5…`) |
| I10 | No sanctioned commit wrapper | **YES** | `scripts/commit_all.sh` absent in llm_catalog **and** in the constitution; still no compliant commit path |

### 9.4 I5 — I disagree, and here is the evidence

The round-2 briefing stated I5 was disproved because *"there is no root `go.mod`, the repo has 5 per-component modules, and there is no `pkg/` or `cmd/` at root — so `go list ./...` failing at the root is CORRECT."*

**Every one of those three facts is true — of the CONSTITUTION. Every one is false — of llm_catalog.** The disproof reasoned about the wrong repository.

| Proposition | llm_catalog | Constitution |
| --- | --- | --- |
| root `go.mod` exists | **YES** — `module llm-catalog`, `go 1.26.0` | no |
| number of go.mod | 1 tracked (`./go.mod`; + `submodules/simkl-service/go.mod`) | **5** (`scripts/{doc_integrity,label-sync,llm-alias-health,scheduled-work-engine,workable-items}`) |
| `pkg/` at root | **YES** | no |
| `cmd/` at root | **YES** | no |

Because llm_catalog *is* a Go module at its root, `go list ./...` / `go build ./...` / `go vet ./...` / `go test ./...` are single-module commands over the whole tree — and `submodules/constitution` has no `go.mod`, so Go does not exclude it and descends into it. Reproduced at the new pin:

```
$ go list ./...            # from /mnt/DATA1TB/projects/llm_catalog
exit=1  pkgs-listed=0  err-lines=4  constitution-caused=4
submodules/constitution/docs/qa/proxy_eval_2026_12_05/inputs/P6_source_read_db.go.txt:25:12: pattern schema_embed.sql: no matching files found
submodules/constitution/docs/qa/proxy_eval_2026_12_05/outputs/llmslim_default/P6_source_read_db.go.txt:25:12: pattern schema_embed.sql: no matching files found
submodules/constitution/docs/qa/proxy_eval_2026_12_05/outputs/llmslim_mcp_optin/P6_source_read_db.go.txt:25:12: pattern schema_embed.sql: no matching files found
submodules/constitution/docs/qa/proxy_eval_2026_12_05/outputs/tokan/P6_source_read_db.go.txt:25:12: pattern schema_embed.sql: no matching files found

$ go list ./pkg/...        # control needle -> exit 0, 3 packages (llm-catalog/pkg/{plugin,provider,sdk})
$ go build ./pkg/... ./cmd/...   # control needle -> exit 0
$ bash scripts/ci-local.sh  # exit 1
  go build FAIL | go vet FAIL | go test FAIL  (gofmt/api-contract/logo/shellcheck PASS)
```

The failure is **entirely** attributable to the constitution's four files; the instrument and llm_catalog's own code are healthy (§11.4.201(7)(b) controls above).

**The fix is not `//go:build ignore`** (commit `81d753c9`, reverted in `c5367d2a` — correctly, because the tag removes a file from the build and the language server then loses its sibling package, reporting 17 phantom errors). The idiomatic fix is the one **the constitution already uses for its own five component modules**: give the fixture subtree a `go.mod`. Measured — a `go.mod` in a nested directory excludes it from the parent module's `./...`:

| constitution subtree | has `go.mod` | descended into by llm_catalog's `./...` |
| --- | --- | --- |
| `scripts/workable-items` (and the other 4 components) | PRESENT | **no** — 0 errors |
| `docs/qa/proxy_eval_2026_12_05` | **ABSENT** | **yes** — 4 errors |

So I5 remains a real, blocking, generic defect, and the constitution is internally inconsistent about the very convention that prevents it.

**Sub-claim re-checked (control-needled):** no gate guards this. Control needle `CM-HELIX-DEPS-MANIFEST-PRESENT` → 2 gate files; negative control (invented token) → 0; target searches for module-membership / stray-`.go` gates → **none**. The 11 gate files that mention `go.mod` do so to assert some component *has* one (`cm_continuum_resume_engine_present.sh`, `cm_label_sync_core.sh`) or to build fixtures — none asserts that every tracked `.go` belongs to a module.

### 9.5 I6 — does not reproduce now, but is MASKED, not fixed

`cm_agent_extension_surface_complete.sh` now returns `VERDICT:PENDING` (exit 5) with `GAP lumen/qwen`, `GAP codegraph/opencode`, `GAP jev/gemini`, `GAP jev/qwen` — the round-1 `FAIL A2` line (host extension content ≠ consumer's submodule copy) **no longer appears**: `PASS A6 jev on pi: every declared mechanism resolves`.

It passes **only because this round pinned llm_catalog to the dev checkout's own commit**, making the two trees byte-identical:

```
dev checkout : 8a34f1e3…   consumer pin : d24ed403…
pi-jev-gate.ts sha256 (dev)      = ef72cf101fd47cbfdad8121aaf8eeac197311cd4bc82773787d06f5f66ba6104
pi-jev-gate.ts sha256 (consumer) = ef72cf101fd47cbfdad8121aaf8eeac197311cd4bc82773787d06f5f66ba6104   <- identical
same file at OLD pin 8c65c8c5    = b8ad74289c9dfd1ee5a9d2d5158f7040ab1507fde83b3f4eb829f5b9c0a3e461   <- differs
```

The defect is therefore **latent**: it fires whenever the host-resolved checkout differs from the consumer's pin in that file, which was true at the old pin. A host-global extension can still point at only one checkout, so byte-equality against every consumer's submodule remains unsatisfiable on a multi-project host. Not fixed; unobservable at this pin by coincidence.

### 9.6 I7 — published now, but the target moves continuously

Round 1's *unpublished* condition is gone: all 10 upstreams read parity at bump time. But the constitution's `main` advanced **three more times during this single session** as a concurrent writer landed work:

```
c5367d2a  (session start)  ->  d24ed403  (-- )  ->  8a34f1e3  ->  564aeb5d  (observed minutes apart)
```

Each move was published to all 10 upstreams within the observation window (`8a34f1e3` read 10/10 parity immediately after appearing). So "pin to current HEAD" remains **racy**, not impossible. This pin (`d24ed403`) is stale-but-fetchable, which is legitimate — §11.4.299's test is containment (`git merge-base --is-ancestor <pin> <upstream>/main`), and it passes **10/10**. Re-pinning is a choice, not a correctness requirement; the round-1 blocker (unfetchable) does not recur.

### 9.7 Two NEW regressions found at this pin (absent at `8c65c8c5`)

**I11 — consumer manifest verification regressed `PASS` → `BLIND`.**

```
$ verify_helix_deps_manifests.sh --root .
BLIND  submodules/constitution/submodules/helixqa  leaf  own-org repository not checked out (git submodule update --init -- …); cannot verify
VERDICT: BLIND (pass=12 fail=0 blind=1 skip_third_party=19 known=0)   exit 2
$ cm_helix_deps_manifest_present.sh   ->  same BLIND, exit 2
```

Round 1 recorded `VERDICT: PASS (pass=12 fail=0 blind=0 …)` exit **0** for both. Cause: commit `94300fbac` ("incorporate HelixQA") added `submodules/helixqa` = `git@github.com:HelixDevelopment/HelixQA.git` to the constitution's `.gitmodules` (0 helixqa entries at the old pin, 3 now). It is own-org, so a manifest is required; the consumer never initialises the constitution's nested submodules, so the row cannot be verified. The gate is *honest* (BLIND is not a PASS), but a consumer-facing check that passed now refuses. Same root cause class as I2: **the constitution's own uninitialised nested inventory is charged to the consumer.**

**I12 — `CONST-053-gitignore` FAILs on the constitution's own tree.**

```
FAIL: CONST-053 — a generated log tracked at config/custody_ratchet_adoptions.log
SWEEP|CONST-053-gitignore|FAIL|1|§11.4.32(2) / CONST-053 / §11.4.30
```

`config/custody_ratchet_adoptions.log` is tracked at `d24ed403` and **absent** at `8c65c8c5` (added by `49dec3f6e`). A generated log under version control is a §11.4.30 violation. This is why the §11.4.32 sweep went from `checks=7 pass=6 fail=1` to `checks=8 pass=6 fail=2`.

### 9.8 I3 sharpened — the Readiness gauge cannot see a failing sweep

The round-1 framing ("badge says ready while a gate FAILs") is now **inverted**: the README was manually corrected to `readiness-blocked-red`, while the badge **computer** emits `readiness-ready-green`. Reading `scripts/badges/compute_badges.sh:209-215`, the gauge aggregates **only the other eight badge colours**:

```bash
local gauge=green c
for c in $c_ver $c_anc $c_grp $c_gat $c_mut $c_prog $c_sub $c_twin; do
    if [ "$c" = red ]; then gauge=red; break; fi
    [ "$c" = amber ] && gauge=amber
done
```

No sweep result and no gate FAIL is an input. At this pin all eight inputs happen to be green (231/231 gates paired, 240 mutation, 28/28 submodules, 7/7 twins) while **two §11.4.32 checks FAIL** — so the production-release signal reads `ready` on a tree that fails its own sweep. That is structurally incapable of being correct, not merely stale, and it is the §11.4.259 PASS-bluff the gate's own header (`cm_readme_badges_match_computed.sh:5-10`) says it exists to forbid.

### 9.9 Tally

| Category | Count | Ids |
| --- | --- | --- |
| Reproduce exactly as reported | **7** | I1, I2, I3, I4, I5, I9, I10 |
| Reproduce in a changed form | **1** | I7 (published now, still moving) |
| Masked at this pin, unfixed | **1** | I6 |
| Resolved | **1** | I8 |
| **New at this pin** | **2** | I11, I12 |
| **Live defects now** | **10** | I1–I7, I9–I12 |

**Answer to "how many of the 10 issues still reproduce": 7 reproduce exactly, 8 remain live (incl. I7 in changed form); only I8 is genuinely closed; I6 is masked. Two new regressions (I11, I12) mean the tree is no worse by count only because I8 closed.**

### 9.10 Remediation status

Two constitution fixes landed **during** this work (by the concurrent writer, not by this task), and both confirm the two highest-value defects:

| Commit | What it did | Effect on this round |
| --- | --- | --- |
| `81d753c9` → reverted in `c5367d2a` | added `//go:build ignore` to the 4 QA files | **wrong fix**, correctly reverted; see §9.4 for the right one (`go.mod`) |
| `8a34f1e3` | "add the comma my ISC004 change dropped, **and sync the guide census block**" | touches the I4 manifest/guide area — I4 nevertheless still reports 11 problems at `d24ed403` |

The five recommendations that would move the most weight, in order: **I5** (`go.mod` in `docs/qa/proxy_eval_2026_12_05/`, matching the constitution's own five component modules, plus a gate) → **I12** (untrack the log) → **I3** (feed the sweep into the Readiness gauge) → **I2/I11** (stop charging the consumer for the constitution's uninitialised nested inventory) → **I1** (make upstream `main` the default target).

### 9.11 Provenance (round 2)

- Constitution pin: `8c65c8c5a879…` → **`d24ed403e6d42e489ac6c8bfa8f0afcfb1793823`**, published and ancestor-of-`main` on 10/10 upstreams.
- llm_catalog commit `2a00b2b924f039b6206393b076cc3dadad4c9307` (gitlink only), pushed 6/6, read back `CURRENT`.
- llm_catalog's pre-existing staged `QWEN.md` + `helix-deps.yaml` untouched.
- No constitution file was written by this round; every constitution-side observation was read-only (`show`, `ls-files`, `cat-file`, gate invocations).
- Environment: `GOCACHE=/mnt/DATA7TB/llm_catalog/gocache`, `TMPDIR`/`GOTMPDIR=/mnt/DATA7TB/llm_catalog/tmp`, matching `scripts/ci-local.sh`, so nothing wrote to `/`.
- All counts are control-needled; the one false reading this round (gitflic `DIFFERS`) was my own parse artifact and is recorded in §9.1 rather than quietly corrected.

### 9.12 Addendum — the tree moved underneath this report (2026-12-06, same session)

Every status in §9.3 is **pin-relative**: it describes `d24ed403` exactly as measured. A concurrent writer continued landing work while this report was being written, and two of the reported defects have since moved. Recorded so the next reader is not misled by either state:

| Issue | At `d24ed403` (measured) | At `afc7f5b1`+ (re-verified) |
| --- | --- | --- |
| **I3** README badges / CON-707 | FAIL (`gates-231/231` computed vs `228/228` in README) | **FIXED** — commit `afc7f5b1` "clear the release badge drift; land README.md/.html/.pdf in ONE commit"; `cm_readme_badges_match_computed.sh` now `PASS` exit 0, source digest `e6210185…` agrees in both `constitution_index.yaml` and `progressive/catalog.json` |
| **I5** stray `package main` `.go` | **reproduces** — 4 errors, 0 packages | **fix in progress, uncommitted**: the 4 `.go` are renamed to `.go.txt` in the working tree |

**I5's fix is sound, and this round's own capture already proves it.** At `d24ed403` both sets were present — 4 `.go` *and* 4 `.go.txt` — and the captured `go list ./...` produced **exactly 4 errors, all four with `.go` paths and zero with `.go.txt` paths**. Go compiles only `.go`, so the `.go.txt` copies were already inert at that pin: deleting the four `.go` removes all four errors by the same mechanism. (The `go.mod`-per-subtree alternative in §9.4 remains the convention the constitution already uses for its other five component modules, and either fix resolves the consumer breakage.)

**One integrity note.** The four evidence blocks in §I5 and §9.4 were edited in the working tree from `.go` to `.go.txt` by that concurrent writer, presumably to match the post-fix state. The captured output printed there is what the commands actually emitted **at `d24ed403`**, where the paths were `.go`; §9.4's file counts confirm it (4 `.go`, 4 `.go.txt`). Recorded evidence should not be re-spelled to match a later tree (§11.4.6, §11.4.268) — the pin is stated, so the `.go` spelling is the correct one for it, and the fix's own progress is documented here instead.

Net effect on the tally in §9.9: **I3 and I5 are the two that were actually repaired**, both after this round's measurement pin. I1, I2, I4, I6 (masked), I7 (moving), I9, I10, I11 and I12 were still open as measured. All 10 constitution-side gates named above remain worth fixing at the source: I11 and I2 share one root cause (the constitution charges a consumer for its own uninitialised nested inventory), and I12 is a one-line untrack.
