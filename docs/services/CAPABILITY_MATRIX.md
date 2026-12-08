# Capability matrix — boot invariants, capabilities offered, capabilities required

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |
| Anchor | §11.4.254 (boot-time invariant assertion + capability matrix) |
| Measured on | commit `2cf6ae35776c`, fresh worktree, host tools probed `2026-12-05T09:23:34+01:00`; row 8 (lumen) environment re-read from `scripts/lumen/lumen_mcp.sh` on 2026-12-08 (writer-wait variables, round 3 of the writer-lock change) |
| Measured by | `CON-670`; derived from the code, not from memory — sources listed in §1 |
| Tracked items | `CON-643` (scheduled-work MCP cannot boot), `CON-644` (submodule-absent capabilities silent), `CON-646` (observability), `CON-648` (no gate binds these documents), `CON-650` (install-path fetch) |

## Table of contents

- [1. How this matrix was derived](#1-how-this-matrix-was-derived)
- [2. The matrix](#2-the-matrix)
- [3. Capabilities required FROM others (the upstream inventory)](#3-capabilities-required-from-others-the-upstream-inventory)
- [4. Measured state on this worktree — what is actually available now](#4-measured-state-on-this-worktree-what-is-actually-available-now)
- [5. Undeclared dependencies this file exposes](#5-undeclared-dependencies-this-file-exposes)
- [6. Provenance of this document](#6-provenance-of-this-document)


## 1. How this matrix was derived

Read from the code and only from the code: each component's own header block (which by §11.4.18 must
name Purpose/Usage/Inputs/Outputs/Deps), its `command -v` probes and `${VAR:?}` requirements, its Go
`os.Getenv` calls, the `mcp/*.json` registrations and the `config/*` files it reads. The extraction
commands are of this shape, and their output is what the tables below reproduce:

```text
for each component dir:  command -v probes | ${VAR:?} expansions | os.Getenv("…") | cmd/ subdirs
mcp/*.json                      → every registered MCP command and its env block
config/                         → release.conf, delivery.conf, formats_export.conf, full_suite_*.tsv
command -v go node jq sqlite3 flock pandoc weasyprint gh glab curl claude codegraph lumen llmctl …
```

Nothing here is inferred from a document that claims a capability; where a claim exists in prose and
the seam is missing, the missing seam is what is recorded (§11.4.196(F) configured ≠ in use).

## 2. The matrix

`Offer` = runtime capabilities this component provides to others (endpoints, CLI surfaces, MCP tools,
verdicts). `Require` = what must exist for it to boot; `§` marks the class from §11.4.254(A)
(env / config / deps / credentials / schema / capabilities / host).

| # | Component | Entry point(s) | Offers | Requires (class) |
| --- | --- | --- | --- | --- |
| 1 | **workable-items engine** (Go + cgo SQLite) | `scripts/workable-items/bin/workable-items` (tracked prebuilt + `.source.sha256`), built from `cmd/workable-items` | The §11.4.93 single source of truth: `add`, `export`, `validate`, `intent`, group/logic-group management, per-item history | **schema**: `docs/workable_items.db` at schema v8 + `scripts/workable-items/schema.sql`; **config**: db path + `id_prefix` (`CON`) from `.helix/reporting.yaml` or `--db`; **env**: `HELIX_RELEASE_PREFIX` only to *derive* a default key; **deps**: cgo (`mattn/go-sqlite3 v1.14.48`, locked in `go.sum`) |
| 2 | **doc_integrity** (Go) | `scripts/doc_integrity/wire/doc_integrity_gate.sh`, `CM-DOC-INTEGRITY-VALIDATION.gate.sh` | Document-integrity verdicts (`selfcheck`, `verify <checkset>`) | **deps**: Go toolchain **at gate time** (`GOFLAGS=-mod=mod go build/go run`); **host**: warm module cache or network (this leg is the one unfenced network reach of the build, §3.2 of `docs/security/SLSA_LEVEL.md`); **config**: a checkset + repo root |
| 3 | **scheduled-work engine** (Go) | `cmd/scheduled-work` → `serve` \| `mcp-stdio` \| `acp-stdio` \| `version` | REST + MCP-over-HTTP (HTTP/3 QUIC with h1/h2 fallback), MCP-over-stdio, ACP-equivalent stdio, `/healthz` | **env**: `SWQ_ADDR` (default `127.0.0.1:8787`), `SWQ_DB` (JSON store), `SWQ_TLS_CERT`/`SWQ_TLS_KEY` (optional; self-signed dev cert if unset), `SWQ_AUTH_TOKEN` (optional, **SHOULD** be set for a non-loopback bind), `SWQ_MAX_BODY_BYTES` (default 1 MiB), `SWQ_BROTLI`, `SWQ_H3`; **schema**: the JSON store's directory must exist; **deps**: Go toolchain to build — see `CON-643`: the MCP registration points at `scripts/scheduled-work-engine/bin/scheduled-work`, which **does not exist on a fresh clone** and no launcher builds it |
| 4 | **label-sync** (Go + bash) | `scripts/label-sync/labelctl.sh`, `scripts/label-sync/mcp/label-mcp.sh`, Claude Code statusline + hooks, CLI-agent adapters | Live §11.4.182 label bus: `label_get`, `label_list`, `label_active`; switch the operator's active alias with every follower relabelling; register/heartbeat/finish an entity | **env**: `LABEL_SYNC_DIR` (default `$HOME/.local/state/constitution-label-sync`), `LABEL_SYNC_BIN` / `XDG_CACHE_HOME` (binary cache); **deps**: `go` only when the binary is missing or stale (the launcher builds it, `flock`-serialised, `GOPROXY=off`, exit **2** = cannot determine, never a pass), `flock`, `jq`, `sha256sum`; adapters additionally probe `aider`, `crush`, `kimi`, `opencode`, `node`, `perl`, `python3`, `script` — each absent adapter is skipped, not fatal |
| 5 | **llm-alias-health** (Go) | `cmd/llm-alias-health` | Alias/provider health + rate-limit classification used by the multitrack ruler and the §11.4.196(B) reason classes | **config**: the alias roster; **credentials**: provider keys read **by name**; **host**: network; **deps**: `gopkg.in/yaml.v3` (locked); `STUB_MODE` exists for tests only |
| 6 | **jev decision layer** (bash + python) | `scripts/jev/bootstrap.sh` (master wizard), `jev-place.sh`, `jev-status.sh`, `jev-calibrate.sh`, `jev-token-proof.sh`, `jev-start-gate.sh`, `hooks/jev-gate.sh` (in `claude_toolkit`) | §11.4.279–§11.4.291: decision-model detection, placement, per-agent wiring, shadow→enforce calibration, bootstrap/status commands | **capabilities (SUBMODULE)**: `submodules/llmctl` (local decide gateway + `llmctl plan/capacity/require-validated`), `submodules/claude_toolkit` (`jev-gate.sh`, `claude-providers`) — **both ABSENT on this worktree**; **deps**: `llmctl`, `claude-providers`, `claude`, `git`, `jq`, `make`, `systemctl`, `curl`, `timeout`, `python3`, `sha256sum`; **credentials**: `TYPESAFE_API_KEY` / `OPENROUTER_API_KEY` / `LLMCTL_API_KEY` read by name from `~/api_keys.sh` (value never printed); **config**: `jev-detection.json`, `jev-thresholds.json`, `JEV_MODE` (`shadow` default), state `decisions.jsonl`; **host**: RAM/CPU reserves per §11.4.291 — the layer refuses to start a local model when it does not fit |
| 7 | **codegraph integration** (bash/python wrapper over an external CLI) | `scripts/codegraph/codegraph_safe.sh` (the ONE writer), `codegraph_mcp.sh` (read-only `serve --mcp --no-watch`), `codegraph_scope_guard.py`, `index_watch.py`, `disk_tripwire.sh`, `fk_cascade_probe.py`, version-keyed `runner_patches/` | Structural code index queries: `explore`, `node`, `search`, `callers`, `callees`, `impact`, `files`, `status` (read-only MCP), plus `init`/`index`/`sync` through the single writer | **deps**: `codegraph` CLI (`/home/milosvasic/.local/bin/codegraph`), `node` (v26.8.1), `git`; **schema**: `<project>/.codegraph/codegraph.db` + `index_runs/` + `.helix_index.flock`; **config**: a scope file rendered from `scope.example.yaml` by the §11.4.78 extension; **host**: disk headroom (tripwire), RAM (heap budget derived from `MemAvailable`, never hardcoded) |
| 8 | **lumen integration** (bash wrapper over an external binary) | `scripts/lumen/lumen_mcp.sh`, `lumen_verify.sh`, `gen_lumenignore.py` | Semantic index: MCP tools over a populated semantic store + the §11.4.275(D) benchmark verifier | **deps**: `lumen` (`/home/milosvasic/go/bin/lumen`, default also probed from the plugin cache), an embedding model (rootless if containerised), `python3`; **env**: `LUMEN_BIN`, `LUMEN_MCP_PROJECT` (else `$CLAUDE_PROJECT_DIR`, else superproject root), `LUMEN_MCP_WRITER_WAIT` (0..3600 s, default 2), `LUMEN_MCP_WRITER_POLL` (1..60 s, default 1), `LUMEN_MCP_ALLOW_CONCURRENT_INDEX` (exactly `1` = no wait), `LUMEN_MCP_TEST_LOCK_TABLE` (test only: a regular file read instead of `/proc/locks`; labelled on stderr and in `--dry-run`; non-regular refused, exit 2); **schema**: the semantic index database, complete before it is called ready |
| 9 | **gate suite** (215 gates + 221 mutation tests) | `scripts/gates/cm_*.sh`, each with a `*_mutation_test.sh` sibling; ledger `scripts/gates/gate_ledger.sh` + `gate_ledger_deferrals.tsv` (620 lines) + `gate_ledger_baseline.txt` | Enforcement verdicts (PASS/FAIL/BLIND/SKIP) and the §11.4.227(A) gate ledger ratchet | **deps**: `go`, `node`, `python3`, `jq`, `sqlite3`, `flock`, `git`; **config**: `config/*` (release, delivery, formats, manifests, rosters, allowlists); **host**: a project root; several gates require submodules and SKIP/BLIND without them |
| 10 | **full-suite runner** | `scripts/run_full_suite.sh` → `scripts/full_suite/run_full_suite.py` | The §11.4.40 retest: census → manifest check → execution → verdict; `--record-retest-evidence` writes the release evidence the engine demands | **config**: `config/full_suite_manifest.tsv` (one row per census file), `config/full_suite_known_failures.tsv` (2 open rows, both pinned to `CON-047`), `config/full_suite_excluded.lock`, `config/full_suite_operators.roster`; **deps**: `python3 -I`, the toolchain every unit needs, `GOPROXY=off`; **host**: long wall-clock (12–48 h per §11.4.40 is the anchor's own estimate) |
| 11 | **multitrack ruler** (54 files) | `scripts/multitrack/` (ruler, supervisor, bootstrap, `track_branch_label.sh`, `gen_agent_label_defs.sh`, `install_agent_label_defs.sh`, host-budget guard) | §11.4.187 multi-track orchestration: spawn/drive/resume/monitor per-track headless workers, alias rebind on rate limit, label generation | **config**: `config/multitrack/<hostname>.yaml` (tracks/mounts/serials/aliases/conductor) — consumer DATA, **no file exists in this repository**; **env**: `HOME`; **deps**: `claude` CLI, `awk`, `curl`, `findmnt`, `flock`, `getent`, `git`, `hostname`, `jq`; **credentials**: per-alias `CLAUDE_CODE_OAUTH_TOKEN` / `CLAUDE_CONFIG_DIR`; **host**: memory/thread headroom (the RB-02 host-budget guard) |
| 12 | **hook set** (28 files) | `scripts/hooks/guard-destructive-paths.py`, `credential_scan_lib.sh`, `action_prefix_expand.sh`, `guard-work-track-binding.sh`, `test_guard_work_track_binding.sh`, label-sync hooks | PreToolUse/UserPromptSubmit enforcement: destructive-path classes P/X/H/V/U, credential scanning, action-directive expansion, work↔track binding | **deps**: `python3`, `sqlite3`, `flock`, `git`, `unshare` (for the credential-scan subsuites); **config**: a platform `settings.json` registering each hook — **this repository has no `.claude/` directory at all**, so every hook here is shipped but unregistered (`CON-645` records the same absence for the request-capture hook) |
| 13 | **issue-sync** (python) | `scripts/issue_sync/cli.py`, `pipeline.py`, `inbound.py`, `live_probe.py`, `prove_pipeline.py` | §11.4.296/§11.4.300 issue intake and mirroring: pull assigned issues, plan, apply, write back status, verify | **credentials**: `GITHUB_TOKEN` / GitLab token by name, presence-checked, value never printed; **deps**: `python3`, `urllib` (real loopback TLS stub in tests); **host**: network; **config**: repository, assignee list, interval, write-back mode via a tracked `.workable-items-sync.yaml` |
| 14 | **reporting engine** | `scripts/reporting/report_item.sh` | §11.4.202 item creation from a report: mints a `CON-NNN` id in the SSoT, regenerates the derived documents, pushes to configured trackers, writes captured evidence | **config**: `.helix/reporting.yaml` (`db`, `id_prefix: CON`, `sync_command`, `workable_items_bin`, `evidence_dir`, `trackers: []`); **deps**: the prebuilt `workable-items` binary, `python3`, `go` only if that binary must be rebuilt; **schema**: the tracker DB |
| 15 | **release engine** | `scripts/release.sh` (shim) → `scripts/release/release_all.sh`, `tag_and_release.sh`, `land_vehicle.sh`, `derive_release_facts.sh`, `pr_landing_check.sh` | The one-command release: commit, validate, push to **8** remotes, tag, publish platform releases with read-back, open the next cycle; `--production` is gated on §11.4.40 retest evidence **and** a §11.4.185 manual-QA record | **deps**: `gh`, `glab`, `curl`, `jq`, `sqlite3`, `flock`, `timeout`; `aws` **only** for a CodeCommit slot (ABSENT on this host → that slot records SKIP, `release_all.sh:1281-1282`); **credentials**: `GITHUB_TOKEN_PR_WRITE`, `GITLAB_TOKEN`, `CODEBERG_GITEA_TOKEN`, `M3W_GITEA_TOKEN`, `GITFLIC_TOKEN`, `GITVERSE_TOKEN` — names only in `config/release.conf`, read by name; **config**: `config/release.conf` (tag prefix, changelog, 8 push remotes, 8 targets), `config/delivery.conf` (`.pr` mode, PROVISIONAL, no tool reads it yet); **schema/evidence**: `docs/qa/release-evidence/retest-latest.json` + `manual-qa-latest.confirmed` for `--production` — **both absent** (`CON-642`) |
| 16 | **document export** | `scripts/formats_export_lib.sh`, `scripts/testing/export_docs_formats.sh`, `scripts/render/render-governance-twins.sh` | `.html` / `.pdf` / `.docx` twins of the governance documents and the tracker set | **config**: switch resolution `policy` via `docs/context/doc_export.policy` (`enabled=1`); **deps**: `pandoc` 3.11, `weasyprint` 69.0 — versions **asserted nowhere** (`CON-649`); **host**: network for the remote badge images (`config/badge_image_hosts.list`) |
| 17 | **badge computer** | `scripts/badges/compute_badges.sh` (`--print`, `--facts`, `--check`, `--selftest`) | The §11.4.259 README row and its provenance (`docs/BADGES.md`) | **config**: `config/static_badges.list`, `CHANGELOG.md`, `constitution_index.yaml`, `progressive/catalog.json`, `.gitmodules`; **deps**: `git`, `sha256sum`, `jq`; **schema**: the index's recorded source SHA-256 must equal `Constitution.md`'s |
| 18 | **translation pipeline** | `scripts/translation/translate-pipeline.sh`, `review-translations.sh`, `review_translation.py`, `render-articles.sh` | §11.4.255/§11.4.256 translation + independent per-language review | **deps**: the **HelixTranslate** binary via `HELIX_TRANSLATE_BIN`, `pandoc`, `python3`; **credentials**: translator and reviewer providers, distinct models, keys by name |
| 19 | **installers / updater** | `scripts/install.sh`, `setup.sh`, `update.sh`, `install_constitution.sh`, `install_upstreams.sh`, `scripts/post_update_hook.sh` | One-command install into a consumer, update, submodule wiring, and the §11.4.164 post-pull propagation of skills/MCP configs/hooks/action directives/label defs | **deps**: `git`, `curl` **or** `wget` (exit 66 otherwise), `bash` 4+, a project root; **host**: network at **install** time — `install.sh` fetches `setup.sh` from a raw URL with **no digest pin** (`CON-650`); post-pull: `flock`, `python3`, `jq`; every step 2–5b isolated so one failure does not abort the rest |
| 20 | **security scanners** | `scripts/gitleaks/`, `scripts/trivy/`, `scripts/zap/`, `scripts/hawkscan/`, `scripts/sonarqube/`, `scripts/credscan/` | Secret scanning, dependency/image scanning, DAST, SAST upload, plus the always-on credential-scan library used by hooks | **deps**: `gitleaks`, `trivy`, `zap`, `sonar-scanner` — **all four ABSENT on this host** (probed: `command -v` returns nothing), each `*_install_check.sh` records that rather than failing; `credscan` needs only `python3`, `flock`, `ionice`, `nice` |
| 21 | **upstream sync** | `scripts/sync/verify_upstream_parity.sh`, `push_all_upstreams.sh`, `verify_constitution_latest.sh`, `sync_all_upstreams.sh` | §11.4.288/§11.4.299 parity: per-upstream `ls-remote` read-back (CURRENT/AHEAD/BEHIND/DIVERGED/…), fast-forward push, constitution-latest check | **deps**: `git`, network, the declared remote set (`git remote get-url --all --push`, `upstreams/*.sh`); **host**: reachability of 8 forges — an unreachable mirror is `UNREACHABLE`, never a pass |

## 3. Capabilities required FROM others (the upstream inventory)

Every row is a hard boot dependency of the component named, verified in the code, not assumed:

| Required upstream | Required by | Present here? |
| --- | --- | --- |
| `submodules/llmctl` | jev decision layer (all of it), §11.4.291 placement | **ABSENT** (uninitialised) |
| `submodules/claude_toolkit` (`jev-gate.sh`, `claude-providers`) | jev gate hook, provider detection | **ABSENT** |
| `submodules/containers` | PenPot/design stack (§11.4.220), rootless container paths | **ABSENT** |
| `submodules/docs_chain` | §11.4.106 docs chain nodes | **ABSENT** |
| `submodules/design-toolkit`, `submodules/anti_bluff`, `submodules/helix_perf_cache`, `submodules/continuum`, … (23 more) | the gates and anchors that name them | **ABSENT** — 0 of 27 initialised (§4) |
| `codegraph` CLI + `node` | codegraph integration | present (`/home/milosvasic/.local/bin/codegraph`, node v26.8.1) |
| `lumen` binary + embedding model | lumen integration | binary present (`~/go/bin/lumen`); model state UNKNOWN (`[OPEN: CON-646]`) |
| `pandoc`, `weasyprint` | document export | present (3.11 / 69.0), versions unpinned (`CON-649`) |
| `go`, `jq`, `sqlite3`, `flock`, `git`, `python3`, `curl` | gate suite, engines, installers | present |
| `gh`, `glab` + 6 forge tokens | release engine | present / token presence UNKNOWN (read by name only; `[OPEN: CON-642]` covers the evidence side) |
| `aws` | CodeCommit release slot only | **ABSENT** → that slot SKIPs by design |
| `gitleaks`, `trivy`, `zap`, `sonar-scanner` | security scanners | **ABSENT** — the scanner capabilities are unavailable on this host |
| HelixTranslate binary + translator/reviewer providers | translation pipeline | UNKNOWN (`[OPEN: CON-648]` — nothing asserts it) |
| GitHub/GitLab API + token | issue-sync | token presence UNKNOWN |

## 4. Measured state on this worktree — what is actually available now

Probed at `2026-12-05T09:23:34+01:00` on `2cf6ae35`:

| Fact | Result | How |
| --- | --- | --- |
| Submodules initialised | **0 of 27** (every `git submodule status` row carries `-`) | `git submodule status \| grep -c '^-'` → 27 |
| Declared vs linked submodules | 27 declared, 27 linked (a `.gitmodules`↔gitlink consistency check, **not** an initialisation check) | `scripts/badges/compute_badges.sh --facts` → `SUBMODULES_DECLARED=27 SUBMODULES_LINKED=27`, badge green |
| Build toolchain present | `go`, `node` 26.8.1, `python3`, `perl`, `jq`, `flock`, `git`, `curl` | `command -v` |
| Renderers present | `pandoc` 3.11, `weasyprint` 69.0 | `pandoc --version`, `weasyprint --version` |
| Forge CLIs present | `gh`, `glab` | `command -v` |
| Agent/decision tooling present | `claude`, `claude-providers`, `llmctl`, `codegraph`, `lumen` | `command -v` |
| Security scanners present | **none** of `gitleaks`, `trivy`, `zap`, `sonar-scanner` | `command -v` |
| Container runtime present | `docker` **ABSENT** | `command -v` |
| Release evidence present | **absent** (`docs/qa/release-evidence/` does not exist) | `ls` |
| Platform hook registration | **absent** (no `.claude/` directory) | `ls -a .claude` |

**The consequence, stated plainly.** The Submodules badge is green while nothing behind those
twenty-seven repositories is on disk. Any agent or operator reading the badge concludes the
capability exists. That is the §11.4.196(F) false-ready state at the repository layer, and it is why
`CON-644` asks for a capability→submodule resolution gate instead of a link-count badge.

## 5. Undeclared dependencies this file exposes

These were not written down anywhere before this document; each is a defect of the class §11.4.254
exists to surface.

1. **`docs_integrity` needs a Go toolchain *at gate time* and can reach the network.** Its gate wire
   runs `GOFLAGS=-mod=mod go build/go run` without `GOPROXY=off`, unlike every other Go leg. A "gate"
   that downloads code is not a gate you can trust on a cold host. `[VERIFIED]`
   `scripts/doc_integrity/wire/doc_integrity_gate.sh:83`
2. **The scheduled-work MCP server has a boot invariant that exists only in prose.** The registration
   points at a gitignored, unbuilt binary; the build instruction lives in
   `skills/scheduled-work-queue/SKILL.md:61-63`. `CON-643`. `[VERIFIED]`
3. **No `config/multitrack/<host>.yaml` exists in this repository**, so the §11.4.187 ruler has no
   tracks to drive here; the mechanism is engine-side and project-agnostic by design, and its absence
   is a *configuration* not a defect — but nothing states that, so a reader sees a 54-file subsystem
   with no data. `[VERIFIED]` (absence)
4. **Every hook in `scripts/hooks/` is shipped and unregistered**: with no `.claude/settings.json`,
   the destructive-path guard, credential scanner and action-directive expander protect nothing on a
   fresh clone until an operator registers them. `CON-645` records the same for the request hook.
   `[VERIFIED]`
5. **`sqlite3` resolves through the Android SDK on this host** (`/home/milosvasic/Android/Sdk/platform-tools/sqlite3`),
   so the engines' and gates' SQLite behaviour depends on a platform-tools build rather than a
   distribution one. `[VERIFIED]`
6. **Four security scanner capabilities are declared with install-check wrappers but are absent**, and
   nothing in the gate suite treats "scanner absent" as a coverage gap in a place a reader sees.
   `[VERIFIED]`

## 6. Provenance of this document

Every offer and requirement above is read from the named file's own contract (header block, env
reads, `command -v` probes, `mcp/*.json`, `config/*`) on `2cf6ae35776c`. Where the code states an
intent but no seam implements it, that is recorded as in §5. Facts about the *host* were probed at
`2026-12-05T09:23:34+01:00` and are host-scoped, not repository-scoped: a different host may have the
scanners and the container runtime. `[VERIFIED]`
