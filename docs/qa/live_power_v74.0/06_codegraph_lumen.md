# Step 6 — CodeGraph / Lumen reachability in the consumer

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T15:30:00Z |
| Status | active |

## Table of contents

- [CodeGraph — WIRED and LIVE](#codegraph-wired-and-live)
- [Lumen — installed and health-OK, but NOT registered and NOT usable for the consumer](#lumen-installed-and-health-ok-but-not-registered-and-not-usable-for-the-consumer)
  - [The `index_status` answer is a FALSE-NULL shape and is NOT read as evidence](#the-index_status-answer-is-a-false-null-shape-and-is-not-read-as-evidence)
- [Verdict](#verdict)

Raw captures: `raw/06*.log`, `raw/06b_mcp_tools_list.json`.

## CodeGraph — WIRED and LIVE

The consumer's `.mcp.json` registers the constitution's wrapper **by reference** (§11.4.177), and
the wrapper pins the read-only flag set as a contract rather than a default:

```json
{ "mcpServers": { "codegraph": { "command": "/mnt/DATA1TB/projects/llm_catalog/submodules/constitution/scripts/codegraph/codegraph_mcp_serve.sh", "args": [] } } }
```

```text
ARGS=(serve --mcp --no-watch --no-telemetry --path "$PROJECT")   # --no-watch ALWAYS, never optional
```

A live stdio JSON-RPC handshake against that wrapper — the real invocation path, not an inspection
of the file — succeeds:

```text
initialize -> {"result":{"protocolVersion":"2024-11-05","serverInfo":{"name":"codegraph","version":"1.6.4" …
tools/list -> ["codegraph_explore"]
wrapper exit: 0
stderr: [CodeGraph] v1.6.7 is available (this server is running v1.6.4). Update with `codegraph upgrade`.
```

Consumer index is real: `.codegraph/codegraph.db` = 228,573,184 bytes. `codegraph` is on PATH
(`~/.local/bin/codegraph`). One honest observation: the server runs **v1.6.4** while the binary
reports **v1.6.7** available — a version skew between the wrapper's pinned shim and the installed
CLI, self-reported, not a failure.

Note: the CodeGraph MCP servers (`codegraph`, `lumen`, `pi-codegraph`) are **disabled in this
agent session**, so the wrapper was driven directly over stdio instead of through MCP tooling. That
is a limitation of this validation harness, stated rather than papered over.

## Lumen — installed and health-OK, but NOT registered and NOT usable for the consumer

| Aspect | Measured |
| --- | --- |
| `lumen` binary | present (`~/go/bin/lumen`) |
| Embedding backend | `ollama` @ `http://localhost:11434`, model `ordis/jina-embeddings-v2-base-code`, **Status: OK** |
| MCP registration in the consumer | **ABSENT** — `.mcp.json` lists `codegraph` only |
| Wrapper | `submodules/constitution/scripts/lumen/lumen_mcp.sh` present; `--dry-run --project <consumer>` returns `ok:true` and would exec `lumen stdio` |
| Live semantic search (`lumen search "<q>"`, consumer cwd) | **exit 124 (timeout at 180 s)** |
| Live semantic search, control (constitution root) | **exit 124 (timeout at 180 s)** — instrument cannot discriminate |
| MCP `semantic_search` on the consumer | `No results found.` + "Index is being updated in the background… use grep/glob/find until indexing finishes" |
| MCP `index_status` on the consumer | **internally inconsistent** (below) |

### The `index_status` answer is a FALSE-NULL shape and is NOT read as evidence

```text
Index: /mnt/DATA1TB/projects/llm_catalog
Files: 0 | Indexed: 184 | Chunks: 3360 | Model:
Vectors: 3360 unique | … | Last indexed: never | Stale: yes
```

`Files: 0` beside `Indexed: 184`, `Chunks: 3360` and an empty `Model:`, with `Last indexed: never`
— the instrument contradicts itself, so per §11.4.201(6)/§11.4.273 **neither the zero nor the 184
is evidence about the consumer's index**. Recorded as UNVERIFIED, not as "not indexed" and not as
"indexed". Also note the searches returned exit 124 from **both** roots, so the timeout cannot be
attributed to the consumer specifically.

A hash-named index directory grep (`ls ~/.local/share/lumen | grep llm_catalog`, 26 entries, no
match) is likewise **not** usable as a negative: index directories are hashes, so that instrument
cannot see a project by name. Control-needled and discarded rather than reported as absence.

## Verdict

| Check | Command | Exit | Verdict |
| --- | --- | --- | --- |
| codegraph wrapper present | `ls submodules/constitution/scripts/codegraph/codegraph_mcp_serve.sh` | 0 | PASS |
| wrapper passes `--no-watch` unconditionally | `grep no-watch` → `ARGS=(serve --mcp --no-watch …)` | 0 | PASS |
| wrapper execs as an MCP server | stdio `initialize` + `tools/list` | 0 | PASS — `codegraph_explore` advertised, v1.6.4 |
| consumer index present | `ls -l .codegraph/codegraph.db` | 0 | PASS — 228 MB |
| Lumen backend health | `ory-lumen health_check` | OK | PASS |
| Lumen registered for the consumer | `cat .mcp.json` | — | **ABSENT** — codegraph only |
| Lumen semantic search over the consumer | `lumen search "<q>"` | 124 | **SKIP** — timeout on both the target and the control; instrument cannot discriminate |
| Lumen index status | `ory-lumen index_status` | — | **UNVERIFIED** — output self-contradictory (`Files: 0` vs `Indexed: 184`, `Last indexed: never`) |
