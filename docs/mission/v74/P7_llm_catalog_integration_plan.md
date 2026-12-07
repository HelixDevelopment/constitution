# P7 — LLM Catalog LIVE Integration Plan

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:40:22Z |
| Status | active |

## Table of contents

- [0. Executive correction — the P0 blocker premise is false](#0-executive-correction-the-p0-blocker-premise-is-false)
- [1. What `llm_catalog` IS](#1-what-llm_catalog-is)
- [2. Surfaces](#2-surfaces)
- [3. How it is SUPPOSED to consume the Constitution](#3-how-it-is-supposed-to-consume-the-constitution)
  - [The §11.4.31 manifest requirement](#the-11431-manifest-requirement)
- [4. Does it already have AGENTS.md / CLAUDE.md / helix-deps.yaml?](#4-does-it-already-have-agentsmd-claudemd-helix-depsyaml)
- [5. The two real gaps](#5-the-two-real-gaps)
  - [Gap A — the integration surface is uncommitted (highest priority)](#gap-a-the-integration-surface-is-uncommitted-highest-priority)
  - [Gap B — the hub pin is 94 commits stale](#gap-b-the-hub-pin-is-94-commits-stale)
- [6. Ordered integration plan](#6-ordered-integration-plan)
  - [Phase A — Verify current state (read-only, safe to run first)](#phase-a-verify-current-state-read-only-safe-to-run-first)
  - [Phase B — Commit the existing integration surface](#phase-b-commit-the-existing-integration-surface)
  - [Phase C — Fast-forward the hub to the pushed v74-era main](#phase-c-fast-forward-the-hub-to-the-pushed-v74-era-main)
  - [Phase D — Re-run setup against the new pin, then commit the bump](#phase-d-re-run-setup-against-the-new-pin-then-commit-the-bump)
  - [Phase E — Gates](#phase-e-gates)
- [7. Gate commands `llm_catalog` can run once integrated](#7-gate-commands-llm_catalog-can-run-once-integrated)
- [8. Risks and residual unknowns](#8-risks-and-residual-unknowns)
- [9. Anti-bluff ledger](#9-anti-bluff-ledger)

Phase: P7 LIVE (see `docs/mission/v74/MISSION.md`)
Subject repository: `/mnt/DATA1TB/projects/llm_catalog` @ `c6f9223`
Constitution checkout of record: `/home/milosvasic/Projects/constitution` @ `3be2181c`
Author: worker subagent (P7 prep pass)
Status: PREPARATION ONLY — **no git state in `llm_catalog` was modified by this pass**

---

## 0. Executive correction — the P0 blocker premise is false

`docs/mission/v74/MISSION.md` records under "Measured blockers (P0)":

> 1. `llm_catalog` has NO constitution submodule (integration absent).

**This is not true of the repository on disk.** The integration is not absent — it is
present, installed, wired, and green. It is, however, **uncommitted** and the submodule
pin is **94 commits stale**. The blocker must be restated (see §6) rather than closed.

Evidence (all read-only, §11.4.262 path+hash):

| Claim | Command | Observed |
| --- | --- | --- |
| `.gitmodules` declares the hub | `cat .gitmodules` | `[submodule "submodules/constitution"] path = submodules/constitution` |
| Hub is checked out | `ls submodules/constitution/` | `Constitution.md`, `AGENTS.md`, `CLAUDE.md`, `scripts/`, `constitutional_index.yaml`… |
| Hub gitlink at HEAD | `git ls-tree HEAD submodules/constitution` | `160000 commit 2c0b3ad16a12799eefa7d8a59cdd5544857ce277` |
| Hub gitlink in index | `git ls-files -s submodules/constitution` | `160000 52248269f22dced252c1168f282201f6fec7ce93` |
| Hub worktree HEAD | `git -C submodules/constitution rev-parse HEAD` | `52248269f22dced252c1168f282201f6fec7ce93` |
| `setup.sh` already ran | `cat .git/constitution-applied-ref` | `REL=submodules/constitution` / `REF=52248269f22d…` |
| Hooks installed | `ls .git/hooks/` | `post-merge` (28824 B, sha256 `589ec10…4e18`) |
| Auto-propagation on | `git config --local --get constitution.autopropagate` | `true` |
| Hook state healthy | `bash submodules/constitution/scripts/setup.sh --check-only` | `post_update_hook.sh: OK`; `project post-merge: in sync`; `submodule post-checkout consumer: in sync` — **exit 0** |
| §11.4.31 manifest gate | `bash submodules/constitution/scripts/deps_manifest/verify_helix_deps_manifests.sh --root .` | `VERDICT: PASS (pass=12 fail=0 blind=0 skip_third_party=19 known=0)` — **exit 0** |

---

## 1. What `llm_catalog` IS

A **single-module Go 1.26 command-line application plus a REST API server**, with a thin
bash wrapper. It is a movie-library cataloguing utility, not a library or a web frontend.

From `go.mod` (`module llm-catalog`, `go 1.26.0`) and `README.md` lines 1–60:

- Recursively scans **SMB** movie shares (`github.com/hirochachacha/go-smb2`).
- Probes every video with **ffprobe** over a loopback HTTP server.
- Enriches metadata from **TMDB**, **OMDB**, **Fanart.tv**, **Watchmode**, **Trakt**;
  **Simkl** is integrated but blocked on a credential, not on code
  (`docs/providers/simkl.md`).
- Uses **DeepSeek-first LLM chains** only for ambiguous content, strictly sequential.
- Renders covers/thumbnails locally; persists to **SQLite** (`modernc.org/sqlite`, CGO-free).
- Providers sit behind a contract package (`pkg/provider`) with a typed Go client (`pkg/sdk`).

Size: **227 tracked files**, of which **111 are `*.go`** and **59 are `*_test.go`**.

## 2. Surfaces

| Surface | Entry point | Notes |
| --- | --- | --- |
| CLI (primary) | `cmd/catalog/main.go` → built to `./catalog` | scanner; driven by `config.yaml`, `llm.yaml` |
| CLI wrapper (bash) | `catalog-scan` | thin `exec` shim around the Go binary |
| REST API (canonical) | `cmd/api-gin/main.go` | Gin, h2c HTTP/2, `/v1` prefix |
| REST API (legacy) | `cmd/api/main.go` | `net/http`, no `/v1` prefix |
| API contract | `api/` | OpenAPI spec (deliberately not gitignored, `.gitignore:7–8`) |
| Dev fixture process | `cmd/devsimkl/main.go` | development-only Simkl stub |
| Smoke test binary | `cmd/smoketest/` | present |
| Library packages | `pkg/provider`, `pkg/sdk`, `internal/…` | not independently installable |
| Local CI | `scripts/ci-local.sh`, `Makefile` | **CI is local-only by operator decision** |
| Docs | `docs/` | `architecture.md` (31 KB), `api-integration.md` (27 KB), `operations.md` (27 KB), `configuration.md` (23 KB), `providers/` |

Language: **Go** (all production code). Bash for the wrapper and CI. Python only for
`scripts/verify-logo.py` and one reference provider under `examples/providers/python/`.

`scripts/ci-local.sh` stage vocabulary (`ALL_STAGES`, line 72):
`fmt build vet test api-contract python-provider logo shellcheck phase1`.
`phase1` needs a live SMB share and is excluded from the default `make ci`.

## 3. How it is SUPPOSED to consume the Constitution

Three mechanisms, all defined in the constitution hub:

1. **Submodule at `submodules/constitution`** — the standard layout. Resolved by
   `scripts/lib/constitution_layout.sh`, whose header names both layouts
   (`submodules/constitution` standard, `constitution` legacy) and exposes
   `cl_project_root_of`, `cl_find_in_project`, `cl_rel_path`, `cl_git_hooks_dir`.
   No project script may hard-code the path.
2. **`scripts/setup.sh`** — one-time, idempotent. Installs `post-merge` into the project's
   real hooks dir and `constitution-submodule-post-checkout` into the submodule's own
   hooks dir (`scripts/lib/hook_install.sh` is the single implementation), records
   `constitution.autoPropagate`, and stamps `.git/constitution-applied-ref`.
   `--check-only` compares installed hooks to sources by sha256.
3. **`scripts/update.sh`** — rebase-based, recursive, verify-before-rewrite update of the
   hub and every submodule; runs `post_update_hook.sh` when the hub HEAD moves, then
   re-asserts agent-extension wiring (§11.4.228(D)) via
   `scripts/agent_extensions/install_agent_extensions.sh`.

### The §11.4.31 manifest requirement

`Constitution.md` §11.4.31 ("Cascade requirement") requires every own-org submodule to
ship `helix-deps.yaml` at its root, recursively, and requires the verifier to check
presence. The engine is `scripts/deps_manifest/helix_deps_manifest.py`, wrapped by
`scripts/deps_manifest/verify_helix_deps_manifests.sh`. Its own help text defines the
verdict vocabulary: `PASS`, `FAIL`, `SKIP(third_party)`, `KNOWN`, `BLIND`.

**Own-org** is decided by the remote URL's organisation, matched against
`vasic-digital,HelixDevelopment` by default; **the project root always requires a
manifest regardless of its organisation**.

`llm_catalog` declares exactly three submodules:

| Submodule | Declared URL org | §11.4.31 requirement |
| --- | --- | --- |
| `submodules/constitution` | `HelixDevelopment` | hub — manifest required, **PASS** |
| `submodules/simkl-service` | `milos85vasic` | third party — **not required**, `SKIP(third_party)` |
| `submodules/superspec` | `WangX0111` | third party — **not required**, `SKIP(third_party)` |

Therefore `helix-deps.yaml`'s `deps: []` is **correct, not a skeleton gap**: no own-org
dependency other than the hub exists, and the hub is explicitly excluded from the file —
the manifest's own header states *"submodules/constitution is the constitution hub —
inherited by reference, never listed here"*.

## 4. Does it already have AGENTS.md / CLAUDE.md / helix-deps.yaml?

**Yes — all three, plus GEMINI.md and QWEN.md.** Every one carries the
`helix-constitution-inheritance` block that `setup.sh` writes.

| File | State | sha256 | Inheritance form |
| --- | --- | --- | --- |
| `AGENTS.md` | **untracked** | `4786daf8…f39e` | quoted-summary block + project rules |
| `CLAUDE.md` | **untracked** | `cb1104b4…ba97` | `@submodules/constitution/CLAUDE.md` import |
| `QWEN.md` | **staged (A)** | `dbed6d22…8745` | `@submodules/constitution/QWEN.md` import |
| `GEMINI.md` | **untracked** | `86b4d1f3…c9d89` | import block |
| `helix-deps.yaml` | **staged (A)** | `87566233…90df` | n/a — manifest, verifier PASS |
| `.gitmodules` | tracked | `118d45fb…3256` | 3 submodule declarations |

All four agent files also carry the `helix-agent-extensions` block (§11.4.275) pointing at
`codegraph` for structural queries and Lumen for semantic queries, and forbidding direct
index writes (§11.4.80 single-writer entry `scripts/codegraph/codegraph_safe.sh`).
`agents.md` is **not** gitignored — `git check-ignore` reports nothing for it (only
`.pi/todos/` is ignored at `.gitignore:100`).

## 5. The two real gaps

### Gap A — the integration surface is uncommitted (highest priority)

`git status --porcelain` shows the whole integration as staged-or-untracked:

```
A   QWEN.md
A   helix-deps.yaml
M   submodules/constitution          # gitlink 2c0b3ad -> 5224826
??  AGENTS.md  CLAUDE.md  GEMINI.md
??  .mcp.json  opencode.json  .pi/mcp.json
??  .claude/skills/{constitution,action-prefix-system,jev-decision-layer,label-sync,
                    media-validator,multitrack,reporting-workable-items,
                    scheduled-work-queue,session-sync,skill-catalog,
                    tiered-code-retrieval,workable-item-lifecycle}
??  .agents/  .pi/extensions/  .pi/skills/  .opencode/
??  scripts/release.sh
```

The `??` directories and `.claude/skills/constitution` are **symlinks into the hub**
(e.g. `.claude/skills/constitution -> ../../submodules/constitution/skills/constitution`,
`scripts/release.sh -> ../submodules/constitution/scripts/release/release_all.sh`) — the
§11.4.228(D) cross-agent wiring. They resolve only while the submodule is checked out,
which is exactly why the submodule pointer must be committed **first** (§3 discipline).

Consequence today: a fresh `git clone` of `llm_catalog` reproduces **none** of this. The
integration is a local-only artifact. This is the true content of the P0 blocker.

### Gap B — the hub pin is 94 commits stale

Measured against the constitution checkout of record
`/home/milosvasic/Projects/constitution`:

- Pin in `llm_catalog` index: `52248269f22d` = `helixconstitution-v73.8-278-g52248269f`
- Hub `github/main`: `8c65c8c5a879dd2f8c0f57492dd236838b1d27dc`
- `git merge-base --is-ancestor 52248269f 8c65c8c5` → **true** (clean fast-forward)
- `git rev-list --count 52248269f..8c65c8c5` → **94**; reverse count → **0**

So the pin is **behind and strictly ancestral** — a fast-forward, no rebase, no conflict.
This matters because P7's mandate is "LLM Catalog LIVE-tested against the **latest**
Constitution"; the current pin is v73.8-era, not v74.

The submodule's own `refs/remotes/origin/main` still points at `52248269f`, i.e. it has
**not been fetched since that checkout** — the staleness is invisible from inside
`llm_catalog` and only appears against the standalone checkout.

Two traps to respect when bumping:

1. **Do not target `3be2181c`.** The standalone checkout's `HEAD` is `3be2181c`
   (`docs(mission): open the v74 production-readiness mission record`), but
   `git rev-list --left-right --count github/main...HEAD` = `0 2`: the v74 mission commits
   `3be2181c` and `4c05e489` are **local-only, on no upstream**. A gitlink must record a
   pushed commit (per `update.sh`'s own note: *"commit it only when the pointer is a
   PUSHED commit"*). **Target = the submodule's `origin/main` as fetched**, expected to be
   `8c65c8c5`.
2. The standalone checkout is also **dirty** (`M scripts/hooks/spelling_battery_report.py`,
   `M scripts/workable-items/remint_ids.py`) — irrelevant to the gitlink, but it means
   the v74 record itself is not yet shippable.

## 6. Ordered integration plan

Legend: **[R]** read-only · **[W]** writes to `llm_catalog`. Nothing in this plan pushes,
forces, or deletes a branch.

### Phase A — Verify current state (read-only, safe to run first)

```bash
cd /mnt/DATA1TB/projects/llm_catalog
git submodule status
bash submodules/constitution/scripts/setup.sh --check-only
bash submodules/constitution/scripts/deps_manifest/verify_helix_deps_manifests.sh --root .
git status --porcelain
```

Expected today: three submodules listed, `--check-only` exit 0 with
`post-merge: in sync`, verifier `VERDICT: PASS … fail=0`, and the §5 Gap A file list.
**If any of these differ, stop — the baseline moved.**

*(Reference only — the "add the submodule" step is already done. On a genuinely fresh
clone the canonical sequence is `.gitmodules` → `git submodule update --init --recursive
submodules/constitution` → `bash submodules/constitution/scripts/setup.sh`. Do not
re-run an `add`; it would duplicate the declaration.)*

### Phase B — Commit the existing integration surface

Submodule pointer first (§3 submodule-first discipline), then dependents.

```bash
# B1. hub pointer: 2c0b3ad -> 5224826 (both pushed commits)
git add submodules/constitution
git commit -m "chore(constitution): bump hub pointer to 5224826 (v73.8-278)"

# B2. the §11.4.31 manifest and the QWEN entry (already staged)
git add helix-deps.yaml QWEN.md

# B3. agent rule files
git add AGENTS.md CLAUDE.md GEMINI.md

# B4. cross-agent wiring (symlinks into the hub, §11.4.228(D))
git add .claude/skills .pi .opencode .agents scripts/release.sh

# B5. MCP / editor config
git add .mcp.json opencode.json

git commit -m "chore(constitution): commit integration surface (agent rules, helix-deps.yaml, agent wiring)"
```

Verify: `git status --porcelain` is empty except intended residue.

### Phase C — Fast-forward the hub to the pushed v74-era main

```bash
# C1. inspect what would move, without touching branches
bash submodules/constitution/scripts/update.sh --root submodules/constitution --dry-run

# C2. apply (fetch + verify-in-temp-worktree + publish; safety snapshot under
#     ${XDG_STATE_HOME:-~/.local/state}/constitution-update)
bash submodules/constitution/scripts/update.sh --root submodules/constitution

# C3. confirm the new pin is pushed-or-ancestral to upstream main (never a downgrade)
git -C submodules/constitution log --oneline -1
git -C submodules/constitution describe --tags --always
```

`update.sh` refuses to run on an in-progress operation, verifies the rebase in a temporary
linked worktree, and never rewrites without verification — so C2 is safe by construction.
It also re-asserts agent-extension wiring (step 8) and re-runs `post_update_hook.sh`
(step 7) when the hub HEAD moves.

### Phase D — Re-run setup against the new pin, then commit the bump

```bash
bash submodules/constitution/scripts/setup.sh            # idempotent; refreshes hooks
bash submodules/constitution/scripts/setup.sh --check-only
git add submodules/constitution
git commit -m "chore(constitution): bump hub pointer to <new-sha> (v74)"
```

Setup must run **after** the bump: the installed hooks execute
`post_update_hook.sh` of the newly checked-out gitlink, and the
`.claude/skills/constitution`, `.pi/skills`, `.opencode` symlinks re-resolve against it.

### Phase E — Gates

```bash
bash submodules/constitution/scripts/deps_manifest/verify_helix_deps_manifests.sh --root .
./scripts/ci-local.sh                 # or: make ci  — fmt, build, vet, test, api-contract,
                                      #   python-provider, logo, shellcheck
make lint                             # gofmt + shellcheck
make ci-race                          # race detector (recommended before LIVE)
./test_phase1.sh                      # needs live SMB; slow — LIVE phase only
```

## 7. Gate commands `llm_catalog` can run once integrated

| Gate | Command | Current result |
| --- | --- | --- |
| §11.4.31 manifest cascade | `verify_helix_deps_manifests.sh --root .` | **PASS** (12 pass / 0 fail / 19 skip) |
| Hook integrity | `setup.sh --check-only` | **in sync** (2 hooks, sha256 matched) |
| Project CI | `./scripts/ci-local.sh` | not run in this prep pass (Go build writes artifacts) |
| Format + shell lint | `make lint` | not run in this prep pass |
| Submodule update safety | `update.sh --dry-run` | not run in this prep pass |
| Constitution full suite | `submodules/constitution/scripts/run_full_suite.sh` | scoped to the hub, not the consumer |

## 8. Risks and residual unknowns

1. **`codeberg` vs `github` main skew.** The hub's `origin` in `llm_catalog` is
   `ssh://git@codeberg.org/HelixDevelopment/constitution.git`; the 94-commit figure was
   measured against the standalone checkout's `github/main`. If codeberg's `main` lags
   github's, C2 will fast-forward to whatever codeberg has (correct but less far). Confirm
   with `git -C submodules/constitution ls-remote origin refs/heads/main` before C2.
2. **`deps: []` is correct but its header comment is stale.** `helix-deps.yaml` lines 2–6
   still read *"GENERATED SKELETON … placeholders the verifier REJECTS … run --validate-file"*.
   The verifier PASSes and `--validate-file` PASSes, so this is cosmetic only; if edited,
   edit outside the schema keys and re-run the gate. **Non-blocking — do not let it widen
   P7 scope.**
3. **Untracked integration is invisible to a fresh clone.** Until Phase B lands, every
   claim of "integrated" is clone-fragile. This is the acceptance-critical item.

4. **`.mcp.json` hardcodes an absolute checkout path.** Current content:
   `"command": "/mnt/DATA1TB/projects/llm_catalog/submodules/constitution/scripts/codegraph/codegraph_mcp_serve.sh"`
   (whole file hashes to `1c1ba2fe7366e87042d44d5855def4400c14cdb21c468f8f4ac3f560ce46a86e`).
   Committing it as-is would pin every other clone to this machine's path. **Resolve before B5**: re-run
   `bash submodules/constitution/scripts/agent_extensions/install_agent_extensions.sh` and
   check whether it emits a relative form, or commit `.mcp.json` only if the operator accepts
   the machine-bound path. Do not hand-edit it — the installer rewrites the block.
5. **`test_phase1.sh` needs a live SMB share** and is not part of `make ci`; P7 LIVE must
   provision it or record it as SKIP with the reason.
6. **No push was performed and none is planned here.** Phase B/D commits are local until
   the operator merges; §3 commit discipline is satisfied but publication is P6 scope.

## 9. Anti-bluff ledger

Every factual claim above is reproducible with a path:

- `go.mod` (module `llm-catalog`, `go 1.26.0`) — language and module identity
- `README.md:1–60` — product description and directory architecture
- `Makefile:1–30`, `scripts/ci-local.sh:13–20,72` — gate vocabulary
- `.gitmodules` — three submodule declarations with URLs
- `helix-deps.yaml:1–12` — manifest body, `deps: []`
- `AGENTS.md`, `CLAUDE.md`, `QWEN.md`, `GEMINI.md` — inheritance blocks
- `.git/constitution-applied-ref` — proof `setup.sh` ran, at `52248269f22d`
- `.git/hooks/post-merge` — installed hook (sha256 `589ec10…4e18`)
- `submodules/constitution/scripts/setup.sh:1–130` — setup contract and `--check-only`
- `submodules/constitution/scripts/update.sh:1–110` — update contract, snapshot, `--dry-run`
- `submodules/constitution/scripts/lib/constitution_layout.sh:1–40` — layout resolver
- `submodules/constitution/scripts/deps_manifest/verify_helix_deps_manifests.sh` + help text
- `submodules/constitution/Constitution.md` §11.4.31 — cascade requirement, quoted above

No command in this document was executed in a mutating form during preparation. Phase A
entries were run read-only; Phases B–E are **planned**, not performed.
