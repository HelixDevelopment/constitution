# CodeGraph + Lumen: wiring audit, enforcement and measured routes (CON-648)

**Revision:** 1
**Last modified:** 2026-12-05T02:00:00Z

Roadmap item: **CON-648**. Operator mandate: use CodeGraph **and** Lumen "with all its
power-features fully", incorporated for Pi and the other coding agents, "fully working and
operational and working proven".

Everything below is measured on this repository (`c648427f`, a worktree clone) on 2026-12-05, with
the host under load average ≈ 29 (which matters for every latency number here).

---

## 1. Wiring audit — what was true BEFORE any change

| Platform | Config surface | Before | Evidence |
| --- | --- | --- | --- |
| **Claude Code** | `.mcp.json` (project) | **absent** — file did not exist, and `git log --all -- .mcp.json` is empty (never existed) | `ls .mcp.json` → not found; `git log --all -- .mcp.json` → no commits |
| Claude Code (host) | user scope | a **user-scope** `codegraph` → stock `codegraph serve --mcp` existed and **shadowed** everything | `claude mcp get codegraph` → `Scope: User config … Command: codegraph Args: serve --mcp` |
| **Pi** | `.pi/mcp.json` (project) | **absent**; only a user-scope `ory-lumen` → `/home/milosvasic/go/bin/lumen stdio` (cwd-dependent) | `pi mcp list` → only `ory-lumen: connected` |
| **OpenCode** | `opencode.json` (project) | **absent**; 22 user-scope servers, none of them codegraph/lumen | `python3` dump of `~/.config/opencode/opencode.json` |
| **Any platform** | hook / rule enforcing tier order | **absent** — `grep -rl "codegraph\|lumen" scripts/hooks/ .claude/ .pi/ .opencode/` → **zero** matches; `AGENTS.md`/`CLAUDE.md` carry only the anchor *summaries*, never an instruction to prefer the tools | see `docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md` §3 |
| Index | `.codegraph/codegraph.db` | **present and current**: 726 files / 17 876 nodes, `index_state=complete`, `indexed_at_commit` == HEAD; indexes exactly the 726 tracked `.py/.go/.yaml/.js/.ts` files (the 53 `.toml` are not code) | `sqlite3 … select count(*) from files` |
| Index | `.lumenignore` | **absent** — Lumen had indexed **32 843** files for this repo (including `docs/qa/**/*.log`, `*.txt` corpora), i.e. no scope control at all | `lumen`'s own registry (`projects` table) |
| Anchor drift | §11.4.78 names `scripts/codegraph/codegraph_mcp_serve.sh` | that file **has never existed**; the real entry point is `codegraph_mcp.sh` | `ls` + `git log --all -- <name>` empty |

**The finding in one sentence:** the indexes existed and the wrappers existed, but *no agent-facing
registration existed on any platform*, and nothing told an agent to prefer them — so the entire
capability was reachable only by an agent that already knew to hand-invoke a CLI. That is the
"second path is a defect" case the task asked about, in its most basic form: **there was no first
path**.

---

## 2. Wiring audit — what is true AFTER the change

| Platform | Registration | Live proof |
| --- | --- | --- |
| Claude Code | `.mcp.json` → `bash scripts/codegraph/codegraph_mcp.sh` and `bash scripts/lumen/lumen_mcp.sh` | `claude mcp list` shows `lumen: bash scripts/lumen/lumen_mcp.sh` (project scope, pending operator approval) and reports the **conflicting** user-scope `codegraph` — the operator must remove it (APPLY.md) |
| Pi | `.pi/mcp.json` (same two servers, `cwd: "."`) | `pi mcp list` prints: `.pi/mcp.json is ignored because the project is not trusted` → operator must trust the project once |
| OpenCode | `opencode.json` → `mcp.codegraph`, `mcp.lumen` (`type: local`) | `opencode mcp list` → **`✓ codegraph`**, **`✓ lumen`**; opencode's own log: `mcp connected server=codegraph tools=8` |
| Codex / other | none standard | honest gap: Tier 1/2 unavailable → agent must say so |

---

## 3. What was fixed, at root cause

1. **No registration anywhere** → committed `.mcp.json`, `.pi/mcp.json`, `opencode.json`.
2. **`codegraph_mcp.sh` guessed the project from `$PWD`** → an MCP client that launches from any
   other directory opened *no* index (exit 3) and the tier silently vanished. Now: explicit
   `--project`, then `$CODEGRAPH_MCP_PROJECT`, then `$CLAUDE_PROJECT_DIR`, then the **superproject
   root**, then the wrapper's own git toplevel, then its two-levels-up parent, then `$PWD` — and the
   refusal lists every candidate it tried. Tests: `scripts/codegraph/tests/test_mcp_project_resolution.sh`
   (6/6 PASS, including a real git-submodule fixture).
3. **CodeGraph's own self-kill watchdog** SIGKILLed the registered server on an idle-but-loaded host
   (measured: `Main thread unresponsive for ~60s — killing the wedged process`, exit 137, and the
   client saw `Connection closed`; when it survived, only **1** of 8 tools was exposed). The wrapper
   now pins `CODEGRAPH_NO_WATCHDOG=1`. After the fix opencode logs `mcp connected server=codegraph
   tools=8`.
4. **No Lumen entry point that survives a cwd change** → new `scripts/lumen/lumen_mcp.sh`
   (resolves an *indexed* root, refuses an unindexed one, refuses while a same-collection
   `lumen index` writer runs). Tests: `scripts/lumen/tests/test_lumen_mcp.sh` (8/8 PASS). While
   writing those tests a real defect surfaced and was fixed: writer detection keyed on the shared
   **collection**, not a path prefix (a first draft produced a false-positive refusal), and it now
   finds the `lumen` word anywhere in argv (a `#!/usr/bin/env bash` launcher puts it after
   `env bash`).
5. **Lumen scope never generated** → `config/lumen/scope.json` + generated `.lumenignore`
   (9 allow-listed roots; 1 456 files instead of 32 843). *Not yet applied to the shared index — see
   APPLY.md, because re-indexing 32 843 → 1 456 entries is a bulk write that must not run
   concurrently with anything (§11.4.80(5)) and could not finish under this host's embedder load.*
6. **No policy, no enforcement** → `docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md`,
   `skills/tiered-code-retrieval/SKILL.md`, gate `scripts/gates/cm_code_retrieval_policy.sh`
   (8 checks, including two live MCP round trips) and its paired mutation test (6/6).

---

## 4. The measured route comparison

Raw evidence in `repo/results.tsv`, `repo/summary.txt`, `repo/raw/*`; the full table is reproduced in
`MEASUREMENTS.md`. Headline (7 questions: 4 structural, 3 semantic; 2 of the 7 target `.sh` files):

| Route | calls | bytes | est. tokens | gold found |
| --- | --- | --- | --- | --- |
| grep + read (Tier 3) | 14 | 2 297 990 | 574 497 | 7/7 |
| CodeGraph (Tier 1) | 7 | 28 545 | 7 136 | 4/7 (2 MISS, 1 EMPTY — all shell or intent targets) |
| Lumen (Tier 2) | 7 | 0 | 0 | **BLOCKED 7/7** — see §5 |

Determinism: IDENTICAL over n=3 (canonical `880f6bde71739b6b`). Full per-question table and the
three instrument fixes it took to get there: `MEASUREMENTS.md`.

Read honestly: **grep wins on recall and loses catastrophically on cost** (80× more bytes, 2× the
calls); CodeGraph is the reverse (one call, ~80× fewer bytes) but cannot see shell or answer a fuzzy
intent question. That is exactly the complementarity the tiered policy
encodes — and the reason the policy says Tier 3 for shell, not Tier 1.

---

## 5. Honest limits (measured, not assumed)

1. **Lumen could not be measured on this host.** A *single* embedding request took **84 s** on the
   first (cold) call and **20–30 s** warm at load average 29 (a healthy idle host is <0.2 s). A
   `lumen search` over this corpus did not complete within **300 s** and produced no trace output;
   a 1-file corpus answers correctly in **14.5 s** (`src/gen_lumenignore.py`, score 0.82). Its
   mechanics therefore work; its economics here do not. All 7 Lumen rows are recorded `BLOCKED`
   with the timeout reason — never as "absent", never as a pass (§11.4.273).
   **Consequence for the policy:** Tier 2 is installed and wired but must be treated as *slow-path*
   on a loaded host; the policy forbids silently downgrading to grep, so the agent must state the
   measured latency instead.
2. **Neither index covers shell.** Measured: 726 CodeGraph files, **zero** of 1 670 tracked `.sh`;
   Lumen's chunker skips the same extensions. Every `.sh` question is a Tier-3 question by
   construction.
3. **CodeGraph's payload is dense** when you ask for breadth (`codegraph_explore` returns verbatim
   source grouped by file, 4–30 KB/call). It wins on call count and on total bytes for multi-file
   questions; for a single symbol, `codegraph_search`/`codegraph_node` are 10× cheaper than
   `codegraph_explore`.
4. **A registry entry is not a working server**: opencode reported `✓ lumen` while its `codegraph`
   entry was dying on a SIGKILL, which is why the gate round-trips the protocol instead of reading
   JSON.
5. **User-scope shadowing is outside the repository's control** — the fix is an operator command
   (APPLY.md), and the gate reports it rather than silently accepting the stock binary.

---

## 6. Reproduce

```bash
bash scripts/gates/cm_code_retrieval_policy.sh               # 8 checks + 2 live round trips
bash scripts/gates/cm_code_retrieval_policy_mutation_test.sh # 6/6: control + 5 planted defects
bash scripts/codegraph/tests/test_mcp_project_resolution.sh  # 6/6
bash scripts/lumen/tests/test_lumen_mcp.sh                   # 8/8 (needs a working embedder)
python3 scripts/bench/retrieval_bench.py --project . \
  --golden docs/qa/codegraph_lumen_2026-12-05/golden_questions.json \
  --out /tmp/bench --n 3 --lumen-timeout 25
```text