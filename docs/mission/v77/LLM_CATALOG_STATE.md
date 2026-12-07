# LLM Catalog — consumer state for the v77 LIVE-testing loop (Phase 1 discovery)

**Revision:** 1
**Last modified:** 2026-12-07T12:46:06Z

| Field | Value |
| --- | --- |
| Status | active |
| Phase | v77 Phase 1 — discovery (read-only) |
| Subject repository | `/mnt/DATA1TB/projects/llm_catalog` (Go 1.26, module `llm-catalog`) |
| Constitution checkout of record | `/home/milosvasic/Projects/constitution` @ `59b50c77` |
| Constitution pin under test | index/worktree `6880453a`, committed gitlink `d24ed403` |
| Wrote to the subject repository | **no** — every command below was a read or a gate invocation; the only file this pass created is this document |

All timestamps UTC. Every count below was produced by the command named beside it, and every
gate exit code was read from the gate itself, never from the last stage of a pipeline
(§11.4.273 — a first pass that read `gate | tail` reported `EXIT=0` for a gate whose real
exit was `2`; the corrected reading is what appears here).

---

## 0. Headline

| Question | Answer |
| --- | --- |
| Does `llm_catalog` exist on this host? | **Yes** — `/mnt/DATA1TB/projects/llm_catalog`, not under `~/Projects` |
| Does it consume the constitution as a submodule? | **Yes** — `submodules/constitution`, wired, hooks installed, gates runnable |
| Is it usable as the live validation consumer right now? | **Yes, with one blocking staleness defect (I1)** — its own CI is green |
| Can an exhaustive LIVE cycle run? | **Partly** — the consumer's LIVE suite (`test_phase1.sh`) is runnable today; the constitution's own full suite is **not** runnable from inside the consumer until 23 nested submodules are initialised |

---

## 1. The repository, the submodule, and the pin

### 1.1 Path and shape

Found by searching `~/Projects/*` for a constitution submodule reference (no match) and then
following the pointer recorded by the v74 mission
(`docs/mission/v74/P7_llm_catalog_integration_plan.md`, "Subject repository"), which names
`/mnt/DATA1TB/projects/llm_catalog`.

```bash
$ git -C /mnt/DATA1TB/projects/llm_catalog ls-files | wc -l          -> 227
$ ... ls-files '*.go' | wc -l                                        -> 111
$ ... ls-files '*_test.go' | wc -l                                   -> 59
$ go test -list '.*' ./... | grep -c '^Test'                         -> 588
$ git -C ... log --oneline -1                                        -> 51b57b2 chore(constitution): track QWEN.md and helix-deps.yaml …
```text

Single Go module at the root (`module llm-catalog`, `go 1.26.0`), so `go build|vet|test ./...`
are whole-tree commands — which is why a stray non-module `.go` file anywhere under the tree
(including inside the constitution submodule) used to break it (v74 I5, now fixed — §4.2).

### 1.2 The submodule

```bash
$ cat .gitmodules
[submodule "submodules/constitution"] path = submodules/constitution
                                      url  = ssh://git@codeberg.org/HelixDevelopment/constitution.git
[submodule "submodules/simkl-service"]  url = git@github.com:milos85vasic/simkl-service.git
[submodule "submodules/superspec"]      url = git@github.com:WangX0111/superspec.git
```text

The consumer's submodule clone has exactly **one** remote (`origin` → codeberg), so what the
consumer can fetch is codeberg's `main`, not this checkout's HEAD.

Integration state measured:

```bash
$ bash submodules/constitution/scripts/setup.sh --check-only                  exit 0
  post_update_hook.sh: OK
  project post-merge: in sync (sha256 589ec102de8f…)
  submodule post-checkout consumer: in sync (sha256 dd8885dbbeed…)
$ git config --local --get constitution.autopropagate                          true
$ ls .git/hooks/                                                               post-merge (28824 B)
```text

### 1.3 The pin, and three different values of it

| Slot | Commit | `git describe` |
| --- | --- | --- |
| committed gitlink (`git ls-tree HEAD`) | `d24ed403e6d42e489ac6c8bfa8f0afcfb1793823` | `helixconstitution-v73.8-417-gd24ed403` |
| index + worktree (`git ls-files -s`, `git -C submodules/constitution rev-parse HEAD`) | `6880453a6b19398bf87fa25dd3ba67c89e2f2307` | `helixconstitution-v73.8-440-g6880453a` |
| recorded by `setup.sh` (`.git/constitution-applied-ref`) | `52248269f22dced252c1168f282201f6fec7ce93` | `…-v73.8-278-g52248269f` |

So the repository's **recorded** pin, its **running** pin, and the pin its hooks were last
**installed against** are three different commits. `M submodules/constitution` in
`git status` is that drift: a bump was staged and never committed (the same defect class as
v74 I8, which had been closed and has now recurred one pin later).

### 1.4 Is that pin current? — no, and the gap is honest to state three ways

Measured here against the codeberg/github tip published at the time of writing
(`git ls-remote`, both remotes → `a459d92550d9a6ee6bd00d491d12a48bc6218769`):

| Comparison | Count | Relation |
| --- | --- | --- |
| `rev-list 6880453a..a459d925` (behind the published tip) | **22** | pin is an **ancestor** of upstream `main` → fetchable, never unfetchable |
| `rev-list d24ed403..a459d925` (committed gitlink behind published tip) | **45** | ancestor |
| `rev-list 6880453a..HEAD` (behind this checkout's HEAD `59b50c77`) | **125** | ancestor — a clean fast-forward |
| `rev-list github/main..HEAD` (this checkout ahead of its own upstream) | **103** | **this checkout's `main` is unpublished** |

The last row matters: the v77 work in `/home/milosvasic/Projects/constitution` is **103 commits
ahead of every upstream** and therefore cannot be pinned by any consumer. A consumer can only
reach `a459d925`. Pinning to `59b50c77` would produce an unfetchable gitlink, which
`update_constitution.sh` itself refuses (§11.4.288(D) / §11.4.233(G)).

**Consequence for the loop:** "test llm_catalog against the latest Constitution" can only mean
`a459d925` today. It cannot mean this working checkout.

---

## 2. The update script

There is **no** `scripts/update.sh` in `llm_catalog` (that was a v74 drafting assumption). The
update path lives entirely in the submodule, and the operator's "update script" is one of two
distinct scripts:

### 2.1 `scripts/update_constitution.sh` — the consumer-facing pin bumper

```text
bash submodules/constitution/scripts/update_constitution.sh --check          # plan only
bash submodules/constitution/scripts/update_constitution.sh --ref <sha>      # bump gitlink
```text

It finds the submodule and the project that records it, refuses (exit 3) when the submodule has
local changes, and by default targets a **release tag** — which is the root of defect I1
(§4.1). Measured today:

```bash
$ bash submodules/constitution/scripts/update_constitution.sh --check        exit 0
before: 6880453a6b19398bf87fa25dd3ba67c89e2f2307
target: helixconstitution-v73.8 = 7fa68731e2bf9263973011f8c4a044c8d8c83518
UPDATE_AVAILABLE=no
already up to date: current 6880453a… is ahead of helixconstitution-v73.8
```text

The consumer is told "no update available" while it is **22 commits behind the published tip
and 125 behind this checkout**. This is the single defect that most directly breaks the
live-testing loop, because it is the mechanism by which the loop is supposed to learn it is
stale.

### 2.2 `scripts/update.sh` — the recursive, verify-before-rewrite updater

```text
bash submodules/constitution/scripts/update.sh --root submodules/constitution [--dry-run] [--no-fetch]
                                                  [--only PATH] [--timeout SEC] [--max-depth N] [--no-hook]
                                                  [--restore FILE]
```text

1885+ lines. It refuses a repository with an operation in progress / unmerged files / a held
`index.lock`; fetches every remote and takes the freshest that has the branch; writes a
safety snapshot to `${XDG_STATE_HOME:-~/.local/state}/constitution-update`; rebases own-org
repositories **inside a temporary detached linked worktree** and verifies the result there
(including a `git merge-tree` equality check when the local range holds merge commits) before a
single-process-group publish step does the compare-and-swap `update-ref`; never pushes, forces
or deletes; then runs `post_update_hook.sh` when the constitution HEAD moved (step 7) and
re-asserts agent-extension wiring **unconditionally** (step 8, including the declared Pi
package set, §11.4.304).

Exit codes: `0` updated-or-current (a SKIP does not fail), `1` FAILED, `2` usage, `3` CONFLICT,
`4` lock held, `130` interrupted.

**Note:** `update_constitution.sh` does **not** run `setup.sh`; that is why the
`.git/constitution-applied-ref` stamp is stale. Setup must be re-run after any pin change
(the v74 plan's Phase D), and no script enforces that ordering.

---

## 3. How it exercises the constitution

`llm_catalog` does **not** call the constitution's gates from its own CI. Measured:

```bash
$ grep -rl "submodules/constitution" --include=*.sh --include=Makefile . | grep -v '^./submodules/'
   (no match)
```text

`scripts/ci-local.sh` contains no constitution reference at all. Constitution enforcement in
this project is therefore **advisory** — it happens only when an agent or the operator runs the
gates by hand, or when the installed `post-merge` hook fires after a merge that moves the
gitlink. Three seams exist:

| Seam | Mechanism | Enforcement |
| --- | --- | --- |
| Agent rules | `AGENTS.md`, `CLAUDE.md`, `QWEN.md`, `GEMINI.md` carry the `helix-constitution-inheritance` block (`@submodules/constitution/…` imports) | advisory (prompt-level) |
| Tool hooks | `.claude/settings.json` → `guard-destructive-paths.py` (Bash/Write/Edit/MultiEdit) and `guard-forbidden-commands.sh` (Bash) | **hard** — a PreToolUse block |
| Git hook | `.git/hooks/post-merge` → `post_update_hook.sh` of the checked-out gitlink | **hard** — runs on merge |

The MCP/agent-extension surface is wired by symlink into the hub:
`.claude/skills/{constitution,action-prefix-system,jev-decision-layer,…}`, `.pi/`, `.opencode/`,
`.agents/`, `scripts/release.sh -> ../submodules/constitution/scripts/release/release_all.sh`,
and `.mcp.json` registers the read-only `codegraph` MCP server.

Agent-facing additions still **untracked** in the consumer (so invisible to a fresh clone):
`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `.mcp.json`, `.claude/settings.json`, `.agents/`,
`.opencode/`, `.pi/`, `qa-results/`. Tracked already: `QWEN.md`, `helix-deps.yaml`
(committed in `51b57b2`).

---

## 4. Constitution gates run from the consumer — current results

486 gate scripts exist at the pin (`ls submodules/constitution/scripts/gates/*.sh | wc -l`).

| Gate / check | Command | Result | Change since v74 |
| --- | --- | --- | --- |
| Hook integrity | `setup.sh --check-only` | **PASS** exit 0, both hooks sha256-in-sync | unchanged |
| §11.4.31 manifest cascade | `deps_manifest/verify_helix_deps_manifests.sh --root .` | **BLIND** exit 2 — `VERDICT: BLIND (pass=12 fail=0 blind=2 skip_third_party=19 known=0)` | **worse** (v74 round 2: blind=1) |
| `CM-HELIX-DEPS-MANIFEST-PRESENT` | `gates/cm_helix_deps_manifest_present.sh` | same BLIND | worse |
| Latest-constitution check | `sync/verify_constitution_latest.sh --root .` | **FAIL** exit 1 — `NOT-LATEST (24 finding(s), 0 undetermined)`; `NESTED 33 submodule row(s), 23 not initialised/at pin` | **worse** (v74: 21 → 23 → 24) |
| Pin update check | `update_constitution.sh --check` | **UPDATE_AVAILABLE=no** while 22 behind the published tip | unchanged (I1) |
| README badge drift | `gates/cm_readme_badges_match_computed.sh` | **PASS** exit 0, digest `e6210185…` | **fixed** (v74 I3) |
| Full-suite manifest | `gates/cm_full_suite_manifest_complete.sh` | **PASS** exit 0, `1269 census file(s)` | **fixed** (v74 I4) |
| Full-suite manifest census | `run_full_suite.sh --verify-manifest` | **MANIFEST-OK** exit 0 — `sh/entry=518 sh/member=406 total=1269` | n/a |
| §11.4.32 rules sweep | `verify-all-constitution-rules.sh` | **FAIL** exit 1 — `checks=8 pass=6 fail=2` | **changed** |

The two failing sweep checks, with their own output:

```text
FAIL: CONST-053 — a generated log tracked at config/custody_ratchet_adoptions.log
SWEEP|CONST-053-gitignore|FAIL|1|§11.4.32(2) / CONST-053 / §11.4.30

CUSTODY-FINDING[RATCHET-GROWTH]: CON-411 unguarded and not in the ratchet snapshot
CUSTODY-FINDING[L2-NO-GUARD]:   CON-411 no guard_registry row keyed to this exact id
CUSTODY-FINDING[RATCHET-GROWTH]: CON-313 unguarded and not in the ratchet snapshot
CUSTODY-FINDING[L2-NO-GUARD]:   CON-313 no guard_registry row keyed to this exact id
CUSTODY: done=67 complete=4 incomplete=63 ratchet=61 new=2
VERDICT: FAIL                                     # CON-STATUS-CUSTODY-SWEEP
```text

The §11.4.32 sweep's verdict is explicit about consequence: *"the new constitution HEAD MUST NOT
be treated as canonical until every one is resolved with positive evidence."*

---

## 5. The consumer's own test suite

### 5.1 What runs

`make ci` → `scripts/ci-local.sh` (CI is **local-only by operator decision**; there is no
GitHub Actions or GitLab pipeline and the header forbids adding one). Stages, in order:

```text
fmt build vet test api-contract python-provider logo shellcheck phase1
```text

`GOCACHE`/`TMPDIR`/`GOTMPDIR` are redirected to `/mnt/DATA7TB/llm_catalog/{gocache,tmp}` before
any Go command runs, with a hard guard that fails if the redirect ever points at the root
filesystem (this host's `/` has been at 100 % before).

### 5.2 Measured today — the suite is green

```bash
$ ./scripts/ci-local.sh                                                  exit 0
STAGE                                  RESULT  TIME
gofmt (tracked .go files)              PASS    1s
go build                               PASS    14s
go vet                                 PASS    6s
go test                                PASS    43s
api contract drift                     PASS    4s
python reference provider conformance  PASS    1s
readme logo                            PASS    4s
shellcheck                             PASS    0s
phase1 suite (test_phase1.sh)          SKIP    0s
RESULT: PASS — every stage that ran passed.
```text

`go list ./...` (the v74 I5 breaker) now returns **exit 0, 24 packages, 0 errors**; control
needle `go list ./pkg/...` exit 0. The four stray `package main` fixtures inside the
constitution are now `.go.txt` at this pin and Go no longer descends into them.

### 5.3 What evidence it produces

Honest assessment: **very little that survives the run.**

- The `go test` stages emit standard `go test` output to the terminal only; there is no JUnit/
  JSON report and no artifact.
- `logos`/`api-contract` stages assert in-process and print `RESULT: PASS — <prose>`.
- `test_phase1.sh` writes its log to `"$TEMP_DIR/phase1_test.log"`, and the file is truncated at
  the start of every run (`echo "" > "$TEST_LOG"`). The catalogue DB is backed up and restored
  around the run.
- `qa-results/hxc159/` holds the only persisted machine-readable evidence in the tree (two
  `bridge_validate/validate_report.json`, two `bridge_layers/report.json`) — produced by
  `constitution/scripts/extensions/validate_bridge.sh`, and it records `overall_status: FAIL`
  with checks 6/7/8 failing (superb not installed, Helix LLM Gateway unreachable on
  `localhost:8443`, llama.cpp RPC backend not built). `qa-results/` is **untracked**.

So: a PASS here is reproducible but **not** captured as an evidence artifact (§11.4.262 /
§11.4.5), and the one persisted report in the tree is a FAIL. Any LIVE cycle must capture its
own output; nothing in the project does that for it.

### 5.4 The LIVE suite

`test_phase1.sh` is the real end-to-end suite and is **excluded from `make ci` by design**
(it needs a live SMB share, real credentials and a long runtime). It is `make ci-phase1` /
`./scripts/ci-local.sh --phase1`. Six test groups:

```text
test_fresh_scan  test_schema  test_rescan_update  test_endpoint_enable_disable
test_subtitle_matching  test_api_server
```text

It builds `./bin/catalog` and `./bin/api` if absent, resolves storage paths through
`"$BINARY" paths` (never a hardcoded `./data`), backs up the DB, runs, restores, and prints
`RESULTS: N passed, M failed`, exiting non-zero on any failure.

---

## 6. What an exhaustive LIVE cycle would consist of, concretely

Provisioning facts measured this pass:

- **Both SMB endpoints are reachable**: `synology4.local` and `synology2.local` resolve and
  accept TCP/445. Root paths configured: `smb://synology4.local/data18/Филмови`,
  `smb://synology2.local/data/Филмови`.
- `config.yaml` (9592 B, gitignored) and `llm.yaml` (4410 B, gitignored) are present, so the
  SMB and provider credentials exist.
- `bin/catalog` (18.3 M), `bin/api` (27.2 M), `bin/api-gin` (27.1 M) are already built.
- Free space: `/mnt/DATA1TB` 267 G available, `/mnt/DATA7TB` 6.4 T available, `/` 327 G —
  the §12.9 floor is not a constraint at these sizes.

### 6.1 Steps, in the order the constitution requires them

```bash
cd /mnt/DATA1TB/projects/llm_catalog

# 0. fetch-first (§11.4.37) — the loop must not reason from stale local refs
git fetch --all --prune
git -C submodules/constitution fetch --all --prune

# 1. resolve the pin honestly — NOT via update_constitution.sh --check (I1 lies)
git ls-remote ssh://git@codeberg.org/HelixDevelopment/constitution.git refs/heads/main
#    -> a459d92550d9a6ee6bd00d491d12a48bc6218769   (the only reachable "latest")
#    the 103 commits on this dev checkout's main are UNPUBLISHED and cannot be pinned

# 2. pin to that commit through the sanctioned path (gitlink only)
bash submodules/constitution/scripts/update_constitution.sh --ref a459d92550d9a6ee6bd00d491d12a48bc6218769

# 3. re-run setup against the NEW pin (§11.4.288 submodule-first discipline)
bash submodules/constitution/scripts/setup.sh
bash submodules/constitution/scripts/setup.sh --check-only      # expect exit 0
cat .git/constitution-applied-ref                                # must equal the new pin

# 4. commit the bump, then check parity (§11.4.299)
git add submodules/constitution
git commit -m "chore(constitution): bump pin to a459d925"
bash submodules/constitution/scripts/sync/verify_upstream_parity.sh --repo .   # exit 0 required

# 5. the consumer's own gate (§11.4.40 local)
./scripts/ci-local.sh                    # 8 stages; expect exit 0

# 6. THE LIVE GATE — the only step that exercises real SMB, real ffprobe,
#    real SQLite and the real API
./scripts/ci-local.sh --phase1           # or: make ci-phase1
#    capture the run: the suite writes $TEMP_DIR/phase1_test.log and truncates
#    it every run, so tee it out to a durable path inside the evidence sweep

# 7. the constitution-side checks that are runnable from inside the consumer
bash submodules/constitution/scripts/setup.sh --check-only
bash submodules/constitution/scripts/deps_manifest/verify_helix_deps_manifests.sh --root .
bash submodules/constitution/scripts/verify-all-constitution-rules.sh
bash submodules/constitution/scripts/sync/verify_constitution_latest.sh --root .
```text

### 6.2 Preconditions that are NOT met, so a fully exhaustive cycle cannot run as-is

| Step | Status | Why |
| --- | --- | --- |
| The constitution's own full suite (`run_full_suite.sh`, 1269 entries) **from inside the consumer** | **BLOCKED** | its topology gate refuses (exit 9 `REFUSED-TOPOLOGY`) because 23 of the hub's 33 nested submodules are uninitialised in the consumer's checkout (`git submodule status --recursive` → 23 `-` rows, 10 ` `). `--verify-manifest` passes; a **run** does not. Needs `git submodule update --init --recursive` in the consumer (network + disk), or `--allow-topology-gaps` for a `PARTIAL-TOPOLOGY` (exit 8) run that is explicitly not a full pass |
| A green constitution to test against | **NOT AVAILABLE** | the §11.4.32 sweep fails 2 of 8 checks at the pin (and at `a459d925`, per the same command family); this checkout's own HEAD is unpublished |
| Persisted evidence from the consumer's suite | **MISSING** | no stage writes a machine-readable verdict artifact; `qa-results/` is untracked and holds a stale FAIL |
| A sanctioned commit wrapper (§2.3 rule 5 / v74 I10) | **MISSING** | no `scripts/commit_all.sh` in the consumer **and** none in the constitution at this pin |

---

## 7. Issues this pass surfaces immediately

Ordered by what most blocks the loop.

### A. `update_constitution.sh --check` reports "no update available" while the pin is 22 commits behind the published tip — **BLOCKING, reproduces (v74 I1)**

Exact output in §2.1. Cause: the script's default target is the release tag
`helixconstitution-v73.8` = `7fa68731`, 440 commits behind the pin. Every consumer that trusts
it will silently run a stale constitution forever. Fix direction (unchanged from v74):
default the target to upstream `main`, make the tag opt-in.

### B. The §11.4.31 dependency-manifest gate is **BLIND**, not PASS, from inside the consumer — **BLOCKING, regressed (v74 I11)**

```text
VERDICT: BLIND (pass=12 fail=0 blind=2 skip_third_party=19 known=0)   exit 2
```text

`submodules/constitution/submodules/{helixqa,challenges}` are own-org and not checked out, so
their rows cannot be verified. BLIND is correctly not a PASS, but the check has now gone
PASS (v74 round 1) → BLIND ×1 (round 2) → BLIND ×2 (today): **it degrades further with every
constitution release that adds an own-org nested submodule.** The constitution is charging the
consumer for its own uninitialised inventory. Same root cause as issue C.

### C. `verify_constitution_latest.sh` fails a consumer that is not stale — **reproduces, worsening (v74 I2)**

`NOT-LATEST (24 finding(s))`, `NESTED 33 submodule row(s), 23 not initialised/at pin`, exit 1.
Trajectory 21 → 23 → 24 findings. A consumer cannot make this pass without cloning the hub's
entire third-party inventory.

### D. The constitution's own §11.4.32 sweep is **RED** — 2 of 8 checks — **live (v74 I12 + new)**

- `CONST-053-gitignore`: a generated log is tracked (`config/custody_ratchet_adoptions.log`).
  (A second one, `config/oracle_ratchet_adoptions.log`, is also tracked; the audit counted one.)
- `CON-STATUS-CUSTODY-SWEEP`: two done-claiming items, **CON-411** and **CON-313**, joined the
  backlog with no guard-registry row and are outside the ratchet snapshot — `new=2`.
  v74 did not report this one; it is **new since the v74 pin**.

Because the sweep is the §11.4.32 engine and its own text says the HEAD must not be treated as
canonical until it is green, **the live loop currently has no green baseline to test against.**

### E. Gitlink drift has recurred — **live (v74 I8 regression)**

HEAD records `d24ed403`, the index/worktree is `6880453a`, and `.git/constitution-applied-ref`
still says `5224826`. Three values, three meanings, and the hooks were last installed at the
oldest of them. The v74 fix (commit the bump) was undone by the next bump being staged and not
committed; nothing in the project prevents it recurring.

### F. The consumer has **tracked build artifacts** — §11.4.30 violation, **new finding, blocking by rule**

```bash
$ git ls-tree -r -l HEAD | sort -k4 -nr | head -2
18904818  main          # ELF 64-bit LSB executable, Go BuildID … not stripped
 9112571  smoketest     # ELF 64-bit LSB executable, Go BuildID … not stripped
```text

`main` (18.9 MB) and `smoketest` (9.1 MB) are compiled Go binaries **committed to git**, while
`.gitignore` ignores `/catalog` and `bin/` for exactly that reason and annotates "Compiled Go
binaries (build output — never commit)". Any exhaustive audit run over this consumer will fail
§11.4.30 / `CONST-053` on it, and every clone carries 28 MB of dead weight.

### G. The agent/prompt integration surface is still uncommitted — **live (v74 Gap A / I9 partial)**

Committed in `51b57b2`: `QWEN.md`, `helix-deps.yaml`. Still untracked:
`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `.mcp.json`, `.claude/settings.json` (**including the
destructive-path guard hook registration**), `.agents/`, `.opencode/`, `.pi/`, `qa-results/`.
A fresh clone therefore gets **no agent rules and no guard hook**. Also
`.claude/settings.json.helix-hooks.bak.20261206T013355Z` — a dated backup of a live config — is
sitting in the working tree untracked and should not be committed.

### H. No sanctioned commit wrapper — **live (v74 I10)**

`ls scripts/` → `ci-local.sh`, `release.sh` (symlink to the hub), `verify-logo.py`. No
`commit_all.sh` in the consumer, and none in the constitution at this pin, yet `AGENTS.md`
rule 5 requires commits to go through one. There is no compliant path for this repository.

### I. Residue in the repository root

A unix **socket** named `--help` (0 bytes, mode 0775) sits in the project root — evidently a
flag string used as a socket path by a test. Harmless but it means some test writes into the
repo root.

---

## 8. Recommended next step

1. **Publish before testing.** The loop cannot test v77 work while this checkout is 103 commits
   ahead of every upstream. Push `main` (§11.4.299), then re-measure the pin question — it
   collapses from "22 behind" to "current".
2. **Fix I1 first.** It is the interface the loop depends on, it is small, and its wrong answer
   ("no update available") is exactly the §11.4 PASS-bluff shape the mission exists to remove.
3. **Then green the sweep** (D): untrack the two generated ratchet logs; give CON-411 and CON-313
   a guard row or add them to the ratchet snapshot. Without this there is no green baseline.
4. **Decide the nested-inventory question (B + C) once.** Either the consumer initialises the
   hub's submodules, or the gates stop charging a consumer for the hub's own inventory. Right
   now the trajectory is monotonically worse per release, so it will not resolve itself.
5. Only then run the LIVE cycle of §6.1 — and capture its output, because today nothing does.

---

## 9. Method and provenance

Read-only throughout. Commands whose exit code is quoted were run without a pipeline, or with
the code captured before the pipe; the one earlier misreading in this pass
(`gate | tail` reporting `EXIT=0` for a gate whose real exit was `2`) is recorded here rather
than quietly corrected (§11.4.201(7)(b) / §11.4.273).

Controls used: `go list ./pkg/...` as the positive control for the `go list ./...` result;
`run_full_suite.sh --verify-manifest` as the positive control distinguishing the manifest gate
(exit 0) from the run path's topology gate (exit 9); `git ls-remote` on two remotes agreeing on
`a459d925` as the control for the published-tip claim.

Numeric facts and their sources: 227/111/59 tracked-file counts (`git ls-files`); 588 tests
(`go test -list`); 24 packages (`go list ./...`); 1269 census files (`run_full_suite.sh
--verify-manifest`); 486 gates (`ls scripts/gates/*.sh`); 23 uninitialised of 33 submodule rows
(`git submodule status --recursive`); 103/125/45/22 commit deltas (`git rev-list --count`).
Credentials in `config.yaml` and `llm.yaml` were never read into any output; only the two
`smb://` root URLs and file sizes appear above.

UNCONFIRMED, not claimed: whether `gitflic`, `gitverse` and `m3w` (the consumer's remotes 4–7)
are reachable today — this pass verified only codeberg and github; and whether the total LIVE
`--phase1` runtime fits an operator window (never executed here, by design: it would mutate the
production catalogue DB).

Predecessor records consulted: `docs/mission/v74/P7_llm_catalog_integration_plan.md` and
`docs/mission/v74/P7_llm_catalog_live_test.md` (both revisions read in full; the issue ids
I1–I12 above are theirs, re-tested rather than re-asserted).
