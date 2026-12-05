# v74 P4 — CodeGraph + Lumen maximal-efficiency audit: freshness, MCP wiring, and a measured reduction with its wrong-answer list

**Revision:** 2
**Last modified:** 2026-12-05T23:32:31Z

Mission phase: P4 (code-index maximal efficiency). This document measures the CURRENT state of both
code indexes, verifies that the MCP registrations actually resolve and answer, and reports a
deterministic efficiency comparison — **both halves**: the byte reduction AND the queries each route
answered wrongly. A reduction figure published without the wrong-answer list is the exact bluff the
prior work warned about, so the two are reported together and the reduction is computed ONLY over
queries both routes answered correctly (§11.4.275(D)).

Authoritative rules: §11.4.275 (semantic index + indexing-efficiency gate), §11.4.78 (CodeGraph),
§11.4.273 (control-needled measurement), §11.4.201 (a guard/gate must assert the real condition),
§11.4.44 (revision header), §11.4.6 (no guessing).

All figures below were measured on this checkout at HEAD `bbd5837e7bb0`, 2026-12-06, by the
commands named next to them. Where a figure is an estimate it says so.

---

## 1. Headline

| Question | Measured answer |
|---|---|
| Is CodeGraph fresh? | **NO** — stale by 92 commits; 220 of 752 indexed files hold stale content; engine drift v1.6.2 → v1.6.4 |
| Is CodeGraph *capable* of covering this repo? | **NO for shell** — 0 `.sh` files indexed, and the vendor ships no bash grammar. 70.5% of this repo's code files are shell |
| Is Lumen indexed and fresh? | **NO** — 1,475 of 31,829 discovered files (4.6%), `Stale: yes`, and it currently returns **false-null** results |
| Is the CodeGraph MCP registration real? | **YES** — declared, resolves, 8 tools, returned a real 704-byte answer |
| Is the Lumen MCP registration real? | **PARTLY** — declared and resolves with 3 tools, but `health_check` hung >220 s and every semantic query returned empty |
| Measured efficiency gain (both-correct only) | **87.9%** fewer bytes for CodeGraph, over 6 of 9 queries |
| Correctness cost of that gain | CodeGraph **6/9** correct, grep+read **9/9**; all 3 misses are shell |

**Bottom line.** CodeGraph is a very large efficiency win *inside the languages it can parse* and a
hard blind spot outside them. Lumen is currently unusable for its stated purpose: it answers
"no results" for questions whose answers demonstrably exist. Using both "with maximal efficiency"
today means: CodeGraph for py/go/yaml/js/ts, grep+read for shell, and **do not route to Lumen until
its index completes**.

---

## 2. CodeGraph freshness

Commands: `bash scripts/codegraph/codegraph_safe.sh status`; `stat`; `git log --since`; sqlite reads
on `.codegraph/codegraph.db` (`mode=ro`).

| Property | Value |
|---|---|
| DB path | `.codegraph/codegraph.db` |
| DB size | 2,376.07 MB (2,491,486,208 bytes) |
| DB mtime | 2026-12-05 16:31:07 +0100 |
| WAL | 0 bytes (checkpointed) |
| HEAD | `bbd5837e7bb0` at 2026-12-06 00:21:02 +0100 |
| Commits landed since index build | **92** |
| Pending per `codegraph status` | **202 modified + 7 added** |
| Code files changed since build | 224 |
| …of those, inside the indexed set | **220 of 752 (29.3%) hold stale content** |
| Shell files changed since build | 95 (CodeGraph cannot represent any of them) |

Content counts: 752 files, 18,691 nodes, 50,227 edges (function 6,377 / variable 5,267 / import
3,940 / method 1,605 / file 710 / constant 325 / class 264 / struct 116 / property 42 / type_alias
20 / interface 15 / route 10).

**Engine drift.** CodeGraph's own answer carries this warning, reproduced verbatim from a live MCP
`tools/call`:

> ⚠️ This project's CodeGraph index predates the running extraction engine. It was built with
> CodeGraph v1.6.2 (extraction 27); the running engine is CodeGraph v1.6.4 (extraction 29). Answers
> can miss symbols and relationships this engine adds.

**Verdict: STALE.** Remedy: `codegraph sync` for the 209 pending changes; a full `codegraph index`
if the v1.6.2→v1.6.4 extraction improvement is wanted (the tool asks for it explicitly).

---

## 3. CodeGraph language coverage — the structural blind spot

`codegraph status` language distribution: python 484, go 205, yaml 42, javascript 14, typescript 5,
php 2. **`.sh` count in the index: 0.**

This is not a scope misconfiguration. The vendor's grammar table
(`@colbymchenry/codegraph-linux-x64/lib/dist/extraction/grammars.js`) enumerates **75** extensions —
`.py .go .js .ts .java .rb .rs .php .kt .c .cpp .cs .swift .scala .lua .nix .tf .vue .xml .yaml` … —
and **contains no `.sh`, and the strings `bash`, `shell`, `zsh` occur zero times**. Shell cannot be
indexed at any scope setting.

Composition of this repository (`git ls-files`):

| Extension | Tracked files |
|---|---|
| `.sh` | **1,787** |
| `.py` | 487 |
| `.go` | 206 |
| total code (sh+py+go+js+ts+yaml) | 2,535 |

**1,787 / 2,535 = 70.5% of this repository's code files are shell** and are therefore permanently
outside CodeGraph. A second, smaller gap was also reported by the tool itself: 2 php files
contribute 0 symbols.

**Operational consequence for "maximal efficiency":** a Tier-1 structural policy that says "ask
CodeGraph first for every structural question" is *wrong for 70% of this repo* — not slow, wrong.
The routing rule must be language-aware:

- `.py / .go / .js / .ts / .yaml` → CodeGraph first (measured 6/6 correct, ~88% fewer bytes).
- `.sh` → **grep+read directly**; CodeGraph will either answer nothing or answer from the wrong file.

---

## 4. Lumen state

Commands: read-only sqlite over `~/.local/share/lumen/*/index.db`; Lumen's own `index_status` MCP
tool; `ps`; control-needled `grep`.

### 4.1 Two collections claim this same project root

| Collection | Size | `last_indexed_at` | `last_index_error` |
|---|---|---|---|
| `6275552ab2a13425` | 644,112,384 B | 2026-12-03T19:23:09Z | *(none)* — the live one |
| `f843c3ae881b96ba` | 537,505,792 B | — | `context canceled` — abandoned |

The abandoned collection also holds a junk registered root
`…/constitution/stubhead00000000000000000000000000000000` (test residue). Together the two
non-functional indexes occupy **~1.18 GB**, of which one alone self-reports **568,885,248 B
reclaimable**.

### 4.2 The live index is stale AND badly incomplete

Lumen's own `index_status` verdict for this project, verbatim:

> Files: 31829 | Indexed: 1475 | Chunks: 22659 | Model: ordis/jina-embeddings-v2-base-code
> Vectors: 56580 unique | Shared refs: 5262 | Dedup: 8.5% | Storage: int8 | DB: 644112384 bytes |
> Reclaimable: 568885248 bytes
> **Last indexed: 2026-12-03T19:23:09Z | Stale: yes**

Coverage arithmetic:

| Measure | Value |
|---|---|
| Indexed files | 1,475 |
| Discovered files (Lumen's own count) | 31,829 |
| → coverage vs discovery | **4.6%** |
| Tracked files (`git ls-files`) | 12,922 |
| → coverage vs tracked | **11.4%** |
| Code files changed since `last_indexed_at` | 486 |
| …of those **absent** from the index | **252 (52%)** |

`UNCONFIRMED:` the 31,829 discovery count is 2.5× the 12,922 tracked files; the indexed paths
inspected all fall inside the generated `.lumenignore` allow-list (`scripts`, `progressive`, `tests`,
`plugins`, `actions`, `config`, `templates`, `skills`, `.pi`), so the filter is being applied to what
got indexed — *why the discovery count exceeds the tracked set is not established here.*

### 4.3 A wedged writer is holding the index

`ps` measured a live bulk writer:

```
PID 1246590  ELAPSED 46:07  3.4 %CPU  190 MB RSS
/home/milosvasic/.claude-shared/plugins/cache/…/lumen/0.0.42/bin/lumen-linux-amd64 index /home/milosvasic/Projects/constitution
```

Across ~25 minutes of observation the durable file count did **not** advance (1,468 `project_files`
rows before and after; Lumen's in-flight count read 1,475). The cause is recorded in the collection
itself, on a sibling project row:

> `embed shared batch: all embedding servers exhausted after failover: last error: embedding batch
> starting at 128: ollama embed: context canceled`

So the run is alive but not converging, because its embedding backend keeps failing. A second
independent symptom: a `lumen search` process was observed 6 min 49 s old and still running.

### 4.4 Lumen currently returns FALSE-NULL results

A semantic query for *"refuse to delete a file under home unless guarded"* returned:

> `No results found.` *(Warning: Index is being updated in the background. Results may be incomplete
> or outdated. Use grep/glob/find for code search until indexing finishes.)*

**Control needle (§11.4.273):** `grep -rl safe_rm_rf --include=*.sh scripts/` matches **36 files**,
and the definition is at `scripts/lib/safe_rm.sh:134`. The concept demonstrably exists; the index
returned zero. This is a confirmed **false-null** — and it is the most dangerous measurement failure
mode, because "no results" and "not present" are indistinguishable to a consuming agent.

The tool is at least honest about it (it self-warns), which is why the finding is *do not route to
Lumen yet*, not *the tool lies*.

---

## 5. MCP registration — declared, resolved, and answering?

`.mcp.json` declares **both** servers:

- `codegraph` → `bash ${CLAUDE_PROJECT_DIR:-.}/scripts/codegraph/codegraph_mcp.sh serve --mcp --no-watch`
- `lumen` → `bash ${CLAUDE_PROJECT_DIR:-.}/scripts/lumen/lumen_mcp.sh`

"Declared" is not "works" (§11.4.196(F): configured ≠ in use), so each was spawned exactly as
declared and driven through a real JSON-RPC handshake (`initialize` → `tools/list` → `tools/call`).
Probe: `/tmp/p4_mcp_probe.py` (protocol probe, environment-pinned, read-only).

### 5.1 CodeGraph — RESOLVED **AND ANSWERS**

| Check | Result |
|---|---|
| `initialize` | OK |
| Tools exposed (8) | `codegraph_callees, codegraph_callers, codegraph_explore, codegraph_files, codegraph_impact, codegraph_node, codegraph_search, codegraph_status` |
| `tools/call codegraph_node{symbol:_strip_jsonc}` | **704 bytes of real answer** (carrying the engine-drift warning quoted in §2) |
| stderr | `[CodeGraph] helix-mcpro1: read-only runner — file watcher and catch-up sync are disabled` |
| Verdict | **RESOLVED_AND_ANSWERS** |

The read-only posture is confirmed by the runner's own message: the writing-daemon incident that
`--no-watch` exists to prevent is not reproducible through this registration.

### 5.2 Lumen — resolves, but does **not** answer

| Check | Result |
|---|---|
| `initialize` | OK |
| Tools exposed (3) | `health_check, index_status, semantic_search` |
| `health_check` | **NO RESPONSE within 220 s** |
| `index_status{path}` | answered in 5 s (content in §4.2) |
| `semantic_search{…}` | answered in 5 s with **zero results** (false-null, §4.4) |
| Verdict | **RESOLVED_NO_ANSWER** |

Two distinct facts, kept separate deliberately:

1. The **wrapper works and correctly refuses** while a live writer holds the collection. A plain
   `lumen_mcp.sh --dry-run` refused with
   `REFUSING to serve while a live 'lumen index' writer targets the same collection … (PID 1246590)`.
   That is the §11.4.80(5) behaviour operating as designed — a **guard asserting the real condition**
   (§11.4.201), not a defect.
2. The **semantic path is not delivering value** even when served: `health_check` hangs and every
   search returns empty because the index is 4.6% built and stale.

---

## 6. Measured efficiency — reduction AND wrong answers

Harness: `docs/mission/v74/p4_bench_harness.py` (deterministic, read-only, committed with this
document). Ground truth for every query is derived **mechanically** by `grep` for the definition
pattern — never typed by hand. A route is credited only when its answer names a ground-truth file.
Every symbol in the query set was verified to have a real definition *before* being added, because a
symbol that does not exist makes the benchmark vacuous (the first draft of this harness had three
invented names and was discarded for that reason — recorded here rather than hidden).

Method — answer-artifact bytes, i.e. what actually lands in an agent's context:

- **CodeGraph route:** one `codegraph query <symbol>`, bytes of its stdout.
- **grep+read route:** one `grep -rnE <pattern>`, bytes of stdout **plus** one read of the best hit
  (±3/+40 lines via `sed`) — the shape an agent really performs.

### 6.1 Per-query result

| id | class | symbol | CodeGraph B | grep+read B | CodeGraph correct | grep+read correct |
|---|---|---|---|---|---|---|
| Q01 | python-define | `_strip_jsonc` | 219 | 1,644 | ✓ | ✓ |
| Q02 | python-define | `desired_json` | 326 | 2,141 | ✓ | ✓ |
| Q03 | python-define | `merge_json` | 223 | 1,978 | ✓ | ✓ |
| Q04 | shell-define | `safe_rm_rf` | 262 | 2,985 | **✗** | ✓ |
| Q05 | shell-define | `ui_step` | 35 | 2,145 | **✗** | ✓ |
| Q06 | shell-define | `ui_summary` | 38 | 2,281 | **✗** | ✓ |
| Q07 | go-define | `cmdVerify` | 132 | 1,793 | ✓ | ✓ |
| Q08 | go-define | `splitPositional` | 176 | 940 | ✓ | ✓ |
| Q09 | go-define | `buildRecord` | 191 | 1,968 | ✓ | ✓ |

### 6.2 The two halves, reported together

**Correctness**

- CodeGraph: **6/9**
- grep+read: **9/9**
- CodeGraph wrong: **Q04, Q05, Q06 — every shell query (0/3 on shell, 6/6 on python+go)**
- grep+read wrong: none

The failure *mode* matters as much as the count:

- **Q04 was confidently wrong.** CodeGraph returned 262 bytes naming three unrelated Python files
  (`scripts/decisions/decisions_engine.py:1729`, `scripts/sync/robustness_checks.py:1`,
  `scripts/constitution_ext/ext_engine.py:1`) instead of `scripts/lib/safe_rm.sh:134`. A confident
  wrong answer costs an agent more than no answer: it burns the read *and* the trust.
- **Q05/Q06 were silently empty** (35/38 bytes). Safer than Q04, but still indistinguishable from
  "absent" to a naive consumer — the same false-null class measured on Lumen in §4.4.

**Efficiency — computed only over both-correct queries (6 of 9)**

| Metric | CodeGraph | grep+read |
|---|---|---|
| Bytes, both-correct set | 1,267 | 10,464 |
| **Reduction** | **87.9%** | — |
| Est. tokens (bytes/4, documented heuristic) | ~317 | ~2,616 |

For completeness, and explicitly **not** offered as evidence: over all 9 queries the raw byte
figures are 1,602 vs 17,875 (91.0%). That number is inflated precisely by the queries CodeGraph got
*wrong* — cheap wrong answers look like efficiency. It is reported here only to be labelled.

### 6.3 Relationship to the previously cited benchmark

The mission brief and §11.4.275 cite a prior result: **69.2% token reduction over 8 both-correct
queries**, with the structural index answering **5 of 15 wrong** against grep+read's **2 of 15**.

Verification attempt, control-needled: the cited evidence path
`docs/research/lumen_benchmark_20260925/` **does not exist**, and `git log --all --` for that path is
**empty** — it was never committed. `RESULTS_v2` is nevertheless referenced by 9 Markdown files
(including `Constitution.md`, `GEMINI.md`, `QWEN.md`, `progressive/rules/11.4.275.md`); the control
needle (`safe_rm_rf` in `*.md`, 68 hits) proves the scan itself was working, so the zero is real.

Therefore the 69.2% / 5-of-15 / 2-of-15 figures are recorded here as **cited-but-unverifiable
in-tree**, not as corroborated. The 87.9% / 6-of-9 / 9-of-9 figures in §6.2 are this document's own
primary measurement and are reproducible by running one committed script.

A sibling worker is concurrently running the fuller instrument `scripts/bench/retrieval_bench.py`
(via `tests/bench/test_retrieval_benchmark.sh`, three routes × N determinism repeats × golden file).
That instrument is the authoritative larger benchmark; this document's 9-query harness is an
independent minimal cross-check and is deliberately not a replacement for it.

---

## 7. Findings register

| id | class | finding | evidence | severity |
|---|---|---|---|---|
| P4-1 | staleness | CodeGraph index 92 commits behind HEAD; 220/752 indexed files stale; pending 202 modified + 7 added | §2 | high |
| P4-2 | engine drift | index built by v1.6.2 (extraction 27) vs running v1.6.4 (extraction 29) | §2 | medium |
| P4-3 | coverage (structural) | CodeGraph indexes **0 shell files**; vendor has no bash grammar; 70.5% of repo code is shell | §3 | **critical** |
| P4-4 | coverage (vendor) | 2 php files yield 0 symbols | `codegraph status` | low |
| P4-5 | index completeness | Lumen: 1,475 indexed of 31,829 discovered (4.6%); `Stale: yes`; `last_indexed_at` 2026-12-03 | §4.2 | **critical** |
| P4-6 | freshness | 252 of 486 code files changed since `last_indexed_at` are absent from the Lumen index | §4.2 | high |
| P4-7 | wedged run | live `lumen index` writer 46+ min with no advance; embedding backend `context canceled` / servers exhausted | §4.3 | high |
| P4-8 | false-null | Lumen returns "No results found" for concepts present in 36 files (control-needled) | §4.4 | **critical** |
| P4-9 | duplicate state | two Lumen collections claim this root; one abandoned (`context canceled`) holding 537 MB + a junk `stubhead…` root; ~1.18 GB total, 568 MB self-reported reclaimable | §4.1 | medium |
| P4-10 | MCP (codegraph) | registration resolves and answers; 8 tools; read-only runner confirmed | §5.1 | — (healthy) |
| P4-11 | MCP (lumen) | registration resolves and lists 3 tools, but `health_check` hung >220 s and searches return empty | §5.2 | high |
| P4-12 | evidence custody | cited prior benchmark path `docs/research/lumen_benchmark_20260925/` never committed; 9 docs reference it | §6.3 | medium |
| P4-13 | efficiency | 87.9% byte reduction over both-correct queries — but 3/9 wrong, all shell | §6.2 | — (the trade) |

---

## 8. Recommended actions, in priority order

1. **Fix the Lumen index before routing to it.** Its current answers are false-nulls. Either let the
   writer finish (and verify `Indexed ≈ Files` with `Stale: no`) or stop it and re-index with a
   working embedding backend — the recorded failure is `ollama embed: … context canceled` /
   "all embedding servers exhausted", so the backend capacity is the actual blocker.
2. **`codegraph sync`** to clear the 209 pending changes, then a full `codegraph index` to pick up
   the v1.6.2→v1.6.4 extraction improvement. Re-run §6 afterwards to confirm the numbers hold.
3. **Make the routing policy language-aware (structural fix, not a config tweak).** CodeGraph first
   for `.py/.go/.js/.ts/.yaml`; **grep+read for `.sh`**. No indexing change can alter this — the
   grammar does not exist. Any policy document that says "CodeGraph first for every structural
   question" must be corrected, because it is wrong for 70.5% of this repository.
4. **Reclaim the duplicate Lumen state** (537 MB abandoned collection + 568 MB reclaimable) using
   `lumen clean` or an explicit removal, after confirming which collection is live. Do not delete
   while a writer is live on the surviving collection.
5. **Stop citing uncommitted evidence.** Either commit the prior benchmark artefact or restate the
   69.2% figure as unverified; §11.4.275 currently cites a path that has never existed in this
   repository (§11.4.215-class gap).
6. **Re-measure after remediation** with `scripts/bench/retrieval_bench.py` (authoritative) and this
   document's harness (cross-check), and only then publish a reduction figure — with its
   wrong-answer list attached.

---

## 9. Reproduction

```bash
cd <repo>
# freshness
bash scripts/codegraph/codegraph_safe.sh status
stat -c '%n %s %y' .codegraph/codegraph.db
git log --since="2026-12-05 16:31:07" --oneline | wc -l

# language coverage / blind spot
python3 -c "import sqlite3;c=sqlite3.connect('file:.codegraph/codegraph.db?mode=ro',uri=True);\
print(c.execute('select language,count(*) from files group by language').fetchall())"
git ls-files '*.sh' | wc -l

# Lumen state (read-only)
python3 -c "import sqlite3;c=sqlite3.connect('file:$HOME/.local/share/lumen/*/index.db?mode=ro',uri=True)"  # see doc §4
ps -eo pid,etime,args | grep 'lumen.*index' | grep -v grep

# MCP end-to-end
python3 /tmp/p4_mcp_probe.py "$PWD" codegraph 200
python3 /tmp/p4_mcp_probe.py "$PWD" lumen 220

# efficiency (both halves)
python3 docs/mission/v74/p4_bench_harness.py
```

(`/tmp/p4_mcp_probe.py` is the throwaway protocol probe; it is reproduced inline in §5's method
description and depends on nothing but the two committed wrappers.)
